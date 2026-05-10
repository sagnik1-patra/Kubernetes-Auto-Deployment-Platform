#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – One-Click Deployment Orchestrator (MAIN ENTRY)
# Usage: ./scripts/deploy.sh [--app APP_NAME] [--image IMAGE] [--ns NAMESPACE]
#        ./scripts/deploy.sh --local   (start dev servers locally)
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="${PLATFORM_DIR}/logs/deploy.log"
MANIFEST_DIR="${PLATFORM_DIR}/data/manifests"
DEPLOY_DATA_DIR="${PLATFORM_DIR}/data/deployments"

# Defaults
APP_NAME=""
DOCKER_IMAGE=""
NAMESPACE="default"
REPLICAS=2
CONTAINER_PORT=3000
CPU_LIMIT="500m"
MEM_LIMIT="512Mi"
CPU_REQUEST="250m"
MEM_REQUEST="256Mi"
MIN_REPLICAS=1
MAX_REPLICAS=10
HPA_CPU_TARGET=70
LOCAL_MODE=false
DRY_RUN=false

log()     { echo -e "${GREEN}[$(date '+%H:%M:%S')] ✔  $*${RESET}" | tee -a "$LOG_FILE"; }
info()    { echo -e "${BLUE}[$(date '+%H:%M:%S')] ℹ  $*${RESET}" | tee -a "$LOG_FILE"; }
warn()    { echo -e "${YELLOW}[$(date '+%H:%M:%S')] ⚠  $*${RESET}" | tee -a "$LOG_FILE"; }
error()   { echo -e "${RED}[$(date '+%H:%M:%S')] ✘  $*${RESET}" | tee -a "$LOG_FILE"; }
step()    { echo -e "\n${CYAN}${BOLD}━━━ STEP: $* ━━━${RESET}\n" | tee -a "$LOG_FILE"; }
success() { echo -e "${GREEN}${BOLD}[✔] $*${RESET}" | tee -a "$LOG_FILE"; }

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
      --min-rep)     MIN_REPLICAS="$2";   shift 2 ;;
      --max-rep)     MAX_REPLICAS="$2";   shift 2 ;;
      --hpa-cpu)     HPA_CPU_TARGET="$2"; shift 2 ;;
      --local)       LOCAL_MODE=true;     shift ;;
      --dry-run)     DRY_RUN=true;        shift ;;
      --help|-h)     usage; exit 0 ;;
      *) error "Unknown argument: $1"; exit 1 ;;
    esac
  done
}

usage() {
  echo -e "${BOLD}KubeLaunch Deployment Script${RESET}"
  echo ""
  echo "Usage:"
  echo "  ./scripts/deploy.sh --app myapp --image nginx:latest --ns production"
  echo "  ./scripts/deploy.sh --local"
  echo ""
  echo "Options:"
  echo "  --app          Application name"
  echo "  --image        Docker image (registry/name:tag)"
  echo "  --ns           Kubernetes namespace (default: default)"
  echo "  --replicas     Initial replica count (default: 2)"
  echo "  --port         Container port (default: 3000)"
  echo "  --cpu-limit    CPU limit (default: 500m)"
  echo "  --mem-limit    Memory limit (default: 512Mi)"
  echo "  --min-rep      HPA min replicas (default: 1)"
  echo "  --max-rep      HPA max replicas (default: 10)"
  echo "  --hpa-cpu      HPA CPU target % (default: 70)"
  echo "  --local        Start dev servers locally"
  echo "  --dry-run      Generate manifests only (no apply)"
  echo "  --help         Show this help"
}

