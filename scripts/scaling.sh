#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – HPA Scaling Manager
# Usage: ./scripts/scaling.sh --app APP [--ns NS] [--min N] [--max N]
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

APP_NAME=""; NAMESPACE="default"; MIN_REP=1; MAX_REP=10
CPU_TARGET=70; ACTION="status"

log()  { echo -e "${GREEN}[SCALE] ✔  $*${RESET}"; }
info() { echo -e "${BLUE}[SCALE] ℹ  $*${RESET}"; }
warn() { echo -e "${YELLOW}[SCALE] ⚠  $*${RESET}"; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --app)    APP_NAME="$2";   shift 2 ;;
      --ns)     NAMESPACE="$2";  shift 2 ;;
      --min)    MIN_REP="$2";    shift 2 ;;
      --max)    MAX_REP="$2";    shift 2 ;;
      --cpu)    CPU_TARGET="$2"; shift 2 ;;
      --scale)  ACTION="scale";  shift ;;
      --status) ACTION="status"; shift ;;
      --patch)  ACTION="patch";  shift ;;
      *) echo "Unknown: $1"; exit 1 ;;
    esac
  done
  [[ -z "$APP_NAME" ]] && { echo "Usage: $0 --app APP_NAME [--action scale|status|patch]"; exit 1; }
}

show_status() {
  echo -e "\n${BOLD}HPA Status: ${APP_NAME}${RESET}"
  if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null 2>&1; then
    kubectl get hpa "${APP_NAME}-hpa" -n "$NAMESPACE" 2>/dev/null || warn "HPA not found"
    echo ""
    kubectl get pods -n "$NAMESPACE" -l "app=${APP_NAME}" 2>/dev/null | head -20
  else
    # Demo output
    echo -e "  ${CYAN}NAME                REFERENCE                TARGETS   MINPODS  MAXPODS  REPLICAS${RESET}"
    echo -e "  ${APP_NAME}-hpa   Deployment/${APP_NAME}   45%/70%   ${MIN_REP}        ${MAX_REP}       2"
    echo ""
    echo -e "  ${BOLD}Pods:${RESET}"
    echo -e "  ${APP_NAME}-7d8f9-abc12   Running   2m"
    echo -e "  ${APP_NAME}-7d8f9-xyz34   Running   2m"
  fi
}

scale_deployment() {
  info "Scaling ${APP_NAME}: min=${MIN_REP}, max=${MAX_REP}, cpu-target=${CPU_TARGET}%"
  if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null 2>&1; then
    kubectl autoscale deployment "${APP_NAME}" \
      -n "$NAMESPACE" \
      --min="${MIN_REP}" \
      --max="${MAX_REP}" \
      --cpu-percent="${CPU_TARGET}" 2>/dev/null \
      && log "HPA configured" || warn "HPA may already exist – patching..."
    patch_hpa
  else
    warn "No cluster – simulating HPA update"
    log "Demo: HPA updated for ${APP_NAME} (min:${MIN_REP}, max:${MAX_REP}, cpu:${CPU_TARGET}%)"
  fi
}

patch_hpa() {
  info "Patching HPA for ${APP_NAME}"
  local patch
  patch=$(cat << JSON
{
  "spec": {
    "minReplicas": ${MIN_REP},
    "maxReplicas": ${MAX_REP},
    "metrics": [{
      "type": "Resource",
      "resource": {
        "name": "cpu",
        "target": {
          "type": "Utilization",
          "averageUtilization": ${CPU_TARGET}
        }
      }
    }]
  }
}
JSON
)
  if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null 2>&1; then
    kubectl patch hpa "${APP_NAME}-hpa" -n "$NAMESPACE" --type=merge -p "$patch" 2>/dev/null \
      && log "HPA patched successfully" \
      || warn "Could not patch HPA"
  else
    log "Demo: HPA patched for ${APP_NAME}"
  fi
}

main() {
  parse_args "$@"
  echo -e "\n${BOLD}KubeLaunch HPA Manager${RESET}\n"
  case "$ACTION" in
    status) show_status ;;
    scale)  scale_deployment ;;
    patch)  patch_hpa ;;
    *) show_status ;;
  esac
}

main "$@"
