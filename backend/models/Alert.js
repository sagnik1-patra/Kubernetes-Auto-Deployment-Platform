const mongoose = require('mongoose');

const alertSchema = new mongoose.Schema({
  appId: { type: mongoose.Schema.Types.ObjectId, ref: 'Application' },
  appName: { type: String, default: 'platform' },
  type: {
    type: String,
    enum: ['crash-loop', 'high-cpu', 'high-memory', 'deploy-fail', 'image-pull-error', 'oom-kill', 'node-down', 'info'],
    required: true,
  },
  message: { type: String, required: true },
  severity: {
    type: String,
    enum: ['info', 'warning', 'critical'],
    default: 'info',
  },
  resolved: { type: Boolean, default: false },
  resolvedAt: { type: Date },
  channels: [{ type: String, enum: ['slack', 'discord', 'email'] }],
  sentAt: { type: Date, default: Date.now },
  metadata: { type: mongoose.Schema.Types.Mixed, default: {} },
}, { timestamps: true });

alertSchema.index({ appId: 1, createdAt: -1 });
alertSchema.index({ severity: 1, resolved: 1 });

module.exports = mongoose.model('Alert', alertSchema);
