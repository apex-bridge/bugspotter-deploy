#!/usr/bin/env bash
# =============================================================================
# BugSpotter Self-Hosted — Install Script
# =============================================================================
# Usage: bash install.sh
# Idempotent: safe to run multiple times
# =============================================================================

set -euo pipefail

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

info()  { echo -e "${BOLD}[INFO]${NC} $1"; }
ok()    { echo -e "${GREEN}[OK]${NC} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# ---------------------------------------------------------------------------
# Prerequisites
# ---------------------------------------------------------------------------
info "Checking prerequisites..."

command -v docker >/dev/null 2>&1 || error "Docker is not installed. See https://docs.docker.com/engine/install/"
docker compose version >/dev/null 2>&1 || error "Docker Compose v2 is required. See https://docs.docker.com/compose/install/"
command -v openssl >/dev/null 2>&1 || error "openssl is required for secret generation."

ok "Docker $(docker --version | grep -oP '\d+\.\d+\.\d+')"
ok "Docker Compose $(docker compose version --short)"

# ---------------------------------------------------------------------------
# Environment file
# ---------------------------------------------------------------------------
if [ ! -f .env ]; then
  info "Creating .env from .env.example..."
  cp .env.example .env
  ok ".env created"
else
  ok ".env already exists"
fi

# ---------------------------------------------------------------------------
# Secret generation
# ---------------------------------------------------------------------------
generate_secret() {
  openssl rand -base64 32 | tr -d '/+=' | head -c 32
}

replace_changeme() {
  local key="$1"
  local value="$2"
  if grep -q "^${key}=CHANGEME" .env; then
    sed -i "s|^${key}=CHANGEME|${key}=${value}|" .env
    ok "Generated ${key}"
  fi
}

if grep -q "CHANGEME" .env; then
  info "Generating secure secrets..."

  POSTGRES_PW=$(generate_secret)
  REDIS_PW=$(generate_secret)
  MINIO_ROOT_PW=$(generate_secret)
  MINIO_APP_PW=$(generate_secret)
  JWT=$(generate_secret)
  ENC_KEY=$(generate_secret)
  INTEL_DB_PW=$(generate_secret)

  replace_changeme "POSTGRES_PASSWORD" "$POSTGRES_PW"
  replace_changeme "REDIS_PASSWORD" "$REDIS_PW"
  replace_changeme "MINIO_ROOT_PASSWORD" "$MINIO_ROOT_PW"
  replace_changeme "MINIO_APP_SECRET_KEY" "$MINIO_APP_PW"
  replace_changeme "S3_SECRET_KEY" "$MINIO_APP_PW"
  replace_changeme "JWT_SECRET" "$JWT"
  replace_changeme "ENCRYPTION_KEY" "$ENC_KEY"
  replace_changeme "INTELLIGENCE_DB_PASSWORD" "$INTEL_DB_PW"

  ok "All secrets generated"
else
  ok "Secrets already configured"
fi

# ---------------------------------------------------------------------------
# Domain configuration
# ---------------------------------------------------------------------------
CURRENT_CORS=$(grep "^CORS_ORIGINS=" .env | cut -d= -f2-)
if [ "$CURRENT_CORS" = "http://localhost" ]; then
  echo ""
  ADMIN_PORT=$(grep "^ADMIN_PORT=" .env | cut -d= -f2-)
  info "Configure your domain (press Enter to keep defaults for local testing)"
  read -rp "  Admin panel URL [http://localhost:${ADMIN_PORT}]: " DOMAIN
  if [ -n "$DOMAIN" ]; then
    sed -i "s|^CORS_ORIGINS=.*|CORS_ORIGINS=${DOMAIN}|" .env
    sed -i "s|^FRONTEND_URL=.*|FRONTEND_URL=${DOMAIN}|" .env
    ok "Domain set to ${DOMAIN}"
  else
    ok "Using localhost (configure CORS_ORIGINS and FRONTEND_URL in .env for production)"
  fi
fi

# ---------------------------------------------------------------------------
# Pull images
# ---------------------------------------------------------------------------
info "Pulling Docker images..."
docker compose pull
ok "Images pulled"

# ---------------------------------------------------------------------------
# Start services
# ---------------------------------------------------------------------------
info "Starting BugSpotter..."
docker compose up -d
ok "Services starting"

# ---------------------------------------------------------------------------
# Wait for health
# ---------------------------------------------------------------------------
info "Waiting for services to become healthy..."
TIMEOUT=120
ELAPSED=0
while [ $ELAPSED -lt $TIMEOUT ]; do
  if docker compose exec -T api curl -sf http://127.0.0.1:3000/ready >/dev/null 2>&1; then
    break
  fi
  sleep 5
  ELAPSED=$((ELAPSED + 5))
  printf "  Waiting... %ds / %ds\r" "$ELAPSED" "$TIMEOUT"
done
echo ""

if [ $ELAPSED -ge $TIMEOUT ]; then
  warn "API did not become healthy within ${TIMEOUT}s"
  warn "Check logs: docker compose logs api"
  docker compose ps
  exit 1
fi

ok "BugSpotter is running!"

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
API_PORT=$(grep "^API_PORT=" .env | cut -d= -f2-)
ADMIN_PORT=$(grep "^ADMIN_PORT=" .env | cut -d= -f2-)
HOST_IP=$(hostname -I 2>/dev/null | awk '{print $1}' || echo "localhost")

echo ""
echo -e "${BOLD}=============================================${NC}"
echo -e "${BOLD}  BugSpotter is ready!${NC}"
echo -e "${BOLD}=============================================${NC}"
echo ""
echo -e "  Admin Panel:  ${GREEN}http://${HOST_IP}:${ADMIN_PORT}${NC}"
echo -e "  API:          ${GREEN}http://${HOST_IP}:${API_PORT}${NC}"
echo ""
echo -e "  ${BOLD}Next steps:${NC}"
echo "  1. Open the Admin Panel and create your first account"
echo "  2. Set CORS_ORIGINS and FRONTEND_URL in .env to your real domain"
echo "  3. Configure SMTP for email notifications (optional)"
echo "  4. Enable AI: docker compose --profile intelligence up -d"
echo ""
echo -e "  ${BOLD}Useful commands:${NC}"
echo "  docker compose logs -f          # Follow logs"
echo "  docker compose ps               # Service status"
echo "  docker compose down             # Stop all"
echo "  docker compose pull && docker compose up -d  # Upgrade"
echo ""
