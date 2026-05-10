#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Alert Dispatcher
# Usage: ./scripts/alerts.sh --type crash-loop --app APP --severity critical
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="${PLATFORM_DIR}/logs/alerts.log"
ALERTS_DATA="${PLATFORM_DIR}/data/alerts.jsonl"

ALERT_TYPE="info"; APP_NAME="platform"; SEVERITY="info"
MESSAGE=""; CHANNEL="all"

log()   { echo -e "${GREEN}[ALERT] ✔  $*${RESET}" | tee -a "$LOG_FILE"; }
info()  { echo -e "${BLUE}[ALERT] ℹ  $*${RESET}" | tee -a "$LOG_FILE"; }
warn()  { echo -e "${YELLOW}[ALERT] ⚠  $*${RESET}" | tee -a "$LOG_FILE"; }
error() { echo -e "${RED}[ALERT] ✘  $*${RESET}" | tee -a "$LOG_FILE"; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --type)     ALERT_TYPE="$2";  shift 2 ;;
      --app)      APP_NAME="$2";    shift 2 ;;
      --severity) SEVERITY="$2";    shift 2 ;;
      --message)  MESSAGE="$2";     shift 2 ;;
      --channel)  CHANNEL="$2";     shift 2 ;;
      --watch)    watch_alerts;     exit 0 ;;
      --list)     list_alerts;      exit 0 ;;
      *) error "Unknown: $1"; exit 1 ;;
    esac
  done
}

list_alerts() {
  echo -e "\n${BOLD}Alert History${RESET}\n"
  if [[ -f "$ALERTS_DATA" ]]; then
    cat "$ALERTS_DATA" | while IFS= read -r line; do
      local sev; sev=$(echo "$line" | grep -o '"severity":"[^"]*"' | cut -d'"' -f4)
      case "$sev" in
        critical) echo -e "${RED}$line${RESET}" ;;
        warning)  echo -e "${YELLOW}$line${RESET}" ;;
        *)        echo -e "${BLUE}$line${RESET}" ;;
      esac
    done | tail -50
  else
    warn "No alerts recorded yet"
  fi
}

watch_alerts() {
  info "Watching for Kubernetes events (Ctrl+C to stop)..."
  if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null 2>&1; then
    kubectl get events --all-namespaces --watch \
      --field-selector type=Warning 2>/dev/null \
      | while IFS= read -r event; do
          echo -e "${YELLOW}[EVENT] ${event}${RESET}"
          echo "$event" | grep -qi "crashloop\|OOMKill\|BackOff" \
            && send_alert "pod-crash" "warning" "$event"
        done
  else
    warn "No cluster – simulating event stream"
    local events=("Pod crash detected: app-pod-x9z" "OOMKilled: memory exceeded" "High CPU: 92%" "Image pull error")
    while true; do
      local evt="${events[$((RANDOM % ${#events[@]}))]}"
      echo -e "${YELLOW}[EVENT] $(date '+%H:%M:%S') ${evt}${RESET}"
      sleep 5
    done
  fi
}

send_slack() {
  local msg="$1"
  local webhook="${SLACK_WEBHOOK_URL:-}"
  [[ -z "$webhook" ]] && { warn "SLACK_WEBHOOK_URL not set"; return 0; }

  local emoji
  case "$SEVERITY" in
    critical) emoji=":red_circle:" ;;
    warning)  emoji=":warning:" ;;
    *)        emoji=":information_source:" ;;
  esac

  local payload
  payload=$(cat << JSON
{
  "text": "${emoji} *KubeLaunch Alert*",
  "attachments": [{
    "color": "$([ "$SEVERITY" = "critical" ] && echo "danger" || echo "warning")",
    "fields": [
      {"title": "App", "value": "${APP_NAME}", "short": true},
      {"title": "Type", "value": "${ALERT_TYPE}", "short": true},
      {"title": "Severity", "value": "${SEVERITY}", "short": true},
      {"title": "Time", "value": "$(date -u +%Y-%m-%dT%H:%M:%SZ)", "short": true},
      {"title": "Message", "value": "${msg}", "short": false}
    ]
  }]
}
JSON
)
  if curl -sf -X POST -H "Content-Type: application/json" -d "$payload" "$webhook" &>/dev/null; then
    log "Slack alert sent"
  else
    warn "Slack webhook failed"
  fi
}

