#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Kubernetes YAML Manifest Generator
# Generates: deployment.yaml, service.yaml, hpa.yaml, configmap.yaml,
#            secret.yaml, ingress.yaml
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

# Defaults
APP_NAME="myapp"
DOCKER_IMAGE="nginx:latest"
NAMESPACE="default"
REPLICAS=2
CONTAINER_PORT=80
CPU_LIMIT="500m"
MEM_LIMIT="512Mi"
CPU_REQUEST="250m"
MEM_REQUEST="256Mi"
MIN_REPLICAS=1
MAX_REPLICAS=10
HPA_CPU_TARGET=70
SERVICE_TYPE="ClusterIP"
INGRESS_HOST="myapp.kubelaunch.local"
OUTPUT_DIR="./output"
ENV_VARS=""

log()  { echo -e "${GREEN}[MANIFEST] ✔  $*${RESET}"; }
info() { echo -e "${BLUE}[MANIFEST] ℹ  $*${RESET}"; }
step() { echo -e "\n${CYAN}${BOLD}→ $*${RESET}"; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --app)         APP_NAME="$2";       shift 2 ;;
      --image)       DOCKER_IMAGE="$2";   shift 2 ;;
      --ns)          NAMESPACE="$2";      shift 2 ;;
      --replicas)    REPLICAS="$2";       shift 2 ;;
      --port)        CONTAINER_PORT="$2"; shift 2 ;;
      --cpu-limit)   CPU_LIMIT="$2";      shift 2 ;;
      --mem-limit)   MEM_LIMIT="$2";      shift 2 ;;
      --cpu-req)     CPU_REQUEST="$2";    shift 2 ;;
      --mem-req)     MEM_REQUEST="$2";    shift 2 ;;
      --min-rep)     MIN_REPLICAS="$2";   shift 2 ;;
      --max-rep)     MAX_REPLICAS="$2";   shift 2 ;;
      --hpa-cpu)     HPA_CPU_TARGET="$2"; shift 2 ;;
      --svc-type)    SERVICE_TYPE="$2";   shift 2 ;;
      --host)        INGRESS_HOST="$2";   shift 2 ;;
      --env)         ENV_VARS="$2";       shift 2 ;;
      --output)      OUTPUT_DIR="$2";     shift 2 ;;
      *) echo "Unknown: $1"; exit 1 ;;
    esac
  done
}

# ─── Deployment YAML ──────────────────────────────────────────────────────────
generate_deployment() {
  step "Generating deployment.yaml"
  cat > "${OUTPUT_DIR}/deployment.yaml" << YAML
# ============================================================
# KubeLaunch Auto-Generated Deployment Manifest
# App: ${APP_NAME} | Generated: $(date -u +%Y-%m-%dT%H:%M:%SZ)
# ============================================================
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ${APP_NAME}
  namespace: ${NAMESPACE}
  labels:
    app: ${APP_NAME}
    managed-by: kubelaunch
    version: "$(date +%Y%m%d%H%M%S)"
  annotations:
    kubelaunch.io/deployed-at: "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    kubelaunch.io/image: "${DOCKER_IMAGE}"
spec:
  replicas: ${REPLICAS}
  selector:
    matchLabels:
      app: ${APP_NAME}
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  template:
    metadata:
      labels:
        app: ${APP_NAME}
        managed-by: kubelaunch
    spec:
      terminationGracePeriodSeconds: 30
      containers:
        - name: ${APP_NAME}
          image: ${DOCKER_IMAGE}
          imagePullPolicy: Always
          ports:
            - name: http
              containerPort: ${CONTAINER_PORT}
              protocol: TCP
          resources:
            requests:
              cpu: "${CPU_REQUEST}"
              memory: "${MEM_REQUEST}"
            limits:
              cpu: "${CPU_LIMIT}"
              memory: "${MEM_LIMIT}"
          readinessProbe:
            httpGet:
              path: /health
              port: ${CONTAINER_PORT}
            initialDelaySeconds: 10
            periodSeconds: 5
            failureThreshold: 3
            successThreshold: 1
          livenessProbe:
            httpGet:
              path: /health
              port: ${CONTAINER_PORT}
            initialDelaySeconds: 30
            periodSeconds: 10
            failureThreshold: 3
          envFrom:
            - configMapRef:
                name: ${APP_NAME}-config
            - secretRef:
                name: ${APP_NAME}-secret
                optional: true
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: false
            runAsNonRoot: true
            runAsUser: 1000
      affinity:
        podAntiAffinity:
          preferredDuringSchedulingIgnoredDuringExecution:
            - weight: 100
              podAffinityTerm:
                labelSelector:
                  matchExpressions:
                    - key: app
                      operator: In
                      values:
                        - ${APP_NAME}
                topologyKey: "kubernetes.io/hostname"
YAML
  log "deployment.yaml created"
}

