import React from 'react';
import { NavLink } from 'react-router-dom';
import { LayoutDashboard, Rocket, Server, Activity, Settings, LogOut } from 'lucide-react';

export default function Sidebar() {
  const links = [
    { name: 'Dashboard', icon: LayoutDashboard, path: '/' },
    { name: 'Deploy App', icon: Rocket, path: '/create' },
    { name: 'Clusters', icon: Server, path: '/clusters' },
    { name: 'Monitoring', icon: Activity, path: '/monitoring' },
    { name: 'Settings', icon: Settings, path: '/settings' },
  ];

  return (
    <div className="w-64 glass-panel border-y-0 border-l-0 flex flex-col z-20">
      <div className="h-16 flex items-center px-6 border-b border-slate-700/50">
        <div className="flex items-center gap-3">
          <div className="w-8 h-8 rounded-lg bg-gradient-to-br from-kuber-400 to-kuber-600 flex items-center justify-center shadow-lg shadow-kuber-500/30">
            <Rocket className="w-5 h-5 text-white" />
          </div>
          <span className="font-bold text-xl tracking-tight text-white">KubeLaunch</span>
        </div>
      </div>

      <div className="flex-1 py-6 px-4 space-y-2">
        {links.map((link) => (
          <NavLink
            key={link.name}
            to={link.path}
            className={({ isActive }) =>
              `flex items-center gap-3 px-4 py-3 rounded-xl transition-all duration-200 ${
                isActive
                  ? 'bg-kuber-500/10 text-kuber-400 font-medium border border-kuber-500/20 shadow-inner'
                  : 'text-slate-400 hover:text-slate-200 hover:bg-white/5'
              }`
            }
          >
            <link.icon className="w-5 h-5" />
            {link.name}
          </NavLink>
        ))}
      </div>

      <div className="p-4 border-t border-slate-700/50">
        <button className="flex items-center gap-3 px-4 py-3 w-full rounded-xl text-slate-400 hover:text-red-400 hover:bg-red-500/10 transition-colors">
          <LogOut className="w-5 h-5" />
          Logout
        </button>
      </div>
    </div>
  );
}
