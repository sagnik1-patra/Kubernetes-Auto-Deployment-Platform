import React, { useState } from 'react';
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import Sidebar from './components/Sidebar';
import Header from './components/Header';
import Dashboard from './pages/Dashboard';
import CreateApp from './pages/CreateApp';
import AppDetails from './pages/AppDetails';
import Login from './pages/Login';

// Mock auth for demo purposes (to quickly see UI)
export const AuthContext = React.createContext(null);

function App() {
  const [user, setUser] = useState({ name: 'Admin User', role: 'admin' });

  if (!user) {
    return <Login onLogin={setUser} />;
  }

  return (
    <AuthContext.Provider value={{ user, setUser }}>
      <BrowserRouter>
        <div className="flex h-screen bg-dark-900 overflow-hidden font-sans">
          {/* Background effects */}
          <div className="fixed inset-0 z-0 overflow-hidden pointer-events-none">
            <div className="absolute -top-[30%] -left-[10%] w-[70%] h-[70%] rounded-full bg-kuber-900/20 blur-[120px]"></div>
            <div className="absolute top-[60%] -right-[10%] w-[50%] h-[50%] rounded-full bg-slate-800/40 blur-[100px]"></div>
          </div>

          {/* Sidebar */}
          <Sidebar />

          {/* Main content wrapper */}
          <div className="flex-1 flex flex-col z-10 relative">
            <Header />
            <main className="flex-1 overflow-y-auto p-6 scrollbar-hide">
              <div className="max-w-7xl mx-auto">
                <Routes>
                  <Route path="/" element={<Dashboard />} />
                  <Route path="/create" element={<CreateApp />} />
                  <Route path="/apps/:id" element={<AppDetails />} />
                  <Route path="*" element={<Navigate to="/" replace />} />
                </Routes>
              </div>
            </main>
          </div>
        </div>
      </BrowserRouter>
    </AuthContext.Provider>
  );
}

export default App;
