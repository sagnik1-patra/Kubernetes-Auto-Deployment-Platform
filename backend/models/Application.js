const mongoose = require('mongoose');

const applicationSchema = new mongoose.Schema({
  appName: {
    type: String,
    required: [true, 'App name is required'],
    trim: true,
    unique: true,
    minlength: [2, 'App name must be at least 2 characters'],
    maxlength: [63, 'App name cannot exceed 63 characters'],
    match: [/^[a-z0-9-]+$/, 'App name must be lowercase alphanumeric with hyphens only'],
  },
  repoUrl: {
    type: String,
    required: [true, 'GitHub repo URL is required'],
    match: [/^https?:\/\/.+/, 'Must be a valid URL'],
  },
  dockerImage: {
    type: String,
    required: [true, 'Docker image is required'],
    trim: true,
  },
  dockerTag: { type: String, default: 'latest' },
  containerPort: { type: Number, required: true, min: 1, max: 65535, default: 3000 },
  namespace: { type: String, default: 'default', trim: true },
  replicas: { type: Number, default: 2, min: 1, max: 100 },
  envVariables: [{
    key:   { type: String, required: true },
    value: { type: String, required: true },
    secret: { type: Boolean, default: false },
  }],
  cpuLimit:    { type: String, default: '500m' },
  memoryLimit: { type: String, default: '512Mi' },
  cpuRequest:  { type: String, default: '250m' },
  memoryRequest: { type: String, default: '256Mi' },
  hpa: {
    enabled:    { type: Boolean, default: true },
    minReplicas: { type: Number, default: 1 },
    maxReplicas: { type: Number, default: 10 },
    cpuTarget:   { type: Number, default: 70 },
    memTarget:   { type: Number, default: 80 },
  },
  serviceType: {
    type: String,
    enum: ['ClusterIP', 'NodePort', 'LoadBalancer'],
    default: 'ClusterIP',
  },
  ingressHost: { type: String, default: '' },
  status: {
    type: String,
    enum: ['pending', 'building', 'deploying', 'running', 'failed', 'stopped'],
    default: 'pending',
  },
  userId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true,
  },
  clusterId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'Cluster',
  },
  branch: { type: String, default: 'main' },
  lastDeployedAt: { type: Date },
}, { timestamps: true });

applicationSchema.index({ userId: 1 });
applicationSchema.index({ status: 1 });
applicationSchema.index({ namespace: 1 });

module.exports = mongoose.model('Application', applicationSchema);
