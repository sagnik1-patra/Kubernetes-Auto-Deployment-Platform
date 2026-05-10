#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Install Dependencies Script
# Installs: Node.js, Docker, kubectl, Helm, Minikube
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

log()   { echo -e "${GREEN}[INSTALL] ✔  $*${RESET}"; }
info()  { echo -e "${BLUE}[INSTALL] ℹ  $*${RESET}"; }
warn()  { echo -e "${YELLOW}[INSTALL] ⚠  $*${RESET}"; }
error() { echo -e "${RED}[INSTALL] ✘  $*${RESET}"; }
step()  { echo -e "\n${CYAN}${BOLD}━━━ $* ━━━${RESET}\n"; }

detect_os() {
  if [[ -f /etc/debian_version ]]; then echo "debian"
  elif [[ -f /etc/redhat-release ]]; then echo "rhel"
  elif [[ "$OSTYPE" == "darwin"* ]]; then echo "macos"
  elif [[ "$OSTYPE" == "msys" || "$OSTYPE" == "cygwin" ]]; then echo "windows"
  else echo "unknown"
  fi
}

install_nodejs() {
  step "Installing Node.js 20.x"
  if command -v node &>/dev/null; then
    log "Node.js already installed: $(node --version)"; return 0
  fi
  local os; os="$(detect_os)"
  case "$os" in
    debian)
      curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
      sudo apt-get install -y nodejs
      ;;
    rhel)
      curl -fsSL https://rpm.nodesource.com/setup_20.x | sudo bash -
      sudo yum install -y nodejs
      ;;
    macos)
      brew install node@20
      ;;
    windows)
      warn "Windows detected – download Node.js from: https://nodejs.org"
      warn "Or use WSL for Bash script compatibility"
      ;;
  esac
  command -v node &>/dev/null && log "Node.js installed: $(node --version)"
}

install_docker() {
  step "Installing Docker"
  if command -v docker &>/dev/null; then
    log "Docker already installed: $(docker --version)"; return 0
  fi
  local os; os="$(detect_os)"
  case "$os" in
    debian)
      curl -fsSL https://get.docker.com | sh
      sudo usermod -aG docker "$USER"
      ;;
    macos)
      warn "Install Docker Desktop for Mac: https://docs.docker.com/desktop/mac/"
      ;;
    windows)
      warn "Install Docker Desktop for Windows: https://docs.docker.com/desktop/windows/"
      ;;
  esac
  command -v docker &>/dev/null && log "Docker installed: $(docker --version)"
}

install_kubectl() {
  step "Installing kubectl"
  if command -v kubectl &>/dev/null; then
    log "kubectl already installed: $(kubectl version --client --short 2>/dev/null)"; return 0
  fi
  local os; os="$(detect_os)"
  local version
  version=$(curl -fsSL https://dl.k8s.io/release/stable.txt 2>/dev/null || echo "v1.29.0")

  case "$os" in
    debian|rhel)
      curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${version}/bin/linux/amd64/kubectl"
      chmod +x /tmp/kubectl && sudo mv /tmp/kubectl /usr/local/bin/kubectl
      ;;
    macos)
      brew install kubectl
      ;;
    windows)
      warn "Install kubectl for Windows: https://kubernetes.io/docs/tasks/tools/install-kubectl-windows/"
      ;;
  esac
  command -v kubectl &>/dev/null && log "kubectl installed: $(kubectl version --client --short 2>/dev/null)"
}

install_helm() {
  step "Installing Helm"
  if command -v helm &>/dev/null; then
    log "Helm already installed: $(helm version --short)"; return 0
  fi
  local os; os="$(detect_os)"
  case "$os" in
    debian|rhel)
      curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
      ;;
    macos)
      brew install helm
      ;;
    windows)
      warn "Install Helm for Windows: https://helm.sh/docs/intro/install/"
      ;;
  esac
  command -v helm &>/dev/null && log "Helm installed: $(helm version --short)"
}

install_minikube() {
  step "Installing Minikube (local K8s)"
  if command -v minikube &>/dev/null; then
    log "Minikube already installed: $(minikube version --short)"; return 0
  fi
  local os; os="$(detect_os)"
  case "$os" in
    debian|rhel)
      curl -fsSLo /tmp/minikube "https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64"
      chmod +x /tmp/minikube && sudo mv /tmp/minikube /usr/local/bin/minikube
      ;;
    macos)
      brew install minikube
      ;;
    windows)
      warn "Install Minikube: https://minikube.sigs.k8s.io/docs/start/"
      ;;
  esac
  command -v minikube &>/dev/null && log "Minikube installed: $(minikube version --short)"
}

start_minikube() {
  step "Starting Minikube Cluster"
  if ! command -v minikube &>/dev/null; then
    warn "Minikube not installed – skipping"
    return 0
  fi

  if minikube status &>/dev/null 2>&1; then
    log "Minikube already running"
    return 0
  fi

  info "Starting Minikube with 2 CPUs, 4GB RAM..."
  minikube start \
    --cpus=2 \
    --memory=4096 \
    --addons=ingress,metrics-server,dashboard \
    --driver=docker 2>&1

  minikube addons enable ingress 2>/dev/null || true
  minikube addons enable metrics-server 2>/dev/null || true

  log "Minikube started!"
  info "Dashboard: minikube dashboard"
  info "Tunnel:    minikube tunnel (for LoadBalancer services)"
}

install_jq() {
  if command -v jq &>/dev/null; then return 0; fi
  local os; os="$(detect_os)"
  case "$os" in
    debian) sudo apt-get install -y jq ;;
    rhel)   sudo yum install -y jq ;;
    macos)  brew install jq ;;
  esac
}

print_summary() {
  echo ""
  echo -e "${GREEN}${BOLD}╔══════════════════════════════════════════╗${RESET}"
  echo -e "${GREEN}${BOLD}║    Dependencies Installation Summary      ║${RESET}"
  echo -e "${GREEN}${BOLD}╚══════════════════════════════════════════╝${RESET}"
  echo ""
  local tools=("node" "npm" "docker" "kubectl" "helm" "minikube" "git" "curl" "jq")
  for tool in "${tools[@]}"; do
    if command -v "$tool" &>/dev/null; then
      echo -e "  ${GREEN}✔${RESET} $tool"
    else
      echo -e "  ${RED}✘${RESET} $tool (not found)"
    fi
  done
  echo ""
  echo -e "  Next: ${CYAN}./scripts/setup.sh${RESET}"
  echo ""
}

main() {
  echo -e "${BOLD}\nKubeLaunch – Dependency Installer${RESET}\n"
  echo -e "OS: $(detect_os) | Date: $(date)\n"

  install_nodejs
  install_docker
  install_kubectl
  install_helm
  install_minikube
  install_jq

  if [[ "${1:-}" == "--start-minikube" ]]; then
    start_minikube
  fi

  print_summary
}

main "$@"
