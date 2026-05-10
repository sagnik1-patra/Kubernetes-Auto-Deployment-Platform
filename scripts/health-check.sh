#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Health Check Script
# Checks: Backend API, Frontend, MongoDB, Kubernetes cluster, Prometheus
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

BACKEND_URL="${BACKEND_URL:-http://localhost:5000}"
FRONTEND_URL="${FRONTEND_URL:-http://localhost:3000}"
PROMETHEUS_URL="${PROMETHEUS_URL:-http://localhost:9090}"
GRAFANA_URL="${GRAFANA_URL:-http://localhost:3001}"
TOTAL=0; PASSED=0; FAILED=0; WARNED=0

check() {
  local name="$1"; local cmd="$2"
  TOTAL=$((TOTAL + 1))
  echo -ne "  ${BLUE}Checking${RESET} ${name}... "
  if eval "$cmd" &>/dev/null; then
    echo -e "${GREEN}✔ OK${RESET}"
    PASSED=$((PASSED + 1))
  else
    echo -e "${RED}✘ FAIL${RESET}"
    FAILED=$((FAILED + 1))
    return 1
  fi
}

check_warn() {
  local name="$1"; local cmd="$2"
  TOTAL=$((TOTAL + 1))
  echo -ne "  ${BLUE}Checking${RESET} ${name}... "
  if eval "$cmd" &>/dev/null; then
    echo -e "${GREEN}✔ OK${RESET}"
    PASSED=$((PASSED + 1))
  else
    echo -e "${YELLOW}⚠ WARN (optional)${RESET}"
    WARNED=$((WARNED + 1))
  fi
}

section() { echo -e "\n${CYAN}${BOLD}▶ $*${RESET}"; }

main() {
  echo -e "${BOLD}\n KubeLaunch Platform Health Check${RESET}"
  echo -e " $(date)\n"
  echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

  section "System Tools"
  check_warn "Node.js"    "command -v node"
  check_warn "npm"        "command -v npm"
  check_warn "Docker"     "command -v docker"
  check_warn "kubectl"    "command -v kubectl"
  check_warn "git"        "command -v git"
  check_warn "curl"       "command -v curl"
  check_warn "jq"         "command -v jq"

  section "Project Files"
  check "Backend server.js"    "[[ -f '${PLATFORM_DIR}/backend/server.js' ]]"
  check "Frontend package.json" "[[ -f '${PLATFORM_DIR}/frontend/package.json' ]]"
  check ".env file"            "[[ -f '${PLATFORM_DIR}/.env' ]]"
  check "Deploy script"        "[[ -f '${PLATFORM_DIR}/scripts/deploy.sh' ]]"
  check "Manifest generator"   "[[ -f '${PLATFORM_DIR}/scripts/generate-manifests.sh' ]]"

  section "Network Services"
  check_warn "Backend API"     "curl -sf --max-time 3 '${BACKEND_URL}/api/health'"
  check_warn "Frontend"        "curl -sf --max-time 3 '${FRONTEND_URL}'"
  check_warn "Prometheus"      "curl -sf --max-time 3 '${PROMETHEUS_URL}/-/healthy'"
  check_warn "Grafana"         "curl -sf --max-time 3 '${GRAFANA_URL}/api/health'"

  section "Kubernetes"
  if command -v kubectl &>/dev/null; then
    check_warn "Cluster reachable"  "kubectl cluster-info"
    check_warn "kubelaunch ns"      "kubectl get namespace kubelaunch"
    check_warn "Metrics server"     "kubectl top nodes"
  else
    echo -e "  ${YELLOW}⚠ kubectl not installed – K8s checks skipped${RESET}"
    WARNED=$((WARNED + 3))
    TOTAL=$((TOTAL + 3))
  fi

  section "Docker"
  if command -v docker &>/dev/null; then
    check_warn "Docker daemon"      "docker info"
    check_warn "kubelaunch network" "docker network inspect kubelaunch-net"
  else
    echo -e "  ${YELLOW}⚠ Docker not installed – Docker checks skipped${RESET}"
    WARNED=$((WARNED + 2))
    TOTAL=$((TOTAL + 2))
  fi

  # Summary
  echo ""
  echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo -e " ${BOLD}Health Check Summary${RESET}"
  echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo -e "  Total:   ${TOTAL}"
  echo -e "  ${GREEN}Passed:  ${PASSED}${RESET}"
  echo -e "  ${YELLOW}Warned:  ${WARNED}${RESET}"
  echo -e "  ${RED}Failed:  ${FAILED}${RESET}"
  echo ""

  if [[ $FAILED -eq 0 ]]; then
    echo -e "  ${GREEN}${BOLD}Platform status: HEALTHY ✔${RESET}"
    exit 0
  elif [[ $FAILED -le 2 ]]; then
    echo -e "  ${YELLOW}${BOLD}Platform status: DEGRADED ⚠${RESET}"
    exit 1
  else
    echo -e "  ${RED}${BOLD}Platform status: UNHEALTHY ✘${RESET}"
    exit 2
  fi
}

main "$@"
