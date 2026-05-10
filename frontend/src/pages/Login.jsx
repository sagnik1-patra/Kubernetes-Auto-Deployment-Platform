import React, { useState } from 'react';
import { motion } from 'framer-motion';
import { Rocket, Lock, Mail } from 'lucide-react';

export default function Login({ onLogin }) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');

  const handleSubmit = (e) => {
    e.preventDefault();
    // Simulate login
    onLogin({ name: 'Admin', role: 'admin', email });
  };

  return (
    <div className="min-h-screen bg-dark-900 flex items-center justify-center relative overflow-hidden font-sans">
      {/* Background effects */}
      <div className="absolute inset-0 z-0">
        <div className="absolute top-[20%] left-[20%] w-[40%] h-[40%] rounded-full bg-kuber-600/20 blur-[120px] animate-pulse-slow"></div>
        <div className="absolute bottom-[10%] right-[20%] w-[30%] h-[30%] rounded-full bg-blue-600/20 blur-[100px] animate-pulse-slow" style={{ animationDelay: '1s' }}></div>
      </div>

      <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="relative z-10 w-full max-w-md p-8 glass-panel rounded-2xl">
        <div className="text-center mb-8">
          <div className="w-16 h-16 mx-auto rounded-2xl bg-gradient-to-br from-kuber-400 to-kuber-600 flex items-center justify-center shadow-lg shadow-kuber-500/30 mb-6">
            <Rocket className="w-8 h-8 text-white" />
          </div>
          <h1 className="text-3xl font-bold text-white tracking-tight mb-2">KubeLaunch</h1>
          <p className="text-slate-400">Kubernetes Auto Deployment Platform</p>
        </div>

        <form onSubmit={handleSubmit} className="space-y-5">
          <div className="relative">
            <Mail className="absolute left-3 top-1/2 -translate-y-1/2 w-5 h-5 text-slate-500" />
            <input
              type="email"
              required
              className="input-field pl-11 py-3"
              placeholder="Email address"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
            />
          </div>
          
          <div className="relative">
            <Lock className="absolute left-3 top-1/2 -translate-y-1/2 w-5 h-5 text-slate-500" />
            <input
              type="password"
              required
              className="input-field pl-11 py-3"
              placeholder="Password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
            />
          </div>

          <div className="flex items-center justify-between text-sm">
            <label className="flex items-center gap-2 text-slate-400 cursor-pointer">
              <input type="checkbox" className="rounded border-slate-700 bg-dark-900 text-kuber-500 focus:ring-kuber-500" />
              Remember me
            </label>
            <a href="#" className="text-kuber-400 hover:text-kuber-300">Forgot password?</a>
          </div>

          <button type="submit" className="w-full btn-primary py-3 text-lg mt-4">
            Sign In
          </button>
        </form>

        <p className="text-center text-slate-500 text-sm mt-8">
          Demo Mode: Enter any credentials to continue
        </p>
      </motion.div>
    </div>
  );
}
