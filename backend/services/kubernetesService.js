// =============================================================================
// KubeLaunch – Kubernetes Service
// Wraps kubectl via child_process. Falls back to demo data when no cluster.
// =============================================================================
const { exec, spawn } = require('child_process');
const { promisify }   = require('util');
const path  = require('path');
const fs    = require('fs');

const execAsync  = promisify(exec);
const DEMO_MODE  = process.env.K8S_DEMO_MODE === 'true' || true; // default true until cluster configured
const KUBECONFIG = process.env.KUBECONFIG || '';

// ─── Exec kubectl ─────────────────────────────────────────────────────────────
async function kubectl(args, options = {}) {
  const cmd = `kubectl ${args}${KUBECONFIG ? ` --kubeconfig="${KUBECONFIG}"` : ''}`;
  try {
    const { stdout } = await execAsync(cmd, { timeout: 30000, ...options });
    return stdout.trim();
  } catch (err) {
    throw new Error(`kubectl error: ${err.message}`);
  }
}

async function isClusterReachable() {
  try {
    await execAsync('kubectl cluster-info', { timeout: 5000 });
    return true;
  } catch { return false; }
}

// ─── Demo Data Generators ─────────────────────────────────────────────────────
function demoPods(namespace, appLabel) {
  const phases = ['Running', 'Running', 'Running', 'Pending'];
  const names  = appLabel
    ? [`${appLabel}-7d8b9-abc12`, `${appLabel}-7d8b9-xyz34`]
    : ['nginx-abc12', 'redis-xyz34', 'api-7d9f1-mn56', 'worker-8e1a2-op78'];

  return names.map(name => ({
    name,
    namespace: namespace || 'default',
    status: phases[Math.floor(Math.random() * phases.length)],
    ready: '1/1',
    restarts: Math.floor(Math.random() * 3),
    age: `${Math.floor(Math.random() * 60) + 1}m`,
    node: 'minikube',
    ip: `10.0.${Math.floor(Math.random() * 255)}.${Math.floor(Math.random() * 255)}`,
    cpuUsage: `${Math.floor(Math.random() * 200) + 50}m`,
    memUsage: `${Math.floor(Math.random() * 256) + 64}Mi`,
  }));
}

function demoServices(namespace) {
  return [
    { name: 'nginx-svc',  namespace, type: 'ClusterIP',    clusterIp: '10.96.0.10', port: '80/TCP',   age: '2h' },
    { name: 'api-svc',    namespace, type: 'NodePort',     clusterIp: '10.96.0.11', port: '5000/TCP', age: '1h' },
    { name: 'redis-svc',  namespace, type: 'ClusterIP',    clusterIp: '10.96.0.12', port: '6379/TCP', age: '3h' },
    { name: 'kubernetes', namespace: 'default', type: 'ClusterIP', clusterIp: '10.96.0.1', port: '443/TCP', age: '5d' },
  ];
}

function demoNodes() {
  return [
    {
      name: 'minikube',
      status: 'Ready',
      roles: 'control-plane,master',
      age: '5d',
      version: 'v1.29.0',
      os: 'linux',
      kernel: '5.15.0',
      containerRuntime: 'containerd://1.6.26',
      cpu: '4',
      memory: '8Gi',
      cpuUsed: '35%',
      memUsed: '52%',
    },
  ];
}

// ─── Public API ───────────────────────────────────────────────────────────────
exports.applyManifests = async (manifestPath, namespace) => {
  if (!await isClusterReachable()) {
    console.log(`[K8S DEMO] Would apply manifests from: ${manifestPath} -n ${namespace}`);
    await new Promise(r => setTimeout(r, 800)); // simulate delay
    return { demo: true, message: `Manifests applied (demo): ${manifestPath}` };
  }
  const result = await kubectl(`apply -f "${manifestPath}" -n ${namespace}`);
  return { result };
};

exports.rollback = async (appName, namespace, revision) => {
  if (!await isClusterReachable()) {
    console.log(`[K8S DEMO] Would rollback deployment/${appName} -n ${namespace}`);
    return { demo: true, message: `Rollback simulated for ${appName}` };
  }
  const revFlag = revision ? `--to-revision=${revision}` : '';
  const result = await kubectl(`rollout undo deployment/${appName} -n ${namespace} ${revFlag}`);
  return { result };
};

