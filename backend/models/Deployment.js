const mongoose = require('mongoose');

const deploymentSchema = new mongoose.Schema({
  appId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'Application',
    required: true,
  },
  appName: { type: String, required: true },
  version: { type: String, required: true },
  imageTag: { type: String, required: true },
  namespace: { type: String, required: true },
  replicas: { type: Number, default: 2 },
  status: {
    type: String,
    enum: ['pending', 'building', 'deploying', 'running', 'failed', 'rolled-back'],
    default: 'pending',
  },
  deployedAt: { type: Date, default: Date.now },
  completedAt: { type: Date },
  rollbackAvailable: { type: Boolean, default: false },
  rolledBackAt: { type: Date },
  rolledBackFrom: { type: String },
  logs: [{ type: String }],
  jenkinsJobId: { type: String },
  jenkinsBuildUrl: { type: String },
  manifestPath: { type: String },
  deployedBy: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
  },
  error: { type: String },
  metrics: {
    cpuUsage: { type: Number, default: 0 },
    memUsage: { type: Number, default: 0 },
    podCount: { type: Number, default: 0 },
  },
}, { timestamps: true });

deploymentSchema.index({ appId: 1, createdAt: -1 });
deploymentSchema.index({ status: 1 });
deploymentSchema.index({ deployedBy: 1 });

module.exports = mongoose.model('Deployment', deploymentSchema);
