const k8sSvc     = require('../services/kubernetesService');
const metricsSvc = require('../services/metricsService');
const Application = require('../models/Application');

// ─── Cluster Metrics ──────────────────────────────────────────────────────────
exports.getClusterMetrics = async (req, res) => {
  try {
    const metrics = await metricsSvc.getClusterMetrics();
    res.json({ success: true, metrics });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── App Metrics ──────────────────────────────────────────────────────────────
exports.getAppMetrics = async (req, res) => {
  try {
    const app = await Application.findById(req.params.appId);
    if (!app) return res.status(404).json({ success: false, message: 'App not found' });
    const metrics = await metricsSvc.getAppMetrics(app.appName, app.namespace);
    res.json({ success: true, metrics });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Pod Logs ─────────────────────────────────────────────────────────────────
exports.getLogs = async (req, res) => {
  try {
    const app = await Application.findById(req.params.appId);
    if (!app) return res.status(404).json({ success: false, message: 'App not found' });

    const { lines = 100, since = '1h' } = req.query;
    const logs = await k8sSvc.getLogs(app.appName, app.namespace, parseInt(lines), since);
    res.json({ success: true, appName: app.appName, namespace: app.namespace, logs });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Get Pods ─────────────────────────────────────────────────────────────────
exports.getPods = async (req, res) => {
  try {
    const { namespace } = req.params;
    const pods = await k8sSvc.getPods(namespace);
    res.json({ success: true, namespace, count: pods.length, pods });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Get Services ─────────────────────────────────────────────────────────────
exports.getServices = async (req, res) => {
  try {
    const { namespace } = req.params;
    const services = await k8sSvc.getServices(namespace);
    res.json({ success: true, namespace, count: services.length, services });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Get Nodes ────────────────────────────────────────────────────────────────
exports.getNodes = async (req, res) => {
  try {
    const nodes = await k8sSvc.getNodes();
    res.json({ success: true, count: nodes.length, nodes });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// ─── Dashboard Summary ────────────────────────────────────────────────────────
exports.getDashboardSummary = async (req, res) => {
  try {
    const Application = require('../models/Application');
    const Deployment  = require('../models/Deployment');
    const Alert       = require('../models/Alert');

    const [totalApps, totalDeploys, failedDeploys, unresolvedAlerts, clusterMetrics] = await Promise.all([
      Application.countDocuments(req.user.role === 'admin' ? {} : { userId: req.user.id }),
      Deployment.countDocuments({}),
      Deployment.countDocuments({ status: 'failed' }),
      Alert.countDocuments({ resolved: false }),
      metricsSvc.getClusterMetrics(),
    ]);

    const recentDeploys = await Deployment.find({})
      .sort({ createdAt: -1 }).limit(5)
      .populate('appId', 'appName');

    res.json({
      success: true,
      summary: {
        totalApps,
        totalDeploys,
        failedDeploys,
        successRate: totalDeploys > 0 ? Math.round(((totalDeploys - failedDeploys) / totalDeploys) * 100) : 0,
        unresolvedAlerts,
        clusterMetrics,
        recentDeploys,
      },
    });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};
