// =============================================================================
// KubeLaunch – Kubernetes Manifest Generator Service
// Generates YAML files by calling the bash script via child_process
// =============================================================================
const { exec }    = require('child_process');
const { promisify } = require('util');
const path = require('path');
const fs   = require('fs');
const yaml = require('js-yaml');

const execAsync = promisify(exec);
const PLATFORM_DIR = path.join(__dirname, '../../');
const SCRIPT_PATH  = path.join(PLATFORM_DIR, 'scripts/generate-manifests.sh');
const MANIFEST_DIR = path.join(PLATFORM_DIR, 'data/manifests');

// ─── Generate Manifests ───────────────────────────────────────────────────────
exports.generate = async (app, imageTag, deploymentId) => {
  const outputDir = path.join(MANIFEST_DIR, app.appName, deploymentId.toString());
  fs.mkdirSync(outputDir, { recursive: true });

  // Try bash script first, fallback to JS generator
  const scriptExists = fs.existsSync(SCRIPT_PATH);
  const isUnixLike   = process.platform !== 'win32';

  if (scriptExists && isUnixLike) {
    await runBashGenerator(app, imageTag, outputDir);
  } else {
    // JS-based generator (cross-platform fallback)
    await generateWithJS(app, imageTag, outputDir);
  }

  return outputDir;
};

async function runBashGenerator(app, imageTag, outputDir) {
  const args = [
    `--app "${app.appName}"`,
    `--image "${imageTag}"`,
    `--ns "${app.namespace}"`,
    `--replicas ${app.replicas}`,
    `--port ${app.containerPort}`,
    `--cpu-limit "${app.cpuLimit}"`,
    `--mem-limit "${app.memoryLimit}"`,
    `--min-rep ${app.hpa?.minReplicas || 1}`,
    `--max-rep ${app.hpa?.maxReplicas || 10}`,
    `--hpa-cpu ${app.hpa?.cpuTarget || 70}`,
    `--svc-type "${app.serviceType || 'ClusterIP'}"`,
    `--output "${outputDir}"`,
  ].join(' ');

  await execAsync(`bash "${SCRIPT_PATH}" ${args}`, { timeout: 30000 });
}

async function generateWithJS(app, imageTag, outputDir) {
  const ts = new Date().toISOString();

  // ── deployment.yaml ────────────────────────────────────────────────────────
  const envVars = (app.envVariables || []).map(e => ({ name: e.key, value: e.value }));

  const deployment = {
    apiVersion: 'apps/v1',
    kind: 'Deployment',
    metadata: {
      name: app.appName,
      namespace: app.namespace,
      labels: { app: app.appName, 'managed-by': 'kubelaunch' },
      annotations: { 'kubelaunch.io/deployed-at': ts, 'kubelaunch.io/image': imageTag },
    },
    spec: {
      replicas: app.replicas,
      selector: { matchLabels: { app: app.appName } },
      strategy: { type: 'RollingUpdate', rollingUpdate: { maxSurge: 1, maxUnavailable: 0 } },
      template: {
        metadata: { labels: { app: app.appName, 'managed-by': 'kubelaunch' } },
        spec: {
          terminationGracePeriodSeconds: 30,
          containers: [{
            name: app.appName,
            image: imageTag,
            imagePullPolicy: 'Always',
            ports: [{ containerPort: app.containerPort }],
            resources: {
              requests: { cpu: app.cpuRequest || '250m', memory: app.memoryRequest || '256Mi' },
              limits:   { cpu: app.cpuLimit || '500m',   memory: app.memoryLimit || '512Mi' },
            },
            readinessProbe: { httpGet: { path: '/health', port: app.containerPort }, initialDelaySeconds: 10, periodSeconds: 5 },
            livenessProbe:  { httpGet: { path: '/health', port: app.containerPort }, initialDelaySeconds: 30, periodSeconds: 10 },
            env: envVars.length > 0 ? envVars : undefined,
            envFrom: [{ configMapRef: { name: `${app.appName}-config` } }],
          }],
        },
      },
    },
  };

  // ── service.yaml ──────────────────────────────────────────────────────────
  const service = {
    apiVersion: 'v1',
    kind: 'Service',
    metadata: { name: `${app.appName}-svc`, namespace: app.namespace, labels: { app: app.appName } },
    spec: {
      type: app.serviceType || 'ClusterIP',
      selector: { app: app.appName },
      ports: [{ protocol: 'TCP', port: 80, targetPort: app.containerPort }],
    },
  };

  // ── hpa.yaml ──────────────────────────────────────────────────────────────
  const hpa = {
    apiVersion: 'autoscaling/v2',
    kind: 'HorizontalPodAutoscaler',
    metadata: { name: `${app.appName}-hpa`, namespace: app.namespace },
    spec: {
      scaleTargetRef: { apiVersion: 'apps/v1', kind: 'Deployment', name: app.appName },
      minReplicas: app.hpa?.minReplicas || 1,
      maxReplicas: app.hpa?.maxReplicas || 10,
      metrics: [{ type: 'Resource', resource: { name: 'cpu', target: { type: 'Utilization', averageUtilization: app.hpa?.cpuTarget || 70 } } }],
    },
  };

  // ── configmap.yaml ────────────────────────────────────────────────────────
  const configData = { APP_NAME: app.appName, APP_PORT: String(app.containerPort), NAMESPACE: app.namespace };
  const configmap = {
    apiVersion: 'v1',
    kind: 'ConfigMap',
    metadata: { name: `${app.appName}-config`, namespace: app.namespace },
    data: configData,
  };

  // ── ingress.yaml ──────────────────────────────────────────────────────────
  const ingress = {
    apiVersion: 'networking.k8s.io/v1',
    kind: 'Ingress',
    metadata: { name: `${app.appName}-ingress`, namespace: app.namespace, annotations: { 'nginx.ingress.kubernetes.io/rewrite-target': '/' } },
    spec: {
      rules: [{
        host: app.ingressHost || `${app.appName}.kubelaunch.local`,
        http: { paths: [{ path: '/', pathType: 'Prefix', backend: { service: { name: `${app.appName}-svc`, port: { number: 80 } } } }] },
      }],
    },
  };

  // Write all files
  const files = { 'deployment.yaml': deployment, 'service.yaml': service, 'hpa.yaml': hpa, 'configmap.yaml': configmap, 'ingress.yaml': ingress };
  for (const [filename, content] of Object.entries(files)) {
    fs.writeFileSync(path.join(outputDir, filename), yaml.dump(content), 'utf8');
  }
}

// ─── Preview YAML ─────────────────────────────────────────────────────────────
exports.preview = async (app, imageTag) => {
  const tmpDir = path.join(PLATFORM_DIR, 'tmp', `preview-${app.appName}`);
  fs.mkdirSync(tmpDir, { recursive: true });
  await generateWithJS(app, imageTag || `${app.dockerImage}:${app.dockerTag || 'latest'}`, tmpDir);
  const files = {};
  fs.readdirSync(tmpDir).forEach(f => {
    files[f] = fs.readFileSync(path.join(tmpDir, f), 'utf8');
  });
  return files;
};
