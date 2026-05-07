#!/bin/bash
# ═══════════════════════════════════════════════════════════
#  EV Grid Intelligence — Deploy Script
#  Usage:
#    ./deploy.sh           — full deploy (build + start)
#    ./deploy.sh stop      — stop all containers
#    ./deploy.sh restart   — restart without rebuild
#    ./deploy.sh logs      — tail logs
#    ./deploy.sh ssl       — generate self-signed SSL (dev only)
# ═══════════════════════════════════════════════════════════

set -euo pipefail

COMPOSE="docker compose"
PROJECT="ev-grid"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; NC='\033[0m'; BOLD='\033[1m'

info()    { echo -e "${BLUE}[INFO]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

banner() {
echo -e "${BOLD}${BLUE}"
cat << 'EOF'
  ╔══════════════════════════════════════════╗
  ║   ⚡  EV Grid Intelligence · BESCOM     ║
  ║      Docker Deploy Script v1.0           ║
  ╚══════════════════════════════════════════╝
EOF
echo -e "${NC}"
}

# ── Check prerequisites ────────────────────────────────────
check_deps() {
    info "Checking dependencies..."
    command -v docker  >/dev/null 2>&1 || error "Docker not installed. Get it at https://docs.docker.com/get-docker/"
    docker compose version >/dev/null 2>&1 || error "Docker Compose v2 not found. Update Docker Desktop or install the plugin."
    success "Docker $(docker --version | cut -d' ' -f3 | tr -d ',')"
    success "Docker Compose $(docker compose version --short)"
}

# ── Generate self-signed SSL (dev/staging) ─────────────────
generate_ssl() {
    info "Generating self-signed SSL certificate (DEV ONLY)..."
    mkdir -p ssl
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout ssl/privkey.pem \
        -out ssl/fullchain.pem \
        -subj "/C=IN/ST=Karnataka/L=Bengaluru/O=BESCOM/CN=ev-grid.local" \
        2>/dev/null
    success "SSL certs written to ./ssl/"
    warn "These are self-signed — browsers will show a warning."
    warn "For production, use Let's Encrypt: https://certbot.eff.org/"
}

# ── Required files check ───────────────────────────────────
check_files() {
    info "Checking required source files..."
    local missing=0
    for f in ev_api.py ev_dashboard.py requirements.txt Dockerfile.api Dockerfile.dashboard nginx.conf; do
        if [[ ! -f "$f" ]]; then
            warn "Missing: $f"
            missing=$((missing+1))
        else
            success "Found: $f"
        fi
    done
    [[ $missing -gt 0 ]] && error "$missing file(s) missing. Put all files in the same directory."
}

# ── Build images ───────────────────────────────────────────
build() {
    info "Building Docker images (this takes 3–5 min on first run)..."
    $COMPOSE -p "$PROJECT" build --parallel
    success "Images built."
}

# ── Start services ─────────────────────────────────────────
start() {
    info "Starting services..."
    $COMPOSE -p "$PROJECT" up -d
    info "Waiting for health checks..."
    sleep 5

    local retries=0
    until curl -sf http://localhost/health >/dev/null 2>&1 || [[ $retries -ge 20 ]]; do
        sleep 3; retries=$((retries+1))
        echo -n "."
    done
    echo

    if curl -sf http://localhost/health >/dev/null 2>&1; then
        success "All services healthy!"
    else
        warn "Health check timed out — services may still be starting. Check: ./deploy.sh logs"
    fi
}

# ── Print URLs ─────────────────────────────────────────────
print_urls() {
    echo
    echo -e "${BOLD}  🚀 Deployment complete!${NC}"
    echo
    echo -e "  ${GREEN}Dashboard${NC}     →  http://localhost        (Streamlit UI)"
    echo -e "  ${GREEN}API docs${NC}      →  http://localhost/api/docs (Swagger)"
    echo -e "  ${GREEN}API health${NC}    →  http://localhost/health"
    echo
    echo -e "  ${YELLOW}Tip:${NC} Replace 'localhost' with your server IP / domain."
    echo
}

# ── Sub-commands ───────────────────────────────────────────
cmd="${1:-deploy}"

banner

case "$cmd" in

  deploy)
    check_deps
    check_files
    [[ ! -f ssl/fullchain.pem ]] && generate_ssl
    build
    start
    print_urls
    ;;

  stop)
    info "Stopping containers..."
    $COMPOSE -p "$PROJECT" down
    success "Stopped."
    ;;

  restart)
    info "Restarting without rebuild..."
    $COMPOSE -p "$PROJECT" restart
    success "Restarted."
    print_urls
    ;;

  logs)
    $COMPOSE -p "$PROJECT" logs -f --tail=100
    ;;

  ssl)
    generate_ssl
    ;;

  build)
    check_deps
    check_files
    build
    ;;

  status)
    $COMPOSE -p "$PROJECT" ps
    ;;

  *)
    echo "Usage: ./deploy.sh [deploy|stop|restart|logs|ssl|build|status]"
    exit 1
    ;;
esac
