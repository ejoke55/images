# Endless Travel Plans - Staging Infrastructure

Enterprise-grade staging environment for [test.endlesstravelplans.com](https://test.endlesstravelplans.com)

## Quick Start

### Prerequisites

- Docker & Docker Compose
- SSH key (`~/.ssh/endlesstravel_staging`)
- Access to server: `64.225.59.30`

### Deploy

```bash
# SSH to server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# Navigate to deployment
cd /opt/endlesstravel/current

# Run deployment
./scripts/deploy.sh deploy
```

### Access

| Service | URL |
|---------|-----|
| Application | https://test.endlesstravelplans.com |
| Grafana | https://test.endlesstravelplans.com/grafana |
| Health Check | https://test.endlesstravelplans.com/api/health |

## Repository Structure

```
.
├── .github/workflows/    # CI/CD pipelines
├── config/
│   ├── nginx/            # Nginx configuration
│   ├── ssl/              # SSL parameters
│   └── monitoring/       # Prometheus, Grafana, Loki configs
├── docker/               # Docker configurations
├── docs/                 # Documentation
├── environments/         # Environment templates
├── images-selected/      # Static travel images
├── scripts/              # Deployment & utility scripts
└── tests/                # Test suites
```

## Key Features

- **Zero-Downtime Deployments** - Rolling updates with automatic rollback
- **Enterprise Security** - SSL/TLS, security headers, rate limiting, Fail2ban
- **Full Observability** - Prometheus metrics, Grafana dashboards, Loki logs
- **Automated CI/CD** - GitHub Actions with quality gates and security scanning
- **Disaster Recovery** - Automated backups, instant rollback capability

## Documentation

- [Deployment Guide](docs/STAGING-DEPLOYMENT.md) - Complete deployment instructions
- [Architecture](docs/ARCHITECTURE.md) - System architecture overview

## Commands

```bash
# Deploy
./scripts/deploy.sh deploy

# Rollback
./scripts/deploy.sh rollback

# Health Check
./scripts/health-check.sh

# Smoke Tests
./tests/smoke-tests.sh

# Backup
./scripts/backup.sh full
```

## Server Details

- **IP**: 64.225.59.30
- **Domain**: test.endlesstravelplans.com
- **SSH**: `ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30`

## License

Proprietary - Endless Travel Plans

---

*Infrastructure initialized December 2024*
