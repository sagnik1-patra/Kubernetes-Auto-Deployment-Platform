#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Monitoring Stack Setup (Prometheus + Grafana)
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="${PLATFORM_DIR}/logs/monitor-setup.log"

log()   { echo -e "${GREEN}[MONITOR] ✔  $*${RESET}" | tee -a "$LOG_FILE"; }
info()  { echo -e "${BLUE}[MONITOR] ℹ  $*${RESET}" | tee -a "$LOG_FILE"; }
warn()  { echo -e "${YELLOW}[MONITOR] ⚠  $*${RESET}" | tee -a "$LOG_FILE"; }
step()  { echo -e "\n${CYAN}${BOLD}━━━ $* ━━━${RESET}\n" | tee -a "$LOG_FILE"; }

install_metrics_server() {
  step "Installing Kubernetes Metrics Server"
  if ! command -v kubectl &>/dev/null || ! kubectl cluster-info &>/dev/null 2>&1; then
    warn "kubectl not available – skipping metrics server install"
    return 0
  fi

  if kubectl get deployment metrics-server -n kube-system &>/dev/null 2>&1; then
    log "Metrics server already installed"
    return 0
  fi

  info "Applying metrics-server manifest..."
  kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml \
    2>>"$LOG_FILE" && log "Metrics server installed"
}

install_prometheus_helm() {
  step "Installing Prometheus via Helm"
  if ! command -v helm &>/dev/null; then
    warn "Helm not found – using Docker Compose for Prometheus"
    start_prometheus_docker
    return 0
  fi
  if ! command -v kubectl &>/dev/null || ! kubectl cluster-info &>/dev/null 2>&1; then
    warn "No cluster – using Docker Compose"
    start_prometheus_docker
    return 0
  fi

  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>>"$LOG_FILE"
  helm repo update 2>>"$LOG_FILE"

  kubectl get namespace kubelaunch-monitoring &>/dev/null 2>&1 \
    || kubectl create namespace kubelaunch-monitoring

  helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
    -n kubelaunch-monitoring \
    --set grafana.adminPassword=kubelaunch \
    --set grafana.service.type=NodePort \
    --set prometheus.service.type=NodePort \
    --wait 2>>"$LOG_FILE" \
    && log "Prometheus stack installed via Helm" \
    || warn "Helm install failed – falling back to Docker"
}

start_prometheus_docker() {
  info "Starting Prometheus + Grafana via Docker Compose..."
  if ! command -v docker &>/dev/null; then
    warn "Docker not available – skipping monitoring stack"
    return 0
  fi

  cd "${PLATFORM_DIR}"
  docker-compose -f docker/docker-compose.yml up -d prometheus grafana 2>>"$LOG_FILE" \
    && log "Prometheus + Grafana started via Docker" \
    || warn "Docker Compose failed – check logs"
  cd "$PLATFORM_DIR"
}

configure_grafana_datasource() {
  step "Configuring Grafana Datasource"
  local grafana_url="${GRAFANA_URL:-http://localhost:3001}"
  local prom_url="${PROMETHEUS_URL:-http://prometheus:9090}"
  local max_attempts=30; local attempt=0

  info "Waiting for Grafana to be ready..."
  while [[ $attempt -lt $max_attempts ]]; do
    if curl -sf "${grafana_url}/api/health" &>/dev/null; then
      log "Grafana is ready"
      break
    fi
    attempt=$((attempt + 1))
    sleep 3
  done

  if [[ $attempt -eq $max_attempts ]]; then
    warn "Grafana not reachable – manual datasource config required"
    return 0
  fi

  local payload
  payload=$(cat << JSON
{
  "name": "Prometheus",
  "type": "prometheus",
  "url": "${prom_url}",
  "access": "proxy",
  "isDefault": true
}
JSON
)
  curl -sf -X POST \
    -H "Content-Type: application/json" \
    -u "admin:kubelaunch" \
    -d "$payload" \
    "${grafana_url}/api/datasources" 2>>"$LOG_FILE" \
    && log "Grafana Prometheus datasource configured" \
    || warn "Datasource may already exist or Grafana is not ready"
}

import_grafana_dashboard() {
  step "Importing Grafana Dashboard"
  local grafana_url="${GRAFANA_URL:-http://localhost:3001}"
  local dashboard_file="${PLATFORM_DIR}/monitoring/grafana/dashboard.json"

  if [[ ! -f "$dashboard_file" ]]; then
    warn "Dashboard file not found: $dashboard_file"
    return 0
  fi

  local payload
  payload=$(cat << JSON
{"dashboard": $(cat "$dashboard_file"), "overwrite": true, "folderId": 0}
JSON
)
  curl -sf -X POST \
    -H "Content-Type: application/json" \
    -u "admin:kubelaunch" \
    -d "$payload" \
    "${grafana_url}/api/dashboards/import" 2>>"$LOG_FILE" \
    && log "Dashboard imported successfully" \
    || warn "Dashboard import failed – import manually from ${dashboard_file}"
}

print_monitor_summary() {
  echo ""
  echo -e "${GREEN}${BOLD}╔══════════════════════════════════════════╗${RESET}"
  echo -e "${GREEN}${BOLD}║   Monitoring Stack Ready! 📊              ║${RESET}"
  echo -e "${GREEN}${BOLD}╚══════════════════════════════════════════╝${RESET}"
  echo ""
  echo -e "  ${BOLD}Access:${RESET}"
  echo -e "  Prometheus: ${CYAN}http://localhost:9090${RESET}"
  echo -e "  Grafana:    ${CYAN}http://localhost:3001${RESET}"
  echo -e "  Credentials: ${YELLOW}admin / kubelaunch${RESET}"
  echo ""
  echo -e "  ${BOLD}Key Metrics:${RESET}"
  echo -e "  • CPU:    container_cpu_usage_seconds_total"
  echo -e "  • Memory: container_memory_usage_bytes"
  echo -e "  • Pods:   kube_pod_status_phase"
  echo -e "  • HPA:    kube_horizontalpodautoscaler_status_current_replicas"
  echo ""
}

main() {
  mkdir -p "${PLATFORM_DIR}/logs"
  echo "[$(date)] Monitor setup started" >> "$LOG_FILE"

  # Load env
  [[ -f "${PLATFORM_DIR}/.env" ]] && source "${PLATFORM_DIR}/.env" 2>/dev/null || true

  install_metrics_server
  install_prometheus_helm
  configure_grafana_datasource
  import_grafana_dashboard
  print_monitor_summary
}

main "$@"
