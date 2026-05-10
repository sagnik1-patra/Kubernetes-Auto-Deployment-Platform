#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Rollback Script
# Usage: ./scripts/rollback.sh --app APP_NAME [--ns NAMESPACE] [--version VERSION]
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="${PLATFORM_DIR}/logs/rollback.log"
DEPLOY_DATA_DIR="${PLATFORM_DIR}/data/deployments"

APP_NAME=""; NAMESPACE="default"; VERSION=""

log()   { echo -e "${GREEN}[$(date '+%H:%M:%S')] ✔  $*${RESET}" | tee -a "$LOG_FILE"; }
info()  { echo -e "${BLUE}[$(date '+%H:%M:%S')] ℹ  $*${RESET}" | tee -a "$LOG_FILE"; }
warn()  { echo -e "${YELLOW}[$(date '+%H:%M:%S')] ⚠  $*${RESET}" | tee -a "$LOG_FILE"; }
error() { echo -e "${RED}[$(date '+%H:%M:%S')] ✘  $*${RESET}" | tee -a "$LOG_FILE"; }
step()  { echo -e "\n${CYAN}${BOLD}━━━ $* ━━━${RESET}\n" | tee -a "$LOG_FILE"; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --app)     APP_NAME="$2";   shift 2 ;;
      --ns)      NAMESPACE="$2";  shift 2 ;;
      --version) VERSION="$2";    shift 2 ;;
      --list)    list_history; exit 0 ;;
      *) error "Unknown: $1"; exit 1 ;;
    esac
  done
}

list_history() {
  step "Deployment History"
  if [[ -z "$APP_NAME" ]]; then
    info "All deployment records:"
    ls -lt "${DEPLOY_DATA_DIR}"/*.json 2>/dev/null | head -20 || warn "No deployment records found"
  else
    info "History for: $APP_NAME"
    ls -lt "${DEPLOY_DATA_DIR}/${APP_NAME}"_*.json 2>/dev/null || warn "No records for ${APP_NAME}"
  fi
  echo ""
  info "Kubernetes rollout history:"
  if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null 2>&1; then
    kubectl rollout history "deployment/${APP_NAME}" -n "${NAMESPACE}" 2>/dev/null || warn "No K8s history found"
  else
    warn "Kubernetes not reachable – showing local history only"
  fi
}

perform_kubectl_rollback() {
  step "Rolling Back via kubectl"
  if ! command -v kubectl &>/dev/null || ! kubectl cluster-info &>/dev/null 2>&1; then
    warn "kubectl not available – simulating rollback"
    simulate_rollback
    return 0
  fi

  if [[ -n "$VERSION" ]]; then
    info "Rolling back to revision: ${VERSION}"
    kubectl rollout undo "deployment/${APP_NAME}" -n "${NAMESPACE}" --to-revision="${VERSION}" \
      2>>"$LOG_FILE"
  else
    info "Rolling back to previous revision"
    kubectl rollout undo "deployment/${APP_NAME}" -n "${NAMESPACE}" \
      2>>"$LOG_FILE"
  fi

  info "Waiting for rollback to complete..."
  kubectl rollout status "deployment/${APP_NAME}" -n "${NAMESPACE}" --timeout=120s \
    2>>"$LOG_FILE" \
    && log "Rollback successful!" \
    || error "Rollback failed – manual intervention required"
}

simulate_rollback() {
  info "Simulating rollback for '${APP_NAME}'..."
  local record_file="${DEPLOY_DATA_DIR}/${APP_NAME}_latest.json"
  if [[ -f "$record_file" ]]; then
    local prev_image
    prev_image=$(grep -o '"dockerImage":"[^"]*"' "$record_file" | cut -d'"' -f4)
    info "Previous image: ${prev_image}"
    sleep 1
    log "Rollback simulation complete"
  else
    warn "No previous deployment record found for '${APP_NAME}'"
  fi
}

record_rollback() {
  local rollback_log="${DEPLOY_DATA_DIR}/${APP_NAME}_rollback_$(date +%Y%m%d_%H%M%S).json"
  cat > "$rollback_log" << JSON
{
  "appName": "${APP_NAME}",
  "namespace": "${NAMESPACE}",
  "rolledBackAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "targetVersion": "${VERSION:-previous}",
  "status": "completed"
}
JSON
  log "Rollback recorded: $rollback_log"
}

main() {
  mkdir -p "${PLATFORM_DIR}/logs" "$DEPLOY_DATA_DIR"
  echo "[$(date)] Rollback started" >> "$LOG_FILE"
  parse_args "$@"

  [[ -z "$APP_NAME" ]] && { error "--app required"; exit 1; }

  step "Initiating Rollback: ${APP_NAME} (namespace: ${NAMESPACE})"
  perform_kubectl_rollback
  record_rollback

  echo ""
  echo -e "${GREEN}${BOLD}Rollback Complete for '${APP_NAME}'! ↩${RESET}"
  echo -e "  Verify: ${CYAN}kubectl get pods -n ${NAMESPACE}${RESET}"
  echo ""
}

main "$@"