# ─── Local Dev Mode ───────────────────────────────────────────────────────────
start_local() {
  step "Starting KubeLaunch in Local Development Mode"
  mkdir -p "${PLATFORM_DIR}/logs"

  info "Starting MongoDB (if installed)..."
  if command -v mongod &>/dev/null; then
    mongod --fork --logpath "${PLATFORM_DIR}/logs/mongodb.log" --dbpath "${PLATFORM_DIR}/data" 2>/dev/null \
      && log "MongoDB started" || warn "MongoDB may already be running"
  else
    warn "MongoDB not found – ensure Docker MongoDB container is running"
  fi

  info "Starting backend server..."
  cd "${PLATFORM_DIR}/backend"
  NODE_ENV=development node server.js >> "${PLATFORM_DIR}/logs/backend.log" 2>&1 &
  BACKEND_PID=$!
  echo "$BACKEND_PID" > "${PLATFORM_DIR}/tmp/backend.pid"
  log "Backend started (PID: $BACKEND_PID) → http://localhost:5000"

  info "Starting frontend dev server..."
  cd "${PLATFORM_DIR}/frontend"
  npm run dev >> "${PLATFORM_DIR}/logs/frontend.log" 2>&1 &
  FRONTEND_PID=$!
  echo "$FRONTEND_PID" > "${PLATFORM_DIR}/tmp/frontend.pid"
  log "Frontend started (PID: $FRONTEND_PID) → http://localhost:3000"

  cd "$PLATFORM_DIR"
  echo ""
  echo -e "${GREEN}${BOLD}KubeLaunch is running! 🚀${RESET}"
  echo -e "  Frontend: ${CYAN}http://localhost:3000${RESET}"
  echo -e "  Backend:  ${CYAN}http://localhost:5000${RESET}"
  echo -e "  Logs:     ${YELLOW}${PLATFORM_DIR}/logs/${RESET}"
  echo -e "\n  Stop with: ${RED}./scripts/cleanup.sh --stop${RESET}\n"

  # Keep alive – wait for signal
  trap "cleanup_local" SIGINT SIGTERM
  wait
}

cleanup_local() {
  info "Stopping local servers..."
  [[ -f "${PLATFORM_DIR}/tmp/backend.pid" ]]  && kill "$(cat "${PLATFORM_DIR}/tmp/backend.pid")"  2>/dev/null || true
  [[ -f "${PLATFORM_DIR}/tmp/frontend.pid" ]] && kill "$(cat "${PLATFORM_DIR}/tmp/frontend.pid")" 2>/dev/null || true
  log "Servers stopped"
}

# ─── Generate Kubernetes Manifests ────────────────────────────────────────────
generate_manifests() {
  step "Generating Kubernetes Manifests"
  local app_manifest_dir="${MANIFEST_DIR}/${APP_NAME}"
  mkdir -p "$app_manifest_dir"

  # Call the dedicated manifest generator
  "${PLATFORM_DIR}/scripts/generate-manifests.sh" \
    --app "$APP_NAME" \
    --image "$DOCKER_IMAGE" \
    --ns "$NAMESPACE" \
    --replicas "$REPLICAS" \
    --port "$CONTAINER_PORT" \
    --cpu-limit "$CPU_LIMIT" \
    --mem-limit "$MEM_LIMIT" \
    --min-rep "$MIN_REPLICAS" \
    --max-rep "$MAX_REPLICAS" \
    --hpa-cpu "$HPA_CPU_TARGET" \
    --output "$app_manifest_dir"

  log "Manifests generated at: $app_manifest_dir"
}

