#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Jenkins Pipeline Trigger
# Usage: ./scripts/jenkins-trigger.sh --app APP --image IMAGE [--branch main]
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="${PLATFORM_DIR}/logs/jenkins.log"

APP_NAME=""; IMAGE=""; BRANCH="main"; WAIT=false

log()   { echo -e "${GREEN}[JENKINS] ✔  $*${RESET}" | tee -a "$LOG_FILE"; }
info()  { echo -e "${BLUE}[JENKINS] ℹ  $*${RESET}" | tee -a "$LOG_FILE"; }
warn()  { echo -e "${YELLOW}[JENKINS] ⚠  $*${RESET}" | tee -a "$LOG_FILE"; }
error() { echo -e "${RED}[JENKINS] ✘  $*${RESET}" | tee -a "$LOG_FILE"; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --app)    APP_NAME="$2"; shift 2 ;;
      --image)  IMAGE="$2";    shift 2 ;;
      --branch) BRANCH="$2";   shift 2 ;;
      --wait)   WAIT=true;     shift ;;
      *) error "Unknown: $1"; exit 1 ;;
    esac
  done
  [[ -z "$APP_NAME" ]] && { error "--app required"; exit 1; }
}

trigger_build() {
  # Load credentials
  [[ -f "${PLATFORM_DIR}/.env" ]] && source "${PLATFORM_DIR}/.env" 2>/dev/null || true
  local jenkins_url="${JENKINS_URL:-http://localhost:8080}"
  local jenkins_user="${JENKINS_USER:-admin}"
  local jenkins_token="${JENKINS_TOKEN:-}"

  info "Triggering Jenkins build for: ${APP_NAME}"
  info "Branch: ${BRANCH} | Jenkins: ${jenkins_url}"

  local job_name="kubelaunch-${APP_NAME}"
  local params="BRANCH=${BRANCH}&IMAGE_NAME=${IMAGE:-$APP_NAME}&APP_NAME=${APP_NAME}"
  local trigger_url="${jenkins_url}/job/${job_name}/buildWithParameters?${params}"

  if command -v curl &>/dev/null && [[ -n "$jenkins_token" ]]; then
    local response
    response=$(curl -sf -X POST "$trigger_url" \
      -u "${jenkins_user}:${jenkins_token}" \
      --data-urlencode "BRANCH=${BRANCH}" \
      -w "%{http_code}" -o /dev/null 2>>"$LOG_FILE" || echo "000")

    case "$response" in
      201|200) log "Build triggered successfully (HTTP $response)" ;;
      401)     error "Jenkins authentication failed – check credentials" ;;
      404)     error "Jenkins job '${job_name}' not found" ;;
      000)     warn "Jenkins not reachable – simulating trigger" ;;
      *)       warn "Unexpected response: HTTP $response" ;;
    esac
  else
    warn "curl/jenkins-token unavailable – simulating trigger"
    simulate_jenkins_build
  fi

  if [[ "$WAIT" == "true" ]]; then
    poll_build_status "${jenkins_url}" "${job_name}" "${jenkins_user}" "${jenkins_token}"
  fi
}

simulate_jenkins_build() {
  local stages=("Checkout" "Install Dependencies" "Run Tests" "Docker Build" "Docker Push" "Deploy Trigger")
  echo ""
  echo -e "  ${BOLD}[DEMO] Jenkins Pipeline: kubelaunch-${APP_NAME}${RESET}"
  echo -e "  Branch: ${BRANCH}"
  echo ""
  for stage in "${stages[@]}"; do
    echo -ne "  Stage: ${stage}..."
    sleep 0.8
    echo -e " ${GREEN}✔ SUCCESS${RESET}"
  done
  echo ""
  log "Demo build completed for '${APP_NAME}'"
}

poll_build_status() {
  local jenkins_url="$1"; local job="$2"
  local user="$3"; local token="$4"
  local max_wait=300; local elapsed=0

  info "Waiting for build to complete (max ${max_wait}s)..."
  while [[ $elapsed -lt $max_wait ]]; do
    local status
    status=$(curl -sf -u "${user}:${token}" \
      "${jenkins_url}/job/${job}/lastBuild/api/json" 2>/dev/null \
      | grep -o '"result":"[^"]*"' | cut -d'"' -f4 || echo "UNKNOWN")

    case "$status" in
      SUCCESS)  log "Build SUCCEEDED"; return 0 ;;
      FAILURE)  error "Build FAILED"; return 1 ;;
      ABORTED)  warn "Build ABORTED"; return 1 ;;
      null|"")  info "Build still running... (${elapsed}s)"; sleep 10; elapsed=$((elapsed + 10)) ;;
      *)        info "Status: ${status} (${elapsed}s)"; sleep 10; elapsed=$((elapsed + 10)) ;;
    esac
  done
  warn "Build timeout after ${max_wait}s"
}

main() {
  mkdir -p "${PLATFORM_DIR}/logs"
  parse_args "$@"
  echo "[$(date)] Jenkins trigger started for ${APP_NAME}" >> "$LOG_FILE"
  trigger_build
}

main "$@"
