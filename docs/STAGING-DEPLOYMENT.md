# Endless Travel Plans - Staging Deployment Guide

## Overview

This document provides comprehensive instructions for deploying and managing the staging environment for Endless Travel Plans.

- **Staging URL**: https://test.endlesstravelplans.com
- **Server IP**: 64.225.59.30
- **SSH Access**: `ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30`

---

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [Initial Server Setup](#initial-server-setup)
3. [Deployment Process](#deployment-process)
4. [Configuration](#configuration)
5. [Monitoring & Logging](#monitoring--logging)
6. [Backup & Recovery](#backup--recovery)
7. [Troubleshooting](#troubleshooting)
8. [Security](#security)

---

## Prerequisites

### Local Requirements

- Docker & Docker Compose
- Git
- SSH access to staging server
- Node.js 20+ (for local development)
- pnpm package manager

### Server Requirements

- Ubuntu 22.04 LTS or later
- 4GB RAM minimum (8GB recommended)
- 50GB SSD storage
- Docker & Docker Compose
- Let's Encrypt SSL certificate

---

## Initial Server Setup

### 1. First-Time Server Configuration

Run the setup script on the server:

```bash
# From local machine
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 'bash -s' < scripts/setup-server.sh
```

This script will:
- Update system packages
- Install Docker and Docker Compose
- Configure firewall (UFW)
- Setup Fail2ban for security
- Create deploy user
- Install Certbot for SSL
- Configure log rotation
- Install monitoring agents

### 2. SSL Certificate Setup

Ensure your domain is pointed to the server IP, then:

```bash
certbot certonly --standalone -d test.endlesstravelplans.com --email admin@endlesstravelplans.com --agree-tos
```

### 3. Environment Configuration

```bash
# On the server
cd /opt/endlesstravel/current/environments

# Copy template and configure
cp .env.staging.template .env.staging

# Edit with your actual values
nano .env.staging
```

**Critical values to configure:**
- `POSTGRES_PASSWORD` - Generate strong password
- `JWT_SECRET` - Generate with: `openssl rand -base64 64`
- `SESSION_SECRET` - Generate with: `openssl rand -base64 64`
- `GRAFANA_PASSWORD` - For monitoring dashboard

---

## Deployment Process

### Automated Deployment (CI/CD)

Deployments are automatically triggered when:
- Code is pushed to the `staging` branch
- A PR is merged to `staging`
- Manual workflow dispatch from GitHub Actions

### Manual Deployment

```bash
# SSH to server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# Navigate to deployment directory
cd /opt/endlesstravel/current

# Run deployment script
./scripts/deploy.sh deploy
```

### Deployment Commands

```bash
# Full deployment with backup
./scripts/deploy.sh deploy

# Rollback to previous version
./scripts/deploy.sh rollback

# Check deployment status
./scripts/deploy.sh status

# Create backup only
./scripts/deploy.sh backup

# Run health check
./scripts/deploy.sh health
```

---

## Configuration

### Directory Structure

```
/opt/endlesstravel/
├── current/              # Current deployment
│   ├── docker/           # Docker configurations
│   ├── config/           # Application configs
│   │   ├── nginx/        # Nginx configuration
│   │   ├── ssl/          # SSL parameters
│   │   └── monitoring/   # Prometheus, Grafana, Loki
│   ├── scripts/          # Deployment & utility scripts
│   ├── environments/     # Environment files
│   └── images-selected/  # Static images
├── backups/              # Deployment backups
└── logs/                 # Application logs
```

### Environment Variables

Key environment variables are documented in `environments/.env.staging.template`.

**Never commit `.env.staging` to version control!**

### Nginx Configuration

The main Nginx configuration is at `config/nginx/nginx.staging.conf`. Key features:
- SSL/TLS termination
- Rate limiting
- Security headers
- Gzip compression
- Reverse proxy to application

---

## Monitoring & Logging

### Access Monitoring Dashboards

- **Grafana**: https://test.endlesstravelplans.com/grafana
  - Username: `admin`
  - Password: Set in `.env.staging`

- **Prometheus**: http://64.225.59.30:9090 (internal only)

### View Logs

```bash
# Application logs
docker logs -f endlesstravel-staging-app

# Nginx logs
docker logs -f endlesstravel-staging-nginx

# All services
docker compose -f docker/docker-compose.staging.yml logs -f

# Specific service with tail
docker compose -f docker/docker-compose.staging.yml logs -f --tail=100 app
```

### Log Aggregation

Logs are collected by Promtail and stored in Loki. Query logs in Grafana using LogQL.

### Alerts

Prometheus alerting rules are configured in `config/monitoring/alerts.yml`. Current alerts include:
- Application down
- High error rate
- High latency
- Database connection issues
- SSL certificate expiration
- Disk space warnings

---

## Backup & Recovery

### Automated Backups

Backups run daily at 2 AM UTC via cron:

```bash
0 2 * * * /opt/endlesstravel/current/scripts/backup.sh full
```

### Manual Backup

```bash
# Full backup (database + redis + files)
./scripts/backup.sh full

# Database only
./scripts/backup.sh database

# Cleanup old backups
./scripts/backup.sh cleanup
```

### Recovery

```bash
# List available backups
ls -la /opt/endlesstravel/backups/

# Restore database
gunzip -c /opt/endlesstravel/backups/db-TIMESTAMP.sql.gz | \
  docker exec -i endlesstravel-staging-postgres psql -U endlesstravel endlesstravel_staging
```

---

## Troubleshooting

### Common Issues

#### Application Not Starting

```bash
# Check container logs
docker logs endlesstravel-staging-app

# Check container status
docker compose -f docker/docker-compose.staging.yml ps

# Restart all services
docker compose -f docker/docker-compose.staging.yml restart
```

#### Database Connection Issues

```bash
# Check PostgreSQL status
docker exec endlesstravel-staging-postgres pg_isready

# Check connections
docker exec endlesstravel-staging-postgres psql -U endlesstravel -c "SELECT count(*) FROM pg_stat_activity;"
```

#### SSL Certificate Issues

```bash
# Check certificate expiry
openssl s_client -servername test.endlesstravelplans.com -connect test.endlesstravelplans.com:443 2>/dev/null | openssl x509 -noout -dates

# Renew certificate
certbot renew --force-renewal

# Reload nginx
docker exec endlesstravel-staging-nginx nginx -s reload
```

#### High Memory Usage

```bash
# Check memory by container
docker stats --no-stream

# Clear Redis cache
docker exec endlesstravel-staging-redis redis-cli FLUSHDB

# Restart specific container
docker compose -f docker/docker-compose.staging.yml restart app
```

### Health Check Script

Run comprehensive health checks:

```bash
./scripts/health-check.sh
```

### Smoke Tests

Run smoke tests after deployment:

```bash
./tests/smoke-tests.sh
```

---

## Security

### SSH Access

- SSH key authentication required (password disabled)
- Key location: `~/.ssh/endlesstravel_staging`
- Root and deploy user access available

### Firewall Rules

```bash
# Check firewall status
ufw status

# Current allowed ports:
# - 22 (SSH)
# - 80 (HTTP - redirects to HTTPS)
# - 443 (HTTPS)
```

### Security Headers

The following security headers are configured in Nginx:
- `X-Frame-Options: SAMEORIGIN`
- `X-Content-Type-Options: nosniff`
- `X-XSS-Protection: 1; mode=block`
- `Referrer-Policy: strict-origin-when-cross-origin`
- `Content-Security-Policy` (customized)
- `Strict-Transport-Security` (HSTS)

### Fail2ban

Fail2ban is configured to protect against:
- SSH brute force attacks
- HTTP authentication attacks
- Rate limit violations

```bash
# Check banned IPs
fail2ban-client status sshd
```

---

## Quick Reference

### SSH Access
```bash
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30
```

### Deploy
```bash
./scripts/deploy.sh deploy
```

### Rollback
```bash
./scripts/deploy.sh rollback
```

### View Logs
```bash
docker compose -f docker/docker-compose.staging.yml logs -f app
```

### Health Check
```bash
./scripts/health-check.sh
```

### Backup
```bash
./scripts/backup.sh full
```

---

## Support

For issues or questions:
1. Check the troubleshooting section above
2. Review application logs
3. Check monitoring dashboards
4. Contact the development team

---

*Last updated: December 2024*
