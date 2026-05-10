import React, { useContext } from 'react';
import { Bell, Search, User as UserIcon } from 'lucide-react';
import { AuthContext } from '../App';

export default function Header() {
  const { user } = useContext(AuthContext);

  return (
    <header className="h-16 glass-panel border-x-0 border-t-0 flex items-center justify-between px-6 z-20">
      <div className="flex items-center gap-4 flex-1">
        <div className="relative w-96">
          <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-slate-500" />
          <input
            type="text"
            placeholder="Search deployments, pods, or logs..."
            className="input-field pl-10 h-10 w-full bg-dark-800/50 border-slate-700/50"
          />
        </div>
      </div>

      <div className="flex items-center gap-6">
        <button className="relative text-slate-400 hover:text-white transition-colors">
          <Bell className="w-5 h-5" />
          <span className="absolute -top-1 -right-1 w-2.5 h-2.5 bg-red-500 rounded-full border-2 border-dark-900"></span>
        </button>
        
        <div className="flex items-center gap-3 pl-6 border-l border-slate-700/50">
          <div className="flex flex-col items-end">
            <span className="text-sm font-medium text-white">{user.name}</span>
            <span className="text-xs text-slate-400 capitalize">{user.role}</span>
          </div>
          <div className="w-9 h-9 rounded-full bg-gradient-to-tr from-slate-700 to-slate-600 flex items-center justify-center border border-slate-500">
            <UserIcon className="w-5 h-5 text-slate-300" />
          </div>
        </div>
      </div>
    </header>
  );
}
