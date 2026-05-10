// =============================================================================
// KubeLaunch – Metrics Service
// Fetches real Prometheus metrics or falls back to demo simulations
// =============================================================================
const axios = require('axios');

const PROMETHEUS_URL = process.env.PROMETHEUS_URL || 'http://localhost:9090';

// Check if Prometheus is reachable
async function isPrometheusReachable() {
  try {
    await axios.get(`${PROMETHEUS_URL}/api/v1/status/buildinfo`, { timeout: 2000 });
    return true;
  } catch { return false; }
}

exports.getClusterMetrics = async () => {
  if (!await isPrometheusReachable()) {
    // Generate realistic demo metrics for local dev
    return {
      demo: true,
      cpuUsage: Math.floor(Math.random() * 40) + 20, // 20-60%
      memUsage: Math.floor(Math.random() * 30) + 40, // 40-70%
      activePods: Math.floor(Math.random() * 50) + 15,
      nodesReady: 1,
      totalNodes: 1,
      uptime: '5d 14h',
    };
  }

  try {
    // Basic CPU utilization query across cluster
    const cpuRes = await axios.get(`${PROMETHEUS_URL}/api/v1/query?query=sum(rate(node_cpu_seconds_total{mode!="idle"}[5m])) * 100 / sum(machine_cpu_cores)`);
    const memRes = await axios.get(`${PROMETHEUS_URL}/api/v1/query?query=(sum(node_memory_MemTotal_bytes) - sum(node_memory_MemAvailable_bytes)) / sum(node_memory_MemTotal_bytes) * 100`);
    const podsRes = await axios.get(`${PROMETHEUS_URL}/api/v1/query?query=sum(kube_pod_status_phase{phase="Running"})`);

    return {
      cpuUsage: cpuRes.data?.data?.result[0]?.value[1] ? parseFloat(cpuRes.data.data.result[0].value[1]).toFixed(1) : 0,
      memUsage: memRes.data?.data?.result[0]?.value[1] ? parseFloat(memRes.data.data.result[0].value[1]).toFixed(1) : 0,
      activePods: podsRes.data?.data?.result[0]?.value[1] ? parseInt(podsRes.data.data.result[0].value[1]) : 0,
      nodesReady: 1,
      totalNodes: 1,
    };
  } catch (err) {
    console.error('[METRICS ERROR]', err.message);
    return { error: 'Failed to fetch metrics from Prometheus' };
  }
};

exports.getAppMetrics = async (appName, namespace) => {
  if (!await isPrometheusReachable()) {
    // Generate demo historical data (e.g. for a line chart)
    const history = [];
    const now = Date.now();
    for (let i = 0; i < 24; i++) {
      history.push({
        time: new Date(now - (23 - i) * 3600000).toISOString(),
        cpu: Math.floor(Math.random() * 200) + 50, // 50-250m
        memory: Math.floor(Math.random() * 150) + 100, // 100-250Mi
      });
    }

    return {
      demo: true,
      current: { cpu: `${history[23].cpu}m`, memory: `${history[23].memory}Mi`, replicas: 2 },
      history,
    };
  }

  // Example real implementation queries (stubbed for structure)
  return {
    current: { cpu: '100m', memory: '128Mi', replicas: 2 },
    history: [],
  };
};
