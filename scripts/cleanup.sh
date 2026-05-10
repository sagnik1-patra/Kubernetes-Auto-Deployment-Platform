#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Cleanup & Stop Script
# Usage: ./scripts/cleanup.sh [--stop] [--app APP] [--all] [--purge]
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

STOP_SERVERS=false; APP_NAME=""; DELETE_ALL=false; PURGE=false

log()   { echo -e "${GREEN}[CLEANUP] ✔  $*${RESET}"; }
info()  { echo -e "${BLUE}[CLEANUP] ℹ  $*${RESET}"; }
warn()  { echo -e "${YELLOW}[CLEANUP] ⚠  $*${RESET}"; }
error() { echo -e "${RED}[CLEANUP] ✘  $*${RESET}"; }
step()  { echo -e "\n${CYAN}${BOLD}━━━ $* ━━━${RESET}\n"; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --stop)  STOP_SERVERS=true; shift ;;
      --app)   APP_NAME="$2";     shift 2 ;;
      --all)   DELETE_ALL=true;   shift ;;
      --purge) PURGE=true;        shift ;;
      *) error "Unknown: $1"; exit 1 ;;
    esac
  done
}

stop_local_servers() {
  step "Stopping Local Dev Servers"
  for pidfile in backend.pid frontend.pid; do
    local pf="${PLATFORM_DIR}/tmp/${pidfile}"
    if [[ -f "$pf" ]]; then
      local pid
      pid=$(cat "$pf")
      if kill "$pid" 2>/dev/null; then
        log "Stopped process: $pid ($pidfile)"
      else
        warn "Process $pid not running"
      fi
      rm -f "$pf"
    fi
  done
}

cleanup_app_k8s() {
  [[ -z "$APP_NAME" ]] && return 0
  step "Removing Kubernetes Resources for: ${APP_NAME}"
  if ! command -v kubectl &>/dev/null || ! kubectl cluster-info &>/dev/null 2>&1; then
    warn "kubectl not available – simulating cleanup"
    info "Would delete: deployment/${APP_NAME}, svc/${APP_NAME}-svc, hpa/${APP_NAME}-hpa"
    return 0
  fi

  local ns="${NAMESPACE:-default}"
  kubectl delete deployment "${APP_NAME}" -n "$ns" --ignore-not-found 2>/dev/null && log "Deleted deployment"
  kubectl delete service "${APP_NAME}-svc" -n "$ns" --ignore-not-found 2>/dev/null && log "Deleted service"
  kubectl delete hpa "${APP_NAME}-hpa" -n "$ns" --ignore-not-found 2>/dev/null && log "Deleted HPA"
  kubectl delete configmap "${APP_NAME}-config" -n "$ns" --ignore-not-found 2>/dev/null && log "Deleted ConfigMap"
  kubectl delete secret "${APP_NAME}-secret" -n "$ns" --ignore-not-found 2>/dev/null && log "Deleted Secret"
  kubectl delete ingress "${APP_NAME}-ingress" -n "$ns" --ignore-not-found 2>/dev/null && log "Deleted Ingress"
  kubectl delete pdb "${APP_NAME}-pdb" -n "$ns" --ignore-not-found 2>/dev/null && log "Deleted PDB"
}

cleanup_all_k8s() {
  step "Removing All KubeLaunch Kubernetes Resources"
  if ! command -v kubectl &>/dev/null || ! kubectl cluster-info &>/dev/null 2>&1; then
    warn "kubectl not available"; return 0
  fi
  for ns in kubelaunch kubelaunch-staging kubelaunch-production; do
    info "Cleaning namespace: $ns"
    kubectl delete all --all -n "$ns" --ignore-not-found 2>/dev/null || true
  done
  log "All K8s resources cleaned"
}

cleanup_docker() {
  step "Stopping Docker Containers"
  if command -v docker &>/dev/null; then
    cd "${PLATFORM_DIR}"
    docker-compose -f docker/docker-compose.yml down 2>/dev/null && log "Docker Compose stopped" || warn "No Docker Compose running"
    cd "$PLATFORM_DIR"
  else
    warn "Docker not available"
  fi
}

cleanup_data() {
  [[ "$PURGE" != "true" ]] && return 0
  step "Purging Local Data (PURGE MODE)"
  warn "Deleting: ${PLATFORM_DIR}/data, ${PLATFORM_DIR}/logs, ${PLATFORM_DIR}/tmp"
  read -r -p "  Are you sure? [y/N]: " confirm
  if [[ "$confirm" =~ ^[Yy]$ ]]; then
    rm -rf "${PLATFORM_DIR}/data" "${PLATFORM_DIR}/logs" "${PLATFORM_DIR}/tmp"
    log "Data purged"
  else
    info "Purge cancelled"
  fi
}

cleanup_manifests() {
  [[ -z "$APP_NAME" ]] && return 0
  local manifest_dir="${PLATFORM_DIR}/data/manifests/${APP_NAME}"
  if [[ -d "$manifest_dir" ]]; then
    rm -rf "$manifest_dir"
    log "Deleted manifests: $manifest_dir"
  fi
}

main() {
  parse_args "$@"
  echo -e "\n${BOLD}KubeLaunch Cleanup${RESET}\n"

  [[ "$STOP_SERVERS" == "true" ]] && stop_local_servers
  [[ -n "$APP_NAME" ]] && cleanup_app_k8s
  [[ -n "$APP_NAME" ]] && cleanup_manifests
  [[ "$DELETE_ALL" == "true" ]] && cleanup_all_k8s
  [[ "$DELETE_ALL" == "true" || "$STOP_SERVERS" == "true" ]] && cleanup_docker
  [[ "$PURGE" == "true" ]] && cleanup_data

  echo ""
  echo -e "${GREEN}${BOLD}Cleanup Complete! 🧹${RESET}"
  echo ""
}

main "$@"
