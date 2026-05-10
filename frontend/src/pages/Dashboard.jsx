import React, { useState, useEffect } from 'react';
import { motion } from 'framer-motion';
import { Server, Activity, CheckCircle, XCircle, ArrowUpRight, Box, Cpu } from 'lucide-react';
import { Link } from 'react-router-dom';
import axios from 'axios';
import { LineChart, Line, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer, AreaChart, Area } from 'recharts';

export default function Dashboard() {
  const [summary, setSummary] = useState(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    // Fetch summary data
    axios.get('/api/summary')
      .then(res => {
        setSummary(res.data.summary);
        setLoading(false);
      })
      .catch(err => {
        console.error('Failed to fetch summary', err);
        // Fallback for demo
        setSummary({
          totalApps: 12,
          totalDeploys: 156,
          failedDeploys: 3,
          successRate: 98,
          unresolvedAlerts: 1,
          clusterMetrics: { cpuUsage: 45, memUsage: 62, activePods: 42, nodesReady: 3, totalNodes: 3 },
          recentDeploys: [
            { _id: '1', appId: { appName: 'auth-service' }, version: 'v1.0.4', status: 'running', createdAt: new Date().toISOString() },
            { _id: '2', appId: { appName: 'payment-gateway' }, version: 'v2.1.0', status: 'deploying', createdAt: new Date().toISOString() },
            { _id: '3', appId: { appName: 'frontend-ui' }, version: 'v3.0.1', status: 'failed', createdAt: new Date().toISOString() },
          ]
        });
        setLoading(false);
      });
  }, []);

  if (loading) return <div className="text-center py-20">Loading dashboard...</div>;

  const mockChartData = Array.from({ length: 10 }).map((_, i) => ({
    time: `10:${i}0`,
    cpu: Math.random() * 40 + 20,
    mem: Math.random() * 30 + 50,
  }));

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <div className="flex justify-between items-center mb-8">
        <div>
          <h1 className="text-3xl font-bold text-white mb-2">Platform Overview</h1>
          <p className="text-slate-400">Monitor your Kubernetes deployments and cluster health.</p>
        </div>
        <Link to="/create" className="btn-primary flex items-center gap-2">
          <ArrowUpRight className="w-5 h-5" />
          New Deployment
        </Link>
      </div>

      {/* Top Stats */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
        <StatCard title="Total Apps" value={summary.totalApps} icon={Box} color="kuber" />
        <StatCard title="Success Rate" value={`${summary.successRate}%`} icon={CheckCircle} color="green" />
        <StatCard title="Active Pods" value={summary.clusterMetrics.activePods} icon={Server} color="blue" />
        <StatCard title="Alerts" value={summary.unresolvedAlerts} icon={XCircle} color="red" alert={summary.unresolvedAlerts > 0} />
      </div>

      {/* Charts & Cluster Health */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        <div className="lg:col-span-2 glass-panel rounded-xl p-6">
          <h2 className="text-xl font-bold text-white mb-6 flex items-center gap-2">
            <Activity className="w-5 h-5 text-kuber-400" /> Cluster Resource Usage
          </h2>
          <div className="h-72 w-full">
            <ResponsiveContainer width="100%" height="100%">
              <AreaChart data={mockChartData}>
                <defs>
                  <linearGradient id="colorCpu" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="5%" stopColor="#14b8a6" stopOpacity={0.3}/>
                    <stop offset="95%" stopColor="#14b8a6" stopOpacity={0}/>
                  </linearGradient>
                </defs>
                <CartesianGrid strokeDasharray="3 3" stroke="#334155" />
                <XAxis dataKey="time" stroke="#94a3b8" />
                <YAxis stroke="#94a3b8" />
                <Tooltip contentStyle={{ backgroundColor: '#1e293b', borderColor: '#334155' }} />
                <Area type="monotone" dataKey="cpu" stroke="#14b8a6" fillOpacity={1} fill="url(#colorCpu)" />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        </div>

        <div className="glass-panel rounded-xl p-6">
          <h2 className="text-xl font-bold text-white mb-6">Cluster Health</h2>
          <div className="space-y-6">
            <div className="bg-dark-900/50 p-4 rounded-lg border border-slate-700">
              <div className="flex justify-between text-sm mb-2">
                <span className="text-slate-400">CPU Usage</span>
                <span className="text-white font-mono">{summary.clusterMetrics.cpuUsage}%</span>
              </div>
              <div className="w-full bg-dark-700 rounded-full h-2">
                <div className="bg-kuber-500 h-2 rounded-full" style={{ width: `${summary.clusterMetrics.cpuUsage}%` }}></div>
              </div>
            </div>

            <div className="bg-dark-900/50 p-4 rounded-lg border border-slate-700">
              <div className="flex justify-between text-sm mb-2">
                <span className="text-slate-400">Memory Usage</span>
                <span className="text-white font-mono">{summary.clusterMetrics.memUsage}%</span>
              </div>
              <div className="w-full bg-dark-700 rounded-full h-2">
                <div className="bg-blue-500 h-2 rounded-full" style={{ width: `${summary.clusterMetrics.memUsage}%` }}></div>
              </div>
            </div>

            <div className="bg-dark-900/50 p-4 rounded-lg border border-slate-700">
               <div className="flex justify-between text-sm">
                <span className="text-slate-400">Nodes Ready</span>
                <span className="text-green-400 font-mono">{summary.clusterMetrics.nodesReady} / {summary.clusterMetrics.totalNodes}</span>
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* Recent Deployments */}
      <div className="glass-panel rounded-xl p-6">
        <h2 className="text-xl font-bold text-white mb-6">Recent Deployments</h2>
        <div className="overflow-x-auto">
          <table className="w-full text-left">
            <thead>
              <tr className="text-slate-400 border-b border-slate-700">
                <th className="pb-3 font-medium">Application</th>
                <th className="pb-3 font-medium">Version</th>
                <th className="pb-3 font-medium">Status</th>
                <th className="pb-3 font-medium">Time</th>
                <th className="pb-3 font-medium">Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-800">
              {summary.recentDeploys.map((dep) => (
                <tr key={dep._id} className="hover:bg-white/5 transition-colors">
                  <td className="py-4 text-white font-medium">{dep.appId?.appName || 'Unknown'}</td>
                  <td className="py-4 text-slate-300 font-mono text-sm">{dep.version}</td>
                  <td className="py-4">
                    <span className={`px-3 py-1 rounded-full text-xs font-medium border ${
                      dep.status === 'running' ? 'bg-green-500/10 text-green-400 border-green-500/20' :
                      dep.status === 'failed' ? 'bg-red-500/10 text-red-400 border-red-500/20' :
                      'bg-blue-500/10 text-blue-400 border-blue-500/20'
                    }`}>
                      {dep.status}
                    </span>
                  </td>
                  <td className="py-4 text-slate-400 text-sm">
                    {new Date(dep.createdAt).toLocaleTimeString()}
                  </td>
                  <td className="py-4">
                    <Link to={`/apps/${dep.appId?._id}`} className="text-kuber-400 hover:text-kuber-300 text-sm font-medium">
                      View Details
                    </Link>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </motion.div>
  );
}

function StatCard({ title, value, icon: Icon, color, alert }) {
  const colors = {
    kuber: 'from-kuber-500/20 to-kuber-500/0 text-kuber-400 border-kuber-500/20',
    green: 'from-green-500/20 to-green-500/0 text-green-400 border-green-500/20',
    blue: 'from-blue-500/20 to-blue-500/0 text-blue-400 border-blue-500/20',
    red: 'from-red-500/20 to-red-500/0 text-red-400 border-red-500/20',
  };

  return (
    <div className={`glass-panel rounded-xl p-6 relative overflow-hidden group ${alert ? 'border-red-500/50 animate-pulse-slow' : ''}`}>
      <div className={`absolute inset-0 bg-gradient-to-b ${colors[color]} opacity-50 group-hover:opacity-100 transition-opacity`}></div>
      <div className="relative z-10 flex justify-between items-start">
        <div>
          <p className="text-slate-400 text-sm font-medium mb-1">{title}</p>
          <h3 className="text-3xl font-bold text-white">{value}</h3>
        </div>
        <div className={`p-3 rounded-lg bg-dark-900 border ${colors[color].split(' ')[3]}`}>
          <Icon className={`w-6 h-6 ${colors[color].split(' ')[2]}`} />
        </div>
      </div>
    </div>
  );
}