# ─── Service YAML ─────────────────────────────────────────────────────────────
generate_service() {
  step "Generating service.yaml"
  local node_port_section=""
  if [[ "$SERVICE_TYPE" == "NodePort" ]]; then
    node_port_section="    nodePort: 30080"
  fi

  cat > "${OUTPUT_DIR}/service.yaml" << YAML
# ============================================================
# KubeLaunch Auto-Generated Service Manifest
# App: ${APP_NAME} | Type: ${SERVICE_TYPE}
# ============================================================
apiVersion: v1
kind: Service
metadata:
  name: ${APP_NAME}-svc
  namespace: ${NAMESPACE}
  labels:
    app: ${APP_NAME}
    managed-by: kubelaunch
  annotations:
    kubelaunch.io/service-type: "${SERVICE_TYPE}"
spec:
  type: ${SERVICE_TYPE}
  selector:
    app: ${APP_NAME}
  ports:
    - name: http
      protocol: TCP
      port: 80
      targetPort: ${CONTAINER_PORT}
$([ "${SERVICE_TYPE}" = "NodePort" ] && echo "      nodePort: 30080" || echo "")
---
# Headless service for direct pod access
apiVersion: v1
kind: Service
metadata:
  name: ${APP_NAME}-headless
  namespace: ${NAMESPACE}
  labels:
    app: ${APP_NAME}
    managed-by: kubelaunch
spec:
  clusterIP: None
  selector:
    app: ${APP_NAME}
  ports:
    - port: ${CONTAINER_PORT}
      targetPort: ${CONTAINER_PORT}
YAML
  log "service.yaml created"
}

# ─── HPA YAML ─────────────────────────────────────────────────────────────────
generate_hpa() {
  step "Generating hpa.yaml"
  cat > "${OUTPUT_DIR}/hpa.yaml" << YAML
# ============================================================
# KubeLaunch Auto-Generated HPA Manifest
# App: ${APP_NAME} | CPU Target: ${HPA_CPU_TARGET}%
# ============================================================
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: ${APP_NAME}-hpa
  namespace: ${NAMESPACE}
  labels:
    app: ${APP_NAME}
    managed-by: kubelaunch
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: ${APP_NAME}
  minReplicas: ${MIN_REPLICAS}
  maxReplicas: ${MAX_REPLICAS}
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: ${HPA_CPU_TARGET}
    - type: Resource
      resource:
        name: memory
        target:
          type: Utilization
          averageUtilization: 80
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 60
      policies:
        - type: Pods
          value: 2
          periodSeconds: 60
    scaleDown:
      stabilizationWindowSeconds: 300
      policies:
        - type: Pods
          value: 1
          periodSeconds: 120
YAML
  log "hpa.yaml created"
}

# ─── ConfigMap YAML ───────────────────────────────────────────────────────────
generate_configmap() {
  step "Generating configmap.yaml"
  cat > "${OUTPUT_DIR}/configmap.yaml" << YAML
# ============================================================
# KubeLaunch Auto-Generated ConfigMap
# App: ${APP_NAME}
# ============================================================
apiVersion: v1
kind: ConfigMap
metadata:
  name: ${APP_NAME}-config
  namespace: ${NAMESPACE}
  labels:
    app: ${APP_NAME}
    managed-by: kubelaunch
data:
  APP_NAME: "${APP_NAME}"
  APP_PORT: "${CONTAINER_PORT}"
  APP_ENV: "production"
  LOG_LEVEL: "info"
  NAMESPACE: "${NAMESPACE}"
  KUBELAUNCH_MANAGED: "true"
YAML
  log "configmap.yaml created"
}

