// =============================================================================
// KubeLaunch – Backend API Server Entry Point
// =============================================================================
require('dotenv').config();
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');
const rateLimit = require('express-rate-limit');
const mongoose = require('mongoose');
const http = require('http');
const WebSocket = require('ws');
const path = require('path');
const fs = require('fs');

const app = express();
const server = http.createServer(app);

// ─── WebSocket Server (for live logs) ────────────────────────────────────────
const wss = new WebSocket.Server({ server, path: '/ws/logs' });
wss.on('connection', (ws, req) => {
  console.log('[WS] Client connected:', req.url);
  ws.send(JSON.stringify({ type: 'connected', message: 'KubeLaunch log stream ready' }));

  // Ping/pong heartbeat
  ws.isAlive = true;
  ws.on('pong', () => { ws.isAlive = true; });

  ws.on('message', (msg) => {
    try {
      const data = JSON.parse(msg.toString());
      if (data.type === 'subscribe' && data.app) {
        ws.subscribedApp = data.app;
        ws.send(JSON.stringify({ type: 'subscribed', app: data.app }));
        // Start log streaming for this app
        streamDemoLogs(ws, data.app);
      }
    } catch (e) { /* ignore */ }
  });

  ws.on('close', () => console.log('[WS] Client disconnected'));
});

// Heartbeat interval
setInterval(() => {
  wss.clients.forEach((ws) => {
    if (!ws.isAlive) return ws.terminate();
    ws.isAlive = false;
    ws.ping();
  });
}, 30000);

// Demo log streaming function
function streamDemoLogs(ws, app) {
  const levels = ['INFO', 'INFO', 'WARN', 'ERROR', 'DEBUG'];
  const messages = [
    `Application ${app} running on port 3000`,
    `GET /api/health 200 12ms`,
    `POST /api/deploy 201 142ms`,
    `HPA scaling: 2 → 3 replicas`,
    `Prometheus metrics scraped`,
    `JWT validated for user: admin`,
    `Pod scheduled on node: worker-1`,
    `Memory usage: 64%`,
    `CPU usage: 45%`,
  ];

  const interval = setInterval(() => {
    if (ws.readyState !== WebSocket.OPEN) {
      clearInterval(interval);
      return;
    }
    const level = levels[Math.floor(Math.random() * levels.length)];
    const msg = messages[Math.floor(Math.random() * messages.length)];
    ws.send(JSON.stringify({
      type: 'log',
      timestamp: new Date().toISOString(),
      level,
      message: `[${app}] ${msg}`,
    }));
  }, 1500);
}

// ─── Middleware ───────────────────────────────────────────────────────────────
app.use(helmet({
  crossOriginResourcePolicy: { policy: 'cross-origin' },
  contentSecurityPolicy: false,
}));

app.use(cors({
  origin: process.env.CORS_ORIGIN || 'http://localhost:3000',
  credentials: true,
  methods: ['GET', 'POST', 'PUT', 'DELETE', 'PATCH', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization'],
}));

app.use(express.json({ limit: '10mb' }));
app.use(express.urlencoded({ extended: true, limit: '10mb' }));

// Logging
const logDir = path.join(__dirname, '../logs');
if (!fs.existsSync(logDir)) fs.mkdirSync(logDir, { recursive: true });
const accessLogStream = fs.createWriteStream(path.join(logDir, 'access.log'), { flags: 'a' });
app.use(morgan('combined', { stream: accessLogStream }));
app.use(morgan('dev'));

// ─── Rate Limiting ────────────────────────────────────────────────────────────
const globalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 min
  max: 200,
  standardHeaders: true,
  legacyHeaders: false,
  message: { success: false, message: 'Too many requests, please try again later.' },
});
app.use('/api/', globalLimiter);

const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 10,
  message: { success: false, message: 'Too many auth attempts, please try again in 15 minutes.' },
});

// ─── Routes ───────────────────────────────────────────────────────────────────
const apiRoutes = require('./routes/index');

app.use('/api', apiRoutes);

// ─── Health Check ─────────────────────────────────────────────────────────────
app.get('/api/health', (req, res) => {
  res.json({
    status: 'healthy',
    service: 'KubeLaunch Backend',
    version: '1.0.0',
    timestamp: new Date().toISOString(),
    environment: process.env.NODE_ENV,
    uptime: Math.floor(process.uptime()),
    database: mongoose.connection.readyState === 1 ? 'connected' : 'disconnected',
    demoMode: process.env.K8S_DEMO_MODE === 'true',
  });
});

// ─── API Docs (simple) ────────────────────────────────────────────────────────
app.get('/api-docs', (req, res) => {
  res.json({
    service: 'KubeLaunch API',
    version: '1.0.0',
    endpoints: {
      auth:    ['POST /api/auth/register', 'POST /api/auth/login'],
      apps:    ['GET /api/apps', 'POST /api/apps', 'GET /api/apps/:id', 'PUT /api/apps/:id', 'DELETE /api/apps/:id'],
      deploy:  ['POST /api/deploy/:appId', 'GET /api/deployments', 'GET /api/deployments/:id', 'POST /api/rollback/:deploymentId'],
      monitor: ['GET /api/metrics/cluster', 'GET /api/metrics/app/:appId', 'GET /api/logs/:appId', 'GET /api/pods/:namespace', 'GET /api/services/:namespace'],
      alerts:  ['POST /api/alerts/configure', 'GET /api/alerts'],
    },
  });
});

// ─── 404 Handler ─────────────────────────────────────────────────────────────
app.use('*', (req, res) => {
  res.status(404).json({ success: false, message: `Route ${req.method} ${req.originalUrl} not found` });
});

// ─── Error Handler ────────────────────────────────────────────────────────────
const errorHandler = require('./middleware/errorHandler');
app.use(errorHandler);

// ─── Database & Start ─────────────────────────────────────────────────────────
const PORT = process.env.PORT || 5000;
const MONGODB_URI = process.env.MONGODB_URI || 'mongodb://localhost:27017/kubelaunch';

mongoose.connect(MONGODB_URI, {
  serverSelectionTimeoutMS: 5000,
  socketTimeoutMS: 45000,
})
.then(() => {
  console.log(`\n✔ MongoDB connected: ${MONGODB_URI}`);
  server.listen(PORT, () => {
    console.log(`\n🚀 KubeLaunch Backend running on port ${PORT}`);
    console.log(`   REST API:  http://localhost:${PORT}/api`);
    console.log(`   API Docs:  http://localhost:${PORT}/api-docs`);
    console.log(`   Health:    http://localhost:${PORT}/api/health`);
    console.log(`   WebSocket: ws://localhost:${PORT}/ws/logs`);
    console.log(`   Mode:      ${process.env.K8S_DEMO_MODE === 'true' ? 'DEMO (no live cluster)' : 'LIVE'}\n`);
  });
})
.catch((err) => {
  console.warn(`⚠ MongoDB connection failed: ${err.message}`);
  console.warn('  Starting in DEMO MODE (in-memory data)...\n');
  // Start server anyway in demo mode
  server.listen(PORT, () => {
    console.log(`🚀 KubeLaunch Backend running on port ${PORT} [DEMO MODE]`);
    console.log(`   REST API:  http://localhost:${PORT}/api\n`);
  });
});

// Graceful shutdown
process.on('SIGTERM', async () => {
  console.log('SIGTERM received – shutting down gracefully...');
  server.close(async () => {
    await mongoose.disconnect();
    console.log('Server closed');
    process.exit(0);
  });
});

module.exports = { app, server };
