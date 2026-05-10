const Application  = require('../models/Application');
const Deployment   = require('../models/Deployment');
const k8sSvc       = require('../services/kubernetesService');
const manifestGen  = require('../services/manifestGenerator');
const jenkinsSvc   = require('../services/jenkinsService');
const { v4: uuid } = require('uuid');

// ─── Trigger Deployment ───────────────────────────────────────────────────────
exports.triggerDeploy = async (req, res) => {
  try {
    const app = await Application.findById(req.params.appId);
    if (!app) return res.status(404).json({ success: false, message: 'Application not found' });
    if (req.user.role !== 'admin' && app.userId.toString() !== req.user.id)
      return res.status(403).json({ success: false, message: 'Not authorized' });

    const version = `v${Date.now()}`;
    const imageTag = req.body.imageTag || `${app.dockerImage}:${app.dockerTag || 'latest'}`;

    // Create deployment record
    const deployment = await Deployment.create({
      appId:    app._id,
      appName:  app.appName,
      version,
      imageTag,
      namespace: app.namespace,
      replicas:  app.replicas,
      status:   'building',
      deployedBy: req.user.id,
      logs: [`[${new Date().toISOString()}] Deployment initiated by ${req.user.id}`],
    });

    // Update app status
    await Application.findByIdAndUpdate(app._id, { status: 'building' });

    // Respond immediately, run async
    res.status(202).json({
      success: true,
      message: 'Deployment triggered',
      deploymentId: deployment._id,
      version,
    });

    // Async: run the full pipeline
    runDeploymentPipeline(app, deployment, imageTag).catch(console.error);

  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

async function runDeploymentPipeline(app, deployment, imageTag) {
  try {
    const addLog = async (msg) => {
      const line = `[${new Date().toISOString()}] ${msg}`;
      await Deployment.findByIdAndUpdate(deployment._id, { $push: { logs: line } });
      console.log('[DEPLOY]', line);
    };

    await addLog('Step 1/5: Triggering Jenkins build...');
    await Application.findByIdAndUpdate(app._id, { status: 'building' });

    // Jenkins build (async fire-and-wait in production; simulated in demo)
    await jenkinsSvc.triggerBuild(app.appName, app.branch || 'main', imageTag);
    await addLog('Step 2/5: Jenkins build triggered');

    await addLog('Step 3/5: Generating Kubernetes manifests...');
    const manifestPath = await manifestGen.generate(app, imageTag, deployment._id);
    await Deployment.findByIdAndUpdate(deployment._id, { manifestPath, status: 'deploying' });
    await Application.findByIdAndUpdate(app._id, { status: 'deploying' });

    await addLog('Step 4/5: Applying manifests to Kubernetes...');
    await k8sSvc.applyManifests(manifestPath, app.namespace);

    await addLog('Step 5/5: Enabling HPA...');
    if (app.hpa?.enabled) {
      await k8sSvc.applyHPA(app.appName, app.namespace, app.hpa);
    }

    // Mark success
    await Deployment.findByIdAndUpdate(deployment._id, {
      status: 'running',
      rollbackAvailable: true,
      completedAt: new Date(),
    });
    await Application.findByIdAndUpdate(app._id, {
      status: 'running',
      lastDeployedAt: new Date(),
    });
    await addLog('Deployment completed successfully ✔');

  } catch (err) {
    await Deployment.findByIdAndUpdate(deployment._id, {
      status: 'failed',
      error: err.message,
      completedAt: new Date(),
    });
    await Application.findByIdAndUpdate(app._id, { status: 'failed' });
    console.error('[DEPLOY ERROR]', err.message);
  }
}

// ─── Get All Deployments ──────────────────────────────────────────────────────
exports.getDeployments = async (req, res) => {
  try {
    const { appId, status, limit = 20, page = 1 } = req.query;
    const filter = {};
    if (appId) filter.appId = appId;
    if (status) filter.status = status;

    const skip = (parseInt(page) - 1) * parseInt(limit);
    const [deployments, total] = await Promise.all([
      Deployment.find(filter)
        .populate('appId', 'appName namespace')
        .populate('deployedBy', 'name email')
        .sort({ createdAt: -1 })
        .skip(skip)
        .limit(parseInt(limit)),
      Deployment.countDocuments(filter),
    ]);

    res.json({ success: true, total, page: parseInt(page), deployments });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Get Single Deployment ────────────────────────────────────────────────────
exports.getDeployment = async (req, res) => {
  try {
    const deployment = await Deployment.findById(req.params.id)
      .populate('appId', 'appName namespace dockerImage')
      .populate('deployedBy', 'name email');
    if (!deployment) return res.status(404).json({ success: false, message: 'Deployment not found' });
    res.json({ success: true, deployment });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Rollback ─────────────────────────────────────────────────────────────────
exports.rollback = async (req, res) => {
  try {
    const deployment = await Deployment.findById(req.params.deploymentId).populate('appId');
    if (!deployment) return res.status(404).json({ success: false, message: 'Deployment not found' });
    if (!deployment.rollbackAvailable)
      return res.status(400).json({ success: false, message: 'Rollback not available for this deployment' });

    const app = deployment.appId;

    // Find previous successful deployment
    const previous = await Deployment.findOne({
      appId: app._id,
      status: 'running',
      _id: { $ne: deployment._id },
    }).sort({ createdAt: -1 });

    const targetImage = previous?.imageTag || deployment.imageTag;

    // Trigger rollback via kubectl
    const result = await k8sSvc.rollback(app.appName, app.namespace, previous?.version);

    // Create rollback deployment record
    await Deployment.create({
      appId:    app._id,
      appName:  app.appName,
      version:  `rollback-${Date.now()}`,
      imageTag: targetImage,
      namespace: app.namespace,
      status:   'running',
      rollbackAvailable: false,
      rolledBackFrom: deployment.version,
      rolledBackAt: new Date(),
      deployedBy: req.user.id,
      logs: [`Rolled back from ${deployment.version} to ${previous?.version || 'previous'}`],
    });

    // Mark current as rolled-back
    await Deployment.findByIdAndUpdate(deployment._id, { status: 'rolled-back', rollbackAvailable: false });
    await Application.findByIdAndUpdate(app._id, { status: 'running' });

    res.json({ success: true, message: `Rollback successful to previous version`, result });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};
