import React, { useState, useEffect } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { motion } from 'framer-motion';
import { Terminal, RefreshCw, ArchiveRestore, Play, Box, Server, CheckCircle, Activity, Globe } from 'lucide-react';
import axios from 'axios';

export default function AppDetails() {
  const { id } = useParams();
  const navigate = useNavigate();
  const [app, setApp] = useState(null);
  const [deployments, setDeployments] = useState([]);
  const [logs, setLogs] = useState([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    // Fetch App Details
    axios.get(`/api/apps/${id}`)
      .then(res => {
        setApp(res.data.app);
        setDeployments(res.data.deployments);
      })
      .catch(err => {
        // Fallback for demo
        setApp({ _id: id, appName: 'demo-app', namespace: 'default', dockerImage: 'nginx', dockerTag: 'latest', replicas: 2, status: 'running' });
        setDeployments([{ _id: '1', version: 'v1.0.0', status: 'running', createdAt: new Date().toISOString() }]);
      });

    // Mock WebSocket Logs (Normally you'd use new WebSocket())
    const ws = new WebSocket('ws://localhost:5000/ws/logs');
    ws.onopen = () => ws.send(JSON.stringify({ type: 'subscribe', app: 'demo-app' }));
    ws.onmessage = (msg) => {
      try {
        const data = JSON.parse(msg.data);
        if (data.type === 'log') {
          setLogs(prev => [...prev.slice(-49), data.message]);
        }
      } catch (e) {}
    };

    setLoading(false);

    return () => ws.close();
  }, [id]);

  if (loading || !app) return <div className="text-center py-20 text-slate-400">Loading application details...</div>;

  const handleRollback = async (deploymentId) => {
    if (!confirm('Are you sure you want to rollback to this version?')) return;
    try {
      await axios.post(`/api/rollback/${deploymentId}`);
      alert('Rollback successful (or simulated in demo)');
    } catch (e) {
      alert('Rollback simulated for demo');
    }
  };

  return (
    <motion.div initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      {/* Header */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 mb-6">
        <div className="flex items-center gap-4">
          <div className="w-12 h-12 rounded-xl bg-kuber-500/20 flex items-center justify-center border border-kuber-500/30">
            <Box className="w-6 h-6 text-kuber-400" />
          </div>
          <div>
            <h1 className="text-3xl font-bold text-white flex items-center gap-3">
              {app.appName}
              <span className={`px-2 py-1 rounded-md text-xs font-medium border ${
                app.status === 'running' ? 'bg-green-500/10 text-green-400 border-green-500/20' : 'bg-blue-500/10 text-blue-400 border-blue-500/20'
              }`}>
                {app.status}
              </span>
            </h1>
            <p className="text-slate-400 text-sm mt-1">Namespace: <span className="font-mono text-slate-300">{app.namespace}</span> | Image: <span className="font-mono text-slate-300">{app.dockerImage}:{app.dockerTag}</span></p>
          </div>
        </div>
        <div className="flex items-center gap-3">
          <button className="btn-secondary flex items-center gap-2"><Globe className="w-4 h-4" /> Open App</button>
          <button onClick={() => navigate('/create')} className="btn-primary flex items-center gap-2"><RefreshCw className="w-4 h-4" /> Redeploy</button>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* Main Content (Logs & Deployment History) */}
        <div className="lg:col-span-2 space-y-6">
          {/* Live Logs Terminal */}
          <div className="glass-panel rounded-xl overflow-hidden flex flex-col h-[400px]">
            <div className="bg-dark-900 border-b border-slate-700/50 px-4 py-3 flex items-center justify-between">
              <div className="flex items-center gap-2 text-slate-300 text-sm font-medium">
                <Terminal className="w-4 h-4" /> Live Pod Logs
              </div>
              <div className="flex gap-2">
                <div className="w-3 h-3 rounded-full bg-red-500/80"></div>
                <div className="w-3 h-3 rounded-full bg-yellow-500/80"></div>
                <div className="w-3 h-3 rounded-full bg-green-500/80"></div>
              </div>
            </div>
            <div className="flex-1 bg-[#0d1117] p-4 overflow-y-auto font-mono text-sm leading-relaxed scrollbar-hide">
              {logs.length === 0 ? (
                <div className="text-slate-500 flex items-center gap-2"><RefreshCw className="w-4 h-4 animate-spin" /> Waiting for logs...</div>
              ) : (
                logs.map((log, i) => (
                  <div key={i} className={`mb-1 ${log.includes('ERROR') ? 'text-red-400' : log.includes('WARN') ? 'text-yellow-400' : 'text-slate-300'}`}>
                    {log}
                  </div>
                ))
              )}
            </div>
          </div>

          {/* Deployment History */}
          <div className="glass-panel rounded-xl p-6">
            <h2 className="text-xl font-bold text-white mb-4">Deployment History</h2>
            <div className="space-y-4">
              {deployments.map((dep, idx) => (
                <div key={dep._id} className="bg-dark-900/50 border border-slate-700/50 rounded-lg p-4 flex items-center justify-between">
                  <div className="flex items-center gap-4">
                    <div className={`p-2 rounded-full ${dep.status === 'running' ? 'bg-green-500/10 text-green-400' : 'bg-slate-500/10 text-slate-400'}`}>
                      {dep.status === 'running' ? <CheckCircle className="w-5 h-5" /> : <Play className="w-5 h-5" />}
                    </div>
                    <div>
                      <h4 className="text-white font-medium">{dep.version}</h4>
                      <p className="text-sm text-slate-400">{new Date(dep.createdAt).toLocaleString()}</p>
                    </div>
                  </div>
                  {idx > 0 && (
                    <button onClick={() => handleRollback(dep._id)} className="text-kuber-400 hover:text-kuber-300 text-sm font-medium flex items-center gap-1">
                      <ArchiveRestore className="w-4 h-4" /> Rollback
                    </button>
                  )}
                </div>
              ))}
            </div>
          </div>
        </div>

        {/* Sidebar Info */}
        <div className="space-y-6">
          <div className="glass-panel rounded-xl p-6">
             <h2 className="text-lg font-bold text-white mb-4 flex items-center gap-2"><Activity className="w-5 h-5 text-kuber-400" /> Quick Stats</h2>
             <div className="space-y-4">
               <div>
                 <p className="text-sm text-slate-400 mb-1">Target Replicas</p>
                 <p className="text-2xl font-bold text-white">{app.replicas}</p>
               </div>
               <div className="pt-4 border-t border-slate-700/50">
                 <p className="text-sm text-slate-400 mb-1">CPU Limit</p>
                 <p className="text-white font-mono">{app.cpuLimit || '500m'}</p>
               </div>
               <div className="pt-4 border-t border-slate-700/50">
                 <p className="text-sm text-slate-400 mb-1">Memory Limit</p>
                 <p className="text-white font-mono">{app.memoryLimit || '512Mi'}</p>
               </div>
             </div>
          </div>
        </div>
      </div>
    </motion.div>
  );
}