# ─── Secret YAML ──────────────────────────────────────────────────────────────
generate_secret() {
  step "Generating secret.yaml"
  cat > "${OUTPUT_DIR}/secret.yaml" << YAML
# ============================================================
# KubeLaunch Auto-Generated Secret Template
# App: ${APP_NAME}
# !! IMPORTANT: Replace base64 values with real secrets !!
# !! Use: echo -n 'value' | base64                      !!
# ============================================================
apiVersion: v1
kind: Secret
metadata:
  name: ${APP_NAME}-secret
  namespace: ${NAMESPACE}
  labels:
    app: ${APP_NAME}
    managed-by: kubelaunch
type: Opaque
data:
  # Replace with: echo -n 'your-db-password' | base64
  DB_PASSWORD: cGFzc3dvcmQ=
  # Replace with: echo -n 'your-api-key' | base64
  API_KEY: Y2hhbmdlbWU=
  # Replace with: echo -n 'your-jwt-secret' | base64
  JWT_SECRET: andiZWxhdW5jaC1zZWNyZXQ=
YAML
  log "secret.yaml created"
}

# ─── Ingress YAML ─────────────────────────────────────────────────────────────
generate_ingress() {
  step "Generating ingress.yaml"
  cat > "${OUTPUT_DIR}/ingress.yaml" << YAML
# ============================================================
# KubeLaunch Auto-Generated Ingress Manifest
# App: ${APP_NAME} | Host: ${INGRESS_HOST}
# ============================================================
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: ${APP_NAME}-ingress
  namespace: ${NAMESPACE}
  labels:
    app: ${APP_NAME}
    managed-by: kubelaunch
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /
    nginx.ingress.kubernetes.io/ssl-redirect: "true"
    nginx.ingress.kubernetes.io/force-ssl-redirect: "true"
    nginx.ingress.kubernetes.io/proxy-body-size: "50m"
    nginx.ingress.kubernetes.io/proxy-read-timeout: "120"
    nginx.ingress.kubernetes.io/rate-limit: "100"
    cert-manager.io/cluster-issuer: "letsencrypt-prod"
spec:
  ingressClassName: nginx
  tls:
    - hosts:
        - ${INGRESS_HOST}
      secretName: ${APP_NAME}-tls
  rules:
    - host: ${INGRESS_HOST}
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: ${APP_NAME}-svc
                port:
                  number: 80
          - path: /api
            pathType: Prefix
            backend:
              service:
                name: ${APP_NAME}-svc
                port:
                  number: 80
YAML
  log "ingress.yaml created"
}

# ─── PodDisruptionBudget ──────────────────────────────────────────────────────
generate_pdb() {
  step "Generating pod-disruption-budget.yaml"
  cat > "${OUTPUT_DIR}/pod-disruption-budget.yaml" << YAML
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: ${APP_NAME}-pdb
  namespace: ${NAMESPACE}
  labels:
    app: ${APP_NAME}
    managed-by: kubelaunch
spec:
  minAvailable: 1
  selector:
    matchLabels:
      app: ${APP_NAME}
YAML
  log "pod-disruption-budget.yaml created"
}

# ─── Summary ──────────────────────────────────────────────────────────────────
print_summary() {
  echo ""
  echo -e "${GREEN}${BOLD}╔══════════════════════════════════════════╗${RESET}"
  echo -e "${GREEN}${BOLD}║    Manifests Generated Successfully! ✅   ║${RESET}"
  echo -e "${GREEN}${BOLD}╚══════════════════════════════════════════╝${RESET}"
  echo ""
  echo -e "  ${BOLD}Output Directory:${RESET} ${OUTPUT_DIR}"
  echo ""
  ls -1 "${OUTPUT_DIR}"/*.yaml | while read -r f; do
    echo -e "  📄 $(basename "$f")"
  done
  echo ""
  echo -e "  ${BOLD}Apply with:${RESET}"
  echo -e "  ${CYAN}kubectl apply -f ${OUTPUT_DIR}/ -n ${NAMESPACE}${RESET}"
  echo ""
}

main() {
  parse_args "$@"
  mkdir -p "$OUTPUT_DIR"
  info "Generating manifests for '${APP_NAME}' → ${OUTPUT_DIR}"
  generate_deployment
  generate_service
  generate_hpa
  generate_configmap
  generate_secret
  generate_ingress
  generate_pdb
  print_summary
}

main "$@"
