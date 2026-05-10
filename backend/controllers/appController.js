const Application = require('../models/Application');
const Deployment  = require('../models/Deployment');

// ─── Create App ──────────────────────────────────────────────────────────────
exports.createApp = async (req, res) => {
  try {
    const data = { ...req.body, userId: req.user.id };
    const app = await Application.create(data);
    res.status(201).json({ success: true, message: 'Application created', app });
  } catch (err) {
    if (err.code === 11000)
      return res.status(409).json({ success: false, message: 'App name already exists' });
    res.status(400).json({ success: false, message: err.message });
  }
};

// ─── Get All Apps ─────────────────────────────────────────────────────────────
exports.getApps = async (req, res) => {
  try {
    const filter = req.user.role === 'admin' ? {} : { userId: req.user.id };
    const apps = await Application.find(filter)
      .populate('userId', 'name email')
      .sort({ createdAt: -1 });

    // Attach latest deployment status
    const appsWithDeploy = await Promise.all(apps.map(async (app) => {
      const latestDeploy = await Deployment.findOne({ appId: app._id }).sort({ createdAt: -1 });
      return { ...app.toObject(), latestDeployment: latestDeploy };
    }));

    res.json({ success: true, count: apps.length, apps: appsWithDeploy });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Get Single App ───────────────────────────────────────────────────────────
exports.getApp = async (req, res) => {
  try {
    const app = await Application.findById(req.params.id).populate('userId', 'name email');
    if (!app) return res.status(404).json({ success: false, message: 'Application not found' });
    if (req.user.role !== 'admin' && app.userId._id.toString() !== req.user.id)
      return res.status(403).json({ success: false, message: 'Not authorized' });

    const deployments = await Deployment.find({ appId: app._id }).sort({ createdAt: -1 }).limit(10);
    res.json({ success: true, app, deployments });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Update App ───────────────────────────────────────────────────────────────
exports.updateApp = async (req, res) => {
  try {
    const app = await Application.findById(req.params.id);
    if (!app) return res.status(404).json({ success: false, message: 'Application not found' });
    if (req.user.role !== 'admin' && app.userId.toString() !== req.user.id)
      return res.status(403).json({ success: false, message: 'Not authorized' });

    const restricted = ['userId', '_id', 'createdAt'];
    restricted.forEach(f => delete req.body[f]);

    const updated = await Application.findByIdAndUpdate(req.params.id, req.body, { new: true, runValidators: true });
    res.json({ success: true, message: 'Application updated', app: updated });
  } catch (err) {
    res.status(400).json({ success: false, message: err.message });
  }
};

// ─── Delete App ───────────────────────────────────────────────────────────────
exports.deleteApp = async (req, res) => {
  try {
    const app = await Application.findById(req.params.id);
    if (!app) return res.status(404).json({ success: false, message: 'Application not found' });
    if (req.user.role !== 'admin' && app.userId.toString() !== req.user.id)
      return res.status(403).json({ success: false, message: 'Not authorized' });

    await Application.findByIdAndDelete(req.params.id);
    await Deployment.deleteMany({ appId: req.params.id });
    res.json({ success: true, message: 'Application and all deployments deleted' });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};
