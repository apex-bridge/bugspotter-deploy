# BugSpotter Self-Hosted

Deploy BugSpotter on your own infrastructure with Docker Compose.

## Prerequisites

- **Docker** 20.10+ with Docker Compose v2
- **Linux server** (Ubuntu 22.04+ recommended)
- **Hardware**: 2 CPU / 4 GB RAM minimum (without AI), 4 CPU / 16 GB RAM (with AI/Ollama)
- **Disk**: 20 GB free space

## Quick Start

```bash
git clone https://github.com/apex-bridge/bugspotter-deploy
cd bugspotter-deploy
bash install.sh
```

The install script will:
1. Check prerequisites
2. Generate secure secrets (passwords, JWT, encryption keys)
3. Pull Docker images
4. Start all services
5. Print access URLs when ready

## Services

| Service | Description | Port |
|---------|-------------|------|
| Admin Panel | Web UI | 80 |
| API | Backend REST API | 3000 |
| Worker | Background job processor | (internal) |
| PostgreSQL | Database | (internal) |
| Redis | Job queues & cache | (internal) |
| MinIO | S3-compatible storage | (internal) |

## Configuration

Edit `.env` to customize your deployment. Key settings:

| Variable | Description | Default |
|----------|-------------|---------|
| `ADMIN_PORT` | Admin panel port | 80 |
| `API_PORT` | API port | 3000 |
| `CORS_ORIGINS` | Allowed origins (your domain) | http://localhost |
| `FRONTEND_URL` | Admin panel URL (for emails) | http://localhost |
| `SMTP_HOST` | Email server | (disabled) |

## Enable AI Features

BugSpotter includes optional AI-powered bug triage, duplicate detection, and fix suggestions using a local Ollama LLM.

```bash
# Start with AI services
docker compose --profile intelligence up -d

# The first start downloads the LLM model (~4.7 GB) — this may take several minutes.
# Then enable intelligence in .env:
#   INTELLIGENCE_ENABLED=true
# And restart:
docker compose up -d
```

**Requirements**: 4 CPU / 16 GB RAM minimum for AI features.

## Upgrading

```bash
docker compose pull
docker compose up -d
```

## Backup

```bash
# Database
docker compose exec postgres pg_dump -U bugspotter bugspotter > backup.sql

# All volumes (stop services first for consistency)
docker compose down
docker run --rm -v bugspotter-deploy_postgres_data:/data -v $(pwd):/backup alpine \
  tar czf /backup/postgres_data.tar.gz -C /data .
docker run --rm -v bugspotter-deploy_minio_data:/data -v $(pwd):/backup alpine \
  tar czf /backup/minio_data.tar.gz -C /data .
docker compose up -d
```

## Troubleshooting

**Services won't start:**
```bash
docker compose logs api        # Check API logs
docker compose logs postgres   # Check database logs
docker compose ps              # Service status
```

**Port already in use:**
Edit `API_PORT` or `ADMIN_PORT` in `.env`.

**Secrets not generated:**
Delete `.env` and re-run `bash install.sh`.

**Reset everything:**
```bash
docker compose down -v   # WARNING: deletes all data
bash install.sh
```

## Security Notes

- Only the API and Admin ports are exposed to the host. Database, Redis, and MinIO communicate only on the internal Docker network.
- Place a reverse proxy (nginx, Caddy, Traefik) in front for TLS termination.
- Change default ports and restrict access with a firewall in production.

## License

BugSpotter SDK is MIT licensed. The backend is Fair Source licensed, transitioning to Apache 2.0 after 2 years.
