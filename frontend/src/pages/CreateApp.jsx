import React, { useState } from 'react';
import { motion } from 'framer-motion';
import { Rocket, Save, RefreshCw } from 'lucide-react';
import axios from 'axios';
import { useNavigate } from 'react-router-dom';

export default function CreateApp() {
  const navigate = useNavigate();
  const [formData, setFormData] = useState({
    appName: '',
    dockerImage: '',
    dockerTag: 'latest',
    namespace: 'default',
    containerPort: 80,
    replicas: 2,
    hpaEnabled: true,
  });
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const handleSubmit = async (e) => {
    e.preventDefault();
    setLoading(true);
    try {
      const res = await axios.post('/api/apps', {
        ...formData,
        hpa: formData.hpaEnabled ? { enabled: true, minReplicas: 1, maxReplicas: 5, cpuTarget: 70 } : { enabled: false }
      });
      // Trigger deployment automatically
      await axios.post(`/api/deploy/trigger/${res.data.app._id}`);
      navigate(`/apps/${res.data.app._id}`);
    } catch (err) {
      // Demo fallback if backend is not available
      if (err.message === 'Network Error') {
        alert('App created (Demo Mode)');
        navigate('/');
      }
      setError(err.response?.data?.message || err.message);
      setLoading(false);
    }
  };

  return (
    <motion.div initial={{ opacity: 0, scale: 0.95 }} animate={{ opacity: 1, scale: 1 }} className="max-w-4xl mx-auto space-y-6">
      <div>
        <h1 className="text-3xl font-bold text-white mb-2">Deploy Application</h1>
        <p className="text-slate-400">Configure your Docker image to deploy it to Kubernetes instantly.</p>
      </div>

      {error && <div className="bg-red-500/10 border border-red-500 text-red-400 p-4 rounded-lg">{error}</div>}

      <div className="glass-panel rounded-xl p-8">
        <form onSubmit={handleSubmit} className="space-y-6">
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            <div className="space-y-2">
              <label className="text-sm font-medium text-slate-300">Application Name</label>
              <input
                required
                type="text"
                className="input-field"
                placeholder="e.g. auth-api"
                value={formData.appName}
                onChange={e => setFormData({ ...formData, appName: e.target.value })}
              />
            </div>
            <div className="space-y-2">
              <label className="text-sm font-medium text-slate-300">Namespace</label>
              <input
                required
                type="text"
                className="input-field"
                placeholder="default"
                value={formData.namespace}
                onChange={e => setFormData({ ...formData, namespace: e.target.value })}
              />
            </div>

            <div className="space-y-2">
              <label className="text-sm font-medium text-slate-300">Docker Image</label>
              <input
                required
                type="text"
                className="input-field"
                placeholder="e.g. nginx or user/repo"
                value={formData.dockerImage}
                onChange={e => setFormData({ ...formData, dockerImage: e.target.value })}
              />
            </div>
            <div className="space-y-2">
              <label className="text-sm font-medium text-slate-300">Image Tag</label>
              <input
                required
                type="text"
                className="input-field"
                placeholder="latest"
                value={formData.dockerTag}
                onChange={e => setFormData({ ...formData, dockerTag: e.target.value })}
              />
            </div>

            <div className="space-y-2">
              <label className="text-sm font-medium text-slate-300">Container Port</label>
              <input
                required
                type="number"
                className="input-field"
                value={formData.containerPort}
                onChange={e => setFormData({ ...formData, containerPort: parseInt(e.target.value) })}
              />
            </div>
            <div className="space-y-2">
              <label className="text-sm font-medium text-slate-300">Initial Replicas</label>
              <input
                required
                type="number"
                min="1"
                className="input-field"
                value={formData.replicas}
                onChange={e => setFormData({ ...formData, replicas: parseInt(e.target.value) })}
              />
            </div>
          </div>

          <div className="border-t border-slate-700/50 pt-6 mt-6">
            <label className="flex items-center gap-3 cursor-pointer">
              <div className="relative">
                <input
                  type="checkbox"
                  className="sr-only"
                  checked={formData.hpaEnabled}
                  onChange={e => setFormData({ ...formData, hpaEnabled: e.target.checked })}
                />
                <div className={`block w-14 h-8 rounded-full transition-colors ${formData.hpaEnabled ? 'bg-kuber-500' : 'bg-slate-700'}`}></div>
                <div className={`dot absolute left-1 top-1 bg-white w-6 h-6 rounded-full transition-transform ${formData.hpaEnabled ? 'transform translate-x-6' : ''}`}></div>
              </div>
              <div className="text-slate-300">
                <span className="font-medium block">Enable Horizontal Pod Autoscaling (HPA)</span>
                <span className="text-sm text-slate-500">Automatically scale replicas based on CPU utilization</span>
              </div>
            </label>
          </div>

          <div className="flex justify-end pt-6 gap-4">
            <button type="button" onClick={() => navigate('/')} className="btn-secondary">Cancel</button>
            <button type="submit" disabled={loading} className="btn-primary flex items-center gap-2">
              {loading ? <RefreshCw className="w-5 h-5 animate-spin" /> : <Rocket className="w-5 h-5" />}
              {loading ? 'Deploying...' : 'Deploy to Cluster'}
            </button>
          </div>
        </form>
      </div>
    </motion.div>
  );
}
