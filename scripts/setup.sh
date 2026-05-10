#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Platform Setup Script
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="${PLATFORM_DIR}/logs/setup.log"

log()   { echo -e "${GREEN}[$(date '+%H:%M:%S')] ✔  $*${RESET}" | tee -a "$LOG_FILE"; }
info()  { echo -e "${BLUE}[$(date '+%H:%M:%S')] ℹ  $*${RESET}" | tee -a "$LOG_FILE"; }
warn()  { echo -e "${YELLOW}[$(date '+%H:%M:%S')] ⚠  $*${RESET}" | tee -a "$LOG_FILE"; }
error() { echo -e "${RED}[$(date '+%H:%M:%S')] ✘  $*${RESET}" | tee -a "$LOG_FILE"; }
step()  { echo -e "\n${CYAN}${BOLD}━━━ $* ━━━${RESET}\n" | tee -a "$LOG_FILE"; }

banner() {
  echo -e "${CYAN}${BOLD}"
  echo " _  __      _          _                           _     "
  echo "| |/ /     | |        | |                         | |    "
  echo "| ' /_   _ | |__   ___| |     __ _ _   _ _ __  ___| |__  "
  echo "|  <| | | || '_ \\ / _ \\ |    / _\` | | | | '_ \\/ __| '_ \\ "
  echo "| . \\ |_| || |_) |  __/ |___| (_| | |_| | | | \\__ \\ | | |"
  echo "|_|\\_\\__,_||_.__/ \\___|______\\__,_|\\__,_|_| |_|___/_| |_|"
  echo ""
  echo "   Kubernetes Auto Deployment Platform  v1.0.0"
  echo -e "${RESET}"
}

create_directories() {
  step "Creating Project Directories"
  local dirs=("${PLATFORM_DIR}/logs" "${PLATFORM_DIR}/data" "${PLATFORM_DIR}/data/deployments"
    "${PLATFORM_DIR}/data/manifests" "${PLATFORM_DIR}/data/backups" "${PLATFORM_DIR}/data/metrics" "${PLATFORM_DIR}/tmp")
  for dir in "${dirs[@]}"; do
    mkdir -p "$dir" && log "Created: $dir"
  done
}

setup_environment() {
  step "Setting Up Environment"
  local env_file="${PLATFORM_DIR}/.env"
  if [[ -f "$env_file" ]]; then
    warn ".env already exists – skipping"; return 0
  fi
  cp "${PLATFORM_DIR}/.env.example" "$env_file" 2>/dev/null || cat > "$env_file" << 'ENVEOF'
NODE_ENV=development
PORT=5000
MONGODB_URI=mongodb://localhost:27017/kubelaunch
JWT_SECRET=kubelaunch-super-secret-change-in-production
JWT_EXPIRES_IN=7d
DOCKERHUB_USERNAME=your-dockerhub-username
DOCKERHUB_TOKEN=your-dockerhub-token
JENKINS_URL=http://localhost:8080
JENKINS_USER=admin
JENKINS_TOKEN=your-jenkins-api-token
KUBECONFIG=/root/.kube/config
K8S_DEMO_MODE=true
PROMETHEUS_URL=http://localhost:9090
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USER=your-email@gmail.com
SMTP_PASS=your-app-password
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/xxx/yyy/zzz
DISCORD_WEBHOOK_URL=https://discord.com/api/webhooks/xxx/yyy
ENVEOF
  log "Generated .env file"
}

setup_backend() {
  step "Setting Up Backend"
  cd "${PLATFORM_DIR}/backend"
  info "Installing backend npm dependencies..."
  npm install --silent 2>>"$LOG_FILE" && log "Backend dependencies installed"
  cd "$PLATFORM_DIR"
}

setup_frontend() {
  step "Setting Up Frontend"
  cd "${PLATFORM_DIR}/frontend"
  info "Installing frontend npm dependencies..."
  npm install --silent 2>>"$LOG_FILE" && log "Frontend dependencies installed"
  cd "$PLATFORM_DIR"
}

setup_kubernetes() {
  step "Setting Up Kubernetes Namespaces"
  if ! command -v kubectl &>/dev/null; then
    warn "kubectl not found – running in DEMO MODE"; return 0
  fi
  if ! kubectl cluster-info &>/dev/null 2>&1; then
    warn "No Kubernetes cluster reachable – DEMO MODE active"; return 0
  fi
  for ns in kubelaunch kubelaunch-monitoring kubelaunch-staging kubelaunch-production; do
    kubectl get namespace "$ns" &>/dev/null 2>&1 \
      && log "Namespace exists: $ns" \
      || { kubectl create namespace "$ns"; log "Created namespace: $ns"; }
  done
}

setup_docker_network() {
  step "Setting Up Docker Network"
  if ! command -v docker &>/dev/null; then
    warn "Docker not found – skipping"; return 0
  fi
  local net="kubelaunch-net"
  docker network ls --format '{{.Name}}' | grep -q "^${net}$" \
    && log "Docker network '${net}' already exists" \
    || { docker network create "$net"; log "Created Docker network: ${net}"; }
}

print_summary() {
  echo -e "\n${GREEN}${BOLD}╔═══════════════════════════════════════════╗${RESET}"
  echo -e "${GREEN}${BOLD}║     KubeLaunch Setup Complete! 🚀          ║${RESET}"
  echo -e "${GREEN}${BOLD}╚═══════════════════════════════════════════╝${RESET}"
  echo -e "\n  ${BOLD}Next Steps:${RESET}"
  echo -e "  1. Edit ${YELLOW}.env${RESET} with your credentials"
  echo -e "  2. Start: ${CYAN}./scripts/deploy.sh --local${RESET}"
  echo -e "  3. Docker: ${CYAN}docker-compose -f docker/docker-compose.yml up${RESET}\n"
  echo -e "  ${BOLD}URLs:${RESET}"
  echo -e "  • Frontend:   ${CYAN}http://localhost:3000${RESET}"
  echo -e "  • Backend:    ${CYAN}http://localhost:5000${RESET}"
  echo -e "  • Grafana:    ${CYAN}http://localhost:3001${RESET} (admin/kubelaunch)\n"
}

main() {
  mkdir -p "$(dirname "$LOG_FILE")"
  banner
  echo "[$(date)] Setup started" >> "$LOG_FILE"
  create_directories
  setup_environment
  setup_backend
  setup_frontend
  setup_kubernetes
  setup_docker_network
  print_summary
  echo "[$(date)] Setup completed" >> "$LOG_FILE"
}

main "$@"