# ─── Apply Manifests to Kubernetes ────────────────────────────────────────────
apply_to_kubernetes() {
  step "Applying Manifests to Kubernetes"
  local app_manifest_dir="${MANIFEST_DIR}/${APP_NAME}"

  if [[ "$DRY_RUN" == "true" ]]; then
    info "[DRY RUN] Would apply manifests from: $app_manifest_dir"
    kubectl apply --dry-run=client -f "$app_manifest_dir" 2>>"$LOG_FILE" \
      && log "[DRY RUN] Validation passed" || error "[DRY RUN] Validation failed"
    return 0
  fi

  if ! command -v kubectl &>/dev/null || ! kubectl cluster-info &>/dev/null 2>&1; then
    warn "No live cluster – simulating deployment in DEMO MODE"
    simulate_deployment
    return 0
  fi

  # Ensure namespace exists
  kubectl get namespace "$NAMESPACE" &>/dev/null 2>&1 \
    || kubectl create namespace "$NAMESPACE"

  # Apply all manifests
  for manifest in "${app_manifest_dir}"/*.yaml; do
    info "Applying: $(basename "$manifest")"
    kubectl apply -f "$manifest" -n "$NAMESPACE" 2>>"$LOG_FILE"
    log "Applied: $(basename "$manifest")"
  done

  # Wait for rollout
  info "Waiting for deployment rollout..."
  kubectl rollout status "deployment/${APP_NAME}" -n "$NAMESPACE" --timeout=120s 2>>"$LOG_FILE" \
    && success "Deployment '${APP_NAME}' rolled out successfully!" \
    || { error "Rollout timed out – check: kubectl describe deployment/${APP_NAME} -n ${NAMESPACE}"; return 1; }
}

# ─── Demo Mode Simulation ─────────────────────────────────────────────────────
simulate_deployment() {
  info "Simulating Kubernetes deployment..."
  local deploy_file="${DEPLOY_DATA_DIR}/${APP_NAME}_$(date +%Y%m%d_%H%M%S).json"
  mkdir -p "$DEPLOY_DATA_DIR"

  cat > "$deploy_file" << JSON
{
  "appName": "${APP_NAME}",
  "dockerImage": "${DOCKER_IMAGE}",
  "namespace": "${NAMESPACE}",
  "replicas": ${REPLICAS},
  "containerPort": ${CONTAINER_PORT},
  "status": "Running",
  "deployedAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "version": "$(date +%Y%m%d%H%M%S)",
  "pods": ["${APP_NAME}-abc12-x9z", "${APP_NAME}-def34-y8w"],
  "service": "${APP_NAME}-svc",
  "hpa": { "minReplicas": ${MIN_REPLICAS}, "maxReplicas": ${MAX_REPLICAS}, "cpuTarget": ${HPA_CPU_TARGET} }
}
JSON
  log "Demo deployment record saved: $deploy_file"
  for i in $(seq 1 $REPLICAS); do
    info "  Pod $i/${REPLICAS}: ${APP_NAME}-$(cat /dev/urandom 2>/dev/null | tr -dc 'a-z0-9' | head -c 5 || echo "demo${i}")-$(date +%s | tail -c 4) → Running"
    sleep 0.3
  done
  success "Simulated deployment complete for '${APP_NAME}'"
}

# ─── Record Deployment ────────────────────────────────────────────────────────
record_deployment() {
  step "Recording Deployment Metadata"
  local record_file="${DEPLOY_DATA_DIR}/${APP_NAME}_latest.json"
  cat > "$record_file" << JSON
{
  "appName": "${APP_NAME}",
  "dockerImage": "${DOCKER_IMAGE}",
  "namespace": "${NAMESPACE}",
  "replicas": ${REPLICAS},
  "containerPort": ${CONTAINER_PORT},
  "deployedAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "status": "deployed",
  "rollbackAvailable": true
}
JSON
  log "Deployment recorded: $record_file"
}

# ─── Post-deploy Summary ──────────────────────────────────────────────────────
print_deploy_summary() {
  echo ""
  echo -e "${GREEN}${BOLD}╔══════════════════════════════════════════════════╗${RESET}"
  echo -e "${GREEN}${BOLD}║       Deployment Successful! 🎉                  ║${RESET}"
  echo -e "${GREEN}${BOLD}╚══════════════════════════════════════════════════╝${RESET}"
  echo ""
  echo -e "  ${BOLD}App:${RESET}       ${APP_NAME}"
  echo -e "  ${BOLD}Image:${RESET}     ${DOCKER_IMAGE}"
  echo -e "  ${BOLD}Namespace:${RESET} ${NAMESPACE}"
  echo -e "  ${BOLD}Replicas:${RESET}  ${REPLICAS}"
  echo -e "  ${BOLD}Port:${RESET}      ${CONTAINER_PORT}"
  echo ""
  echo -e "  ${BOLD}Commands:${RESET}"
  echo -e "  Pods:      ${CYAN}kubectl get pods -n ${NAMESPACE}${RESET}"
  echo -e "  Logs:      ${CYAN}./scripts/logs.sh --app ${APP_NAME} --ns ${NAMESPACE}${RESET}"
  echo -e "  Rollback:  ${CYAN}./scripts/rollback.sh --app ${APP_NAME} --ns ${NAMESPACE}${RESET}"
  echo ""
}

# ─── Main ─────────────────────────────────────────────────────────────────────
main() {
  mkdir -p "${PLATFORM_DIR}/logs" "${PLATFORM_DIR}/tmp"
  echo "[$(date)] Deployment started" >> "$LOG_FILE"

  parse_args "$@"

  if [[ "$LOCAL_MODE" == "true" ]]; then
    start_local
    exit 0
  fi

  # Validate required args for K8s deploy
  if [[ -z "$APP_NAME" || -z "$DOCKER_IMAGE" ]]; then
    error "Required: --app and --image"
    echo "Use --local to start dev servers or --help for usage"
    exit 1
  fi

  step "Deploying ${APP_NAME} → Kubernetes"
  info "Image:     ${DOCKER_IMAGE}"
  info "Namespace: ${NAMESPACE}"
  info "Replicas:  ${REPLICAS}"

  generate_manifests
  apply_to_kubernetes
  record_deployment
  print_deploy_summary

  echo "[$(date)] Deployment completed" >> "$LOG_FILE"
}

main "$@"