send_discord() {
  local msg="$1"
  local webhook="${DISCORD_WEBHOOK_URL:-}"
  [[ -z "$webhook" ]] && { warn "DISCORD_WEBHOOK_URL not set"; return 0; }

  local color
  case "$SEVERITY" in
    critical) color=16711680 ;;  # Red
    warning)  color=16776960 ;;  # Yellow
    *)        color=3447003  ;;  # Blue
  esac

  local payload
  payload=$(cat << JSON
{
  "embeds": [{
    "title": "🚨 KubeLaunch Alert",
    "color": ${color},
    "fields": [
      {"name": "App", "value": "${APP_NAME}", "inline": true},
      {"name": "Type", "value": "${ALERT_TYPE}", "inline": true},
      {"name": "Severity", "value": "${SEVERITY}", "inline": true},
      {"name": "Message", "value": "${msg}"}
    ],
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  }]
}
JSON
)
  if curl -sf -X POST -H "Content-Type: application/json" -d "$payload" "$webhook" &>/dev/null; then
    log "Discord alert sent"
  else
    warn "Discord webhook failed"
  fi
}

send_email() {
  local msg="$1"
  if ! command -v sendmail &>/dev/null && ! command -v mail &>/dev/null; then
    warn "No mail agent installed – email alert skipped"
    return 0
  fi
  local smtp_user="${SMTP_USER:-}"
  [[ -z "$smtp_user" ]] && { warn "SMTP_USER not set – email skipped"; return 0; }

  echo -e "Subject: [KubeLaunch] ${SEVERITY^^} Alert: ${APP_NAME}\n\n${msg}" \
    | sendmail "$smtp_user" 2>/dev/null && log "Email alert sent" || warn "Email send failed"
}

record_alert() {
  local msg="$1"
  mkdir -p "${PLATFORM_DIR}/data"
  local record
  record=$(cat << JSON
{"id":"$(date +%s%N)","appName":"${APP_NAME}","type":"${ALERT_TYPE}","severity":"${SEVERITY}","message":"${msg}","createdAt":"$(date -u +%Y-%m-%dT%H:%M:%SZ)"}
JSON
)
  echo "$record" >> "$ALERTS_DATA"
  log "Alert recorded to: $ALERTS_DATA"
}

send_alert() {
  local type="${1:-$ALERT_TYPE}"
  local sev="${2:-$SEVERITY}"
  local msg="${3:-$MESSAGE}"

  [[ -z "$msg" ]] && msg="[${type}] Alert triggered for app: ${APP_NAME}"

  # Load env
  [[ -f "${PLATFORM_DIR}/.env" ]] && source "${PLATFORM_DIR}/.env" 2>/dev/null || true

  info "Sending alert: [${sev}] ${type} → ${APP_NAME}"
  info "Message: ${msg}"

  record_alert "$msg"

  case "$CHANNEL" in
    slack)   send_slack "$msg" ;;
    discord) send_discord "$msg" ;;
    email)   send_email "$msg" ;;
    all)
      send_slack "$msg"
      send_discord "$msg"
      send_email "$msg"
      ;;
  esac

  # Print to console too
  case "$sev" in
    critical) echo -e "\n${RED}${BOLD}🚨 CRITICAL: ${msg}${RESET}\n" ;;
    warning)  echo -e "\n${YELLOW}${BOLD}⚠ WARNING: ${msg}${RESET}\n" ;;
    *)        echo -e "\n${BLUE}ℹ INFO: ${msg}${RESET}\n" ;;
  esac
}

main() {
  mkdir -p "${PLATFORM_DIR}/logs"
  echo "[$(date)] Alert dispatcher started" >> "$LOG_FILE"
  parse_args "$@"
  send_alert "$ALERT_TYPE" "$SEVERITY" "$MESSAGE"
}

main "$@"
