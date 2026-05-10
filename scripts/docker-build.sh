#!/usr/bin/env bash
# =============================================================================
# KubeLaunch – Docker Build & Push Script
# Usage: ./scripts/docker-build.sh --app APP --image IMAGE --tag TAG
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
PLATFORM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="${PLATFORM_DIR}/logs/docker-build.log"

APP_NAME=""; IMAGE_NAME=""; TAG="latest"
DOCKERFILE="${PLATFORM_DIR}/docker/Dockerfile.backend"
BUILD_CONTEXT="."
PUSH=false; NO_CACHE=false

log()   { echo -e "${GREEN}[DOCKER] ✔  $*${RESET}" | tee -a "$LOG_FILE"; }
info()  { echo -e "${BLUE}[DOCKER] ℹ  $*${RESET}" | tee -a "$LOG_FILE"; }
warn()  { echo -e "${YELLOW}[DOCKER] ⚠  $*${RESET}" | tee -a "$LOG_FILE"; }
error() { echo -e "${RED}[DOCKER] ✘  $*${RESET}" | tee -a "$LOG_FILE"; }
step()  { echo -e "\n${CYAN}${BOLD}━━━ $* ━━━${RESET}\n" | tee -a "$LOG_FILE"; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --app)       APP_NAME="$2";      shift 2 ;;
      --image)     IMAGE_NAME="$2";    shift 2 ;;
      --tag)       TAG="$2";           shift 2 ;;
      --dockerfile) DOCKERFILE="$2";  shift 2 ;;
      --context)   BUILD_CONTEXT="$2"; shift 2 ;;
      --push)      PUSH=true;          shift ;;
      --no-cache)  NO_CACHE=true;      shift ;;
      *) error "Unknown: $1"; exit 1 ;;
    esac
  done
  [[ -z "$IMAGE_NAME" ]] && { error "--image required"; exit 1; }
}

docker_login() {
  step "Docker Hub Login"
  if [[ -n "${DOCKERHUB_USERNAME:-}" && -n "${DOCKERHUB_TOKEN:-}" ]]; then
    echo "$DOCKERHUB_TOKEN" | docker login -u "$DOCKERHUB_USERNAME" --password-stdin 2>>"$LOG_FILE" \
      && log "Docker Hub login successful" \
      || { error "Docker Hub login failed"; exit 1; }
  else
    warn "DOCKERHUB_USERNAME / DOCKERHUB_TOKEN not set – skipping login"
  fi
}

build_image() {
  step "Building Docker Image"
  local full_image="${IMAGE_NAME}:${TAG}"
  local flags=(-t "$full_image" -f "$DOCKERFILE")
  [[ "$NO_CACHE" == "true" ]] && flags+=(--no-cache)
  flags+=(--label "kubelaunch.app=${APP_NAME:-$IMAGE_NAME}")
  flags+=(--label "kubelaunch.built=$(date -u +%Y-%m-%dT%H:%M:%SZ)")
  flags+=("$BUILD_CONTEXT")

  info "Image: $full_image"
  info "Dockerfile: $DOCKERFILE"
  info "Build context: $BUILD_CONTEXT"

  if command -v docker &>/dev/null; then
    docker build "${flags[@]}" 2>&1 | tee -a "$LOG_FILE"
    log "Image built: $full_image"

    # Also tag as latest
    if [[ "$TAG" != "latest" ]]; then
      docker tag "$full_image" "${IMAGE_NAME}:latest"
      log "Tagged as: ${IMAGE_NAME}:latest"
    fi
  else
    warn "Docker not available – simulating build"
    info "Would run: docker build ${flags[*]}"
    sleep 2
    log "Demo: Image '${full_image}' built successfully"
  fi
}

push_image() {
  [[ "$PUSH" != "true" ]] && return 0
  step "Pushing Image to Registry"
  local full_image="${IMAGE_NAME}:${TAG}"

  if command -v docker &>/dev/null; then
    docker_login
    docker push "$full_image" 2>&1 | tee -a "$LOG_FILE"
    [[ "$TAG" != "latest" ]] && docker push "${IMAGE_NAME}:latest" 2>&1 | tee -a "$LOG_FILE"
    log "Image pushed: $full_image"
  else
    warn "Docker not available – simulating push"
    log "Demo: Image '${full_image}' pushed to registry"
  fi
}

scan_image() {
  step "Security Scan (optional)"
  if command -v trivy &>/dev/null; then
    info "Running Trivy vulnerability scan..."
    trivy image "${IMAGE_NAME}:${TAG}" --severity HIGH,CRITICAL 2>&1 | tee -a "$LOG_FILE"
  else
    warn "Trivy not installed – skipping security scan"
    info "Install: https://aquasecurity.github.io/trivy"
  fi
}

main() {
  mkdir -p "${PLATFORM_DIR}/logs"
  echo "[$(date)] Docker build started" >> "$LOG_FILE"
  parse_args "$@"

  # Load .env
  [[ -f "${PLATFORM_DIR}/.env" ]] && source "${PLATFORM_DIR}/.env" 2>/dev/null || true

  build_image
  scan_image
  push_image

  echo ""
  echo -e "${GREEN}${BOLD}Docker Build Complete! 🐳${RESET}"
  echo -e "  Image: ${CYAN}${IMAGE_NAME}:${TAG}${RESET}"
  [[ "$PUSH" == "true" ]] && echo -e "  Pushed: ${GREEN}✔${RESET}" || echo -e "  Push:   Not requested (use --push)"
  echo ""
}

main "$@"
