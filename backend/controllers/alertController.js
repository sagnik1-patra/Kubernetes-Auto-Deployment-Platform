const Alert = require('../models/Alert');
const alertSvc = require('../services/alertService');

exports.configureAlert = async (req, res) => {
  try {
    const { appId, type, message, severity, channels } = req.body;
    const alert = await Alert.create({ appId, appName: req.body.appName || 'platform', type, message, severity, channels: channels || ['slack'] });
    await alertSvc.dispatch(alert);
    res.status(201).json({ success: true, message: 'Alert configured and sent', alert });
  } catch (err) {
    res.status(400).json({ success: false, message: err.message });
  }
};

exports.getAlerts = async (req, res) => {
  try {
    const { severity, resolved, appId, limit = 50 } = req.query;
    const filter = {};
    if (severity) filter.severity = severity;
    if (resolved !== undefined) filter.resolved = resolved === 'true';
    if (appId) filter.appId = appId;
    const alerts = await Alert.find(filter)
      .populate('appId', 'appName')
      .sort({ createdAt: -1 })
      .limit(parseInt(limit));
    res.json({ success: true, count: alerts.length, alerts });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

exports.resolveAlert = async (req, res) => {
  try {
    const alert = await Alert.findByIdAndUpdate(req.params.id, { resolved: true, resolvedAt: new Date() }, { new: true });
    if (!alert) return res.status(404).json({ success: false, message: 'Alert not found' });
    res.json({ success: true, message: 'Alert resolved', alert });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};