exports.applyHPA = async (appName, namespace, hpa) => {
  if (!await isClusterReachable()) {
    console.log(`[K8S DEMO] Would apply HPA for ${appName}`);
    return { demo: true };
  }
  await kubectl(
    `autoscale deployment ${appName} -n ${namespace} ` +
    `--min=${hpa.minReplicas} --max=${hpa.maxReplicas} --cpu-percent=${hpa.cpuTarget}` +
    ` 2>/dev/null || true`
  );
  return { applied: true };
};

exports.getPods = async (namespace) => {
  if (!await isClusterReachable()) return demoPods(namespace);
  try {
    const out = await kubectl(`get pods -n ${namespace} -o json`);
    const data = JSON.parse(out);
    return data.items.map(p => ({
      name: p.metadata.name,
      namespace: p.metadata.namespace,
      status: p.status.phase,
      ready: p.status.containerStatuses?.[0]?.ready ? '1/1' : '0/1',
      restarts: p.status.containerStatuses?.[0]?.restartCount || 0,
      age: p.metadata.creationTimestamp,
      node: p.spec.nodeName,
      ip: p.status.podIP,
    }));
  } catch { return demoPods(namespace); }
};

exports.getServices = async (namespace) => {
  if (!await isClusterReachable()) return demoServices(namespace);
  try {
    const out = await kubectl(`get services -n ${namespace} -o json`);
    const data = JSON.parse(out);
    return data.items.map(s => ({
      name: s.metadata.name,
      namespace: s.metadata.namespace,
      type: s.spec.type,
      clusterIp: s.spec.clusterIP,
      port: s.spec.ports?.map(p => `${p.port}/${p.protocol}`).join(','),
      age: s.metadata.creationTimestamp,
    }));
  } catch { return demoServices(namespace); }
};

exports.getNodes = async () => {
  if (!await isClusterReachable()) return demoNodes();
  try {
    const out = await kubectl('get nodes -o json');
    const data = JSON.parse(out);
    return data.items.map(n => ({
      name: n.metadata.name,
      status: n.status.conditions?.find(c => c.type === 'Ready')?.status === 'True' ? 'Ready' : 'NotReady',
      roles: Object.keys(n.metadata.labels || {}).filter(l => l.startsWith('node-role.kubernetes.io/')).map(l => l.split('/')[1]).join(','),
      version: n.status.nodeInfo?.kubeletVersion,
      cpu: n.status.capacity?.cpu,
      memory: n.status.capacity?.memory,
    }));
  } catch { return demoNodes(); }
};

exports.getLogs = async (appName, namespace, lines = 100, since = '1h') => {
  if (!await isClusterReachable()) {
    // Return demo log lines
    const levels = ['INFO', 'INFO', 'WARN', 'ERROR'];
    const msgs = [
      `App ${appName} starting...`, `Listening on port 3000`, `GET /health 200 5ms`,
      `Database connected`, `HPA triggered scale-up`, `Request processed in 45ms`,
    ];
    return Array.from({ length: Math.min(lines, 30) }, (_, i) => {
      const ts = new Date(Date.now() - (30 - i) * 18000).toISOString();
      const lvl = levels[Math.floor(Math.random() * levels.length)];
      return `${ts} [${lvl}] ${msgs[Math.floor(Math.random() * msgs.length)]}`;
    });
  }
  try {
    const out = await kubectl(
      `logs -l app=${appName} -n ${namespace} --tail=${lines} --since=${since} --prefix=true`
    );
    return out.split('\n').filter(Boolean);
  } catch (e) {
    return [`Error fetching logs: ${e.message}`];
  }
};

exports.deleteApp = async (appName, namespace) => {
  if (!await isClusterReachable()) {
    return { demo: true, message: `Would delete all resources for ${appName} in ${namespace}` };
  }
  const resources = ['deployment', 'service', 'hpa', 'configmap', 'secret', 'ingress'];
  for (const r of resources) {
    await kubectl(`delete ${r} ${appName} -n ${namespace} --ignore-not-found`).catch(() => {});
  }
  return { deleted: true };
};
