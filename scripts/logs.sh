#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Pod Log Streaming Script
# Usage: ./scripts/logs.sh --app APP [--ns NAMESPACE] [--follow] [--download]
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

APP_NAME=""; NAMESPACE="default"; FOLLOW=false; DOWNLOAD=false
LINES=200; SEARCH=""; SINCE="1h"; CONTAINER=""

log()  { echo -e "${GREEN}[LOGS] ✔  $*${RESET}"; }
info() { echo -e "${BLUE}[LOGS] ℹ  $*${RESET}"; }
warn() { echo -e "${YELLOW}[LOGS] ⚠  $*${RESET}"; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --app)       APP_NAME="$2";   shift 2 ;;
      --ns)        NAMESPACE="$2";  shift 2 ;;
      --follow|-f) FOLLOW=true;     shift ;;
      --download)  DOWNLOAD=true;   shift ;;
      --lines)     LINES="$2";      shift 2 ;;
      --search)    SEARCH="$2";     shift 2 ;;
      --since)     SINCE="$2";      shift 2 ;;
      --container) CONTAINER="$2";  shift 2 ;;
      *) echo "Unknown: $1"; exit 1 ;;
    esac
  done
  [[ -z "$APP_NAME" ]] && { echo "Usage: $0 --app APP_NAME [options]"; exit 1; }
}

get_pods() {
  if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null 2>&1; then
    kubectl get pods -n "$NAMESPACE" -l "app=${APP_NAME}" \
      --field-selector=status.phase=Running \
      -o jsonpath='{.items[*].metadata.name}' 2>/dev/null
  else
    echo "demo-pod-${APP_NAME}-abc12"
  fi
}

stream_live_logs() {
  local pod="$1"
  local container_flag=""
  [[ -n "$CONTAINER" ]] && container_flag="-c $CONTAINER"

  info "Streaming logs from pod: ${pod}"
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"

  if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null 2>&1; then
    local flags=(-n "$NAMESPACE" --since="$SINCE" --tail="$LINES")
    [[ "$FOLLOW" == "true" ]] && flags+=(--follow)
    [[ -n "$CONTAINER" ]] && flags+=(-c "$CONTAINER")

    if [[ -n "$SEARCH" ]]; then
      kubectl logs "${pod}" "${flags[@]}" 2>/dev/null | grep --color=always "$SEARCH"
    else
      kubectl logs "${pod}" "${flags[@]}" 2>/dev/null
    fi
  else
    # Demo mode: generate realistic sample logs
    simulate_logs "$pod"
  fi
}

simulate_logs() {
  local pod="$1"
  local levels=("INFO" "INFO" "INFO" "WARN" "ERROR" "DEBUG")
  local messages=(
    "Application started on port 3000"
    "Connected to MongoDB"
    "GET /api/health 200 12ms"
    "POST /api/apps 201 45ms"
    "GET /api/deployments 200 23ms"
    "Kubernetes deployment applied successfully"
    "HPA scaling up: 2 → 3 replicas"
    "Prometheus metrics scraped"
    "JWT token validated for user: admin"
    "High memory usage detected: 78%"
    "Pod scheduled on node: worker-1"
    "Image pull completed: nginx:latest"
  )

  info "Demo logs for pod: ${pod} (last ${LINES} lines, since ${SINCE})"
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"

  local count=0
  local start_time=$(($(date +%s) - 3600))

  while [[ $count -lt $LINES ]]; do
    local ts
    ts="$(date -d "@$((start_time + count * 18))" '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || date '+%Y-%m-%dT%H:%M:%SZ')"
    local level="${levels[$((RANDOM % ${#levels[@]}))]}"
    local msg="${messages[$((RANDOM % ${#messages[@]}))]}"

    case "$level" in
      ERROR) echo -e "${RED}${ts} [${level}] ${pod}: ${msg}${RESET}" ;;
      WARN)  echo -e "${YELLOW}${ts} [${level}] ${pod}: ${msg}${RESET}" ;;
      DEBUG) echo -e "${BLUE}${ts} [${level}] ${pod}: ${msg}${RESET}" ;;
      *)     echo -e "${ts} [${level}] ${pod}: ${msg}" ;;
    esac

    [[ -n "$SEARCH" ]] && ! echo "$msg" | grep -q "$SEARCH" && { count=$((count + 1)); continue; }
    count=$((count + 1))

    if [[ "$FOLLOW" == "true" ]]; then
      sleep 0.5
    fi
  done

  if [[ "$FOLLOW" == "true" ]]; then
    info "Following logs (Ctrl+C to stop)..."
    while true; do
      local ts
      ts="$(date '+%Y-%m-%dT%H:%M:%SZ')"
      local level="${levels[$((RANDOM % ${#levels[@]}))]}"
      local msg="${messages[$((RANDOM % ${#messages[@]}))]}"
      echo -e "${ts} [${level}] ${pod}: ${msg}"
      sleep 2
    done
  fi
}

download_logs() {
  local pod="$1"
  local out_file="${PLATFORM_DIR}/data/logs/${APP_NAME}_${pod}_$(date +%Y%m%d_%H%M%S).log"
  mkdir -p "${PLATFORM_DIR}/data/logs"

  info "Downloading logs to: $out_file"
  if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null 2>&1; then
    kubectl logs "$pod" -n "$NAMESPACE" --since="$SINCE" > "$out_file" 2>/dev/null
  else
    simulate_logs "$pod" > "$out_file" 2>/dev/null || true
  fi
  log "Logs saved: $out_file"
}

main() {
  parse_args "$@"

  echo -e "\n${BOLD}KubeLaunch Log Viewer${RESET}"
  echo -e "App: ${CYAN}${APP_NAME}${RESET} | Namespace: ${CYAN}${NAMESPACE}${RESET}"
  echo ""

  local pods
  pods="$(get_pods)"

  if [[ -z "$pods" ]]; then
    warn "No running pods found for app '${APP_NAME}' in namespace '${NAMESPACE}'"
    exit 1
  fi

  local pod_arr=($pods)
  info "Found ${#pod_arr[@]} pod(s): ${pods}"

  # Use first pod for log streaming
  local primary_pod="${pod_arr[0]}"

  if [[ "$DOWNLOAD" == "true" ]]; then
    for pod in "${pod_arr[@]}"; do
      download_logs "$pod"
    done
  else
    stream_live_logs "$primary_pod"
  fi
}

main "$@"
