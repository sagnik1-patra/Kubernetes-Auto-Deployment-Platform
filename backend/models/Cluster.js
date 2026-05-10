const mongoose = require('mongoose');

const clusterSchema = new mongoose.Schema({
  clusterName: { type: String, required: true, trim: true },
  provider: {
    type: String,
    enum: ['minikube', 'eks', 'gke', 'aks', 'custom'],
    default: 'minikube',
  },
  region: { type: String, default: '' },
  kubeConfig: { type: String, default: '', select: false },
  apiServerUrl: { type: String, default: '' },
  status: {
    type: String,
    enum: ['active', 'inactive', 'error', 'connecting'],
    default: 'connecting',
  },
  nodes: { type: Number, default: 0 },
  k8sVersion: { type: String, default: '' },
  addedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
  isDefault: { type: Boolean, default: false },
  lastHealthCheck: { type: Date },
  metrics: {
    totalCpu:    { type: String, default: '0' },
    totalMemory: { type: String, default: '0' },
    cpuUsed:     { type: Number, default: 0 },
    memUsed:     { type: Number, default: 0 },
  },
}, { timestamps: true });

module.exports = mongoose.model('Cluster', clusterSchema);
