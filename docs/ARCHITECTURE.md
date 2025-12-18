# Endless Travel Plans - Architecture Overview

## System Architecture

```
                                    ┌──────────────────────────────────────────────────────────┐
                                    │                    Internet                               │
                                    └─────────────────────────┬────────────────────────────────┘
                                                              │
                                                              ▼
                                    ┌──────────────────────────────────────────────────────────┐
                                    │              Cloudflare (Optional CDN/WAF)               │
                                    └─────────────────────────┬────────────────────────────────┘
                                                              │
                                                              ▼
┌─────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│                                    Staging Server: 64.225.59.30                                         │
│                                    Domain: test.endlesstravelplans.com                                   │
│  ┌───────────────────────────────────────────────────────────────────────────────────────────────────┐  │
│  │                                         Docker Network                                              │  │
│  │                                                                                                     │  │
│  │   ┌─────────────┐      ┌─────────────┐      ┌─────────────┐      ┌─────────────┐                  │  │
│  │   │    Nginx    │      │  Next.js    │      │  PostgreSQL │      │    Redis    │                  │  │
│  │   │   :80/:443  │─────▶│   App:3000  │─────▶│    :5432    │      │    :6379    │                  │  │
│  │   │  (Reverse   │      │             │      │             │      │   (Cache)   │                  │  │
│  │   │   Proxy)    │      │             │─────────────────────────▶│             │                  │  │
│  │   └─────────────┘      └─────────────┘      └─────────────┘      └─────────────┘                  │  │
│  │         │                     │                    │                    │                          │  │
│  │         │                     │                    │                    │                          │  │
│  │         ▼                     ▼                    ▼                    ▼                          │  │
│  │   ┌─────────────┐      ┌─────────────┐      ┌─────────────┐      ┌─────────────┐                  │  │
│  │   │   Certbot   │      │  Promtail   │      │ Prometheus  │      │    Loki     │                  │  │
│  │   │ (SSL Certs) │      │(Log Collect)│─────▶│  (Metrics)  │      │   (Logs)    │◀─────────────────│  │
│  │   └─────────────┘      └─────────────┘      └─────────────┘      └─────────────┘                  │  │
│  │                                                    │                    │                          │  │
│  │                                                    ▼                    │                          │  │
│  │                                             ┌─────────────┐             │                          │  │
│  │                                             │   Grafana   │◀────────────┘                          │  │
│  │                                             │ (Dashboard) │                                        │  │
│  │                                             │    :3001    │                                        │  │
│  │                                             └─────────────┘                                        │  │
│  │                                                                                                     │  │
│  └───────────────────────────────────────────────────────────────────────────────────────────────────┘  │
│                                                                                                          │
│   ┌──────────────┐   ┌──────────────┐   ┌──────────────┐   ┌──────────────┐                            │
│   │  UFW         │   │  Fail2ban    │   │  Node        │   │  Log         │                            │
│   │  Firewall    │   │  Security    │   │  Exporter    │   │  Rotation    │                            │
│   └──────────────┘   └──────────────┘   └──────────────┘   └──────────────┘                            │
└─────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

## Component Details

### Application Layer

| Component | Technology | Purpose |
|-----------|------------|---------|
| Web Server | Nginx | Reverse proxy, SSL termination, static assets, rate limiting |
| Application | Next.js | Server-side rendering, API routes, React frontend |
| Database | PostgreSQL 16 | Primary data store |
| Cache | Redis 7 | Session storage, caching, rate limiting |

### Monitoring Stack

| Component | Technology | Purpose |
|-----------|------------|---------|
| Metrics | Prometheus | Time-series metrics collection |
| Visualization | Grafana | Dashboards and alerting UI |
| Logs | Loki + Promtail | Log aggregation and querying |
| Alerting | Prometheus Alertmanager | Alert routing and notifications |

### Security Layer

| Component | Purpose |
|-----------|---------|
| UFW | Host firewall |
| Fail2ban | Brute force protection |
| Let's Encrypt | SSL/TLS certificates |
| Security Headers | XSS, clickjacking protection |

## Data Flow

### Request Flow

```
1. User Request
   └─▶ DNS Resolution (test.endlesstravelplans.com)
       └─▶ Nginx (Port 443)
           ├─▶ Static Assets (images, CSS, JS)
           └─▶ Next.js Application
               ├─▶ Redis Cache (check cache)
               └─▶ PostgreSQL (database queries)
```

### Deployment Flow

```
1. Git Push to staging branch
   └─▶ GitHub Actions Trigger
       ├─▶ Code Quality Checks (lint, type-check)
       ├─▶ Security Scanning (Trivy, GitLeaks)
       ├─▶ Unit & Integration Tests
       ├─▶ E2E Tests (Playwright)
       └─▶ Build Docker Image
           └─▶ Deploy to Staging Server
               ├─▶ Pull new images
               ├─▶ Zero-downtime deployment
               ├─▶ Health check verification
               └─▶ Notification (Slack)
```

## Network Topology

### Ports

| Port | Service | Access |
|------|---------|--------|
| 22 | SSH | Public (key-only) |
| 80 | HTTP | Public (redirects to 443) |
| 443 | HTTPS | Public |
| 3000 | Next.js | Internal (container network) |
| 5432 | PostgreSQL | Internal |
| 6379 | Redis | Internal |
| 9090 | Prometheus | Internal |
| 3100 | Loki | Internal |
| 3001 | Grafana | Via Nginx (/grafana) |

### Docker Network

All services communicate over a dedicated Docker bridge network (`staging-network`), providing:
- Service discovery via container names
- Network isolation from host
- Internal DNS resolution

## Scaling Considerations

### Horizontal Scaling

The architecture supports horizontal scaling through:

1. **Application**: Multiple app containers behind Nginx load balancer
2. **Database**: Read replicas for PostgreSQL
3. **Cache**: Redis cluster mode

### Current Limits

| Resource | Staging Limit |
|----------|---------------|
| App CPU | 2 cores |
| App Memory | 2GB |
| Database CPU | 1 core |
| Database Memory | 1GB |
| Redis Memory | 512MB |

## Disaster Recovery

### Backup Strategy

- **Database**: Daily automated backups, 7-day retention
- **Application**: Versioned deployments, instant rollback
- **Configuration**: Git-versioned, infrastructure as code

### Recovery Time Objectives

| Scenario | RTO | RPO |
|----------|-----|-----|
| Application failure | < 5 min | 0 |
| Database corruption | < 30 min | < 24 hours |
| Complete server loss | < 2 hours | < 24 hours |

## Technology Stack Summary

```yaml
Frontend:
  - React
  - Next.js
  - TypeScript

Backend:
  - Next.js API Routes
  - Node.js 20

Database:
  - PostgreSQL 16
  - Redis 7

Infrastructure:
  - Docker
  - Docker Compose
  - Nginx

CI/CD:
  - GitHub Actions

Monitoring:
  - Prometheus
  - Grafana
  - Loki

Security:
  - Let's Encrypt
  - Fail2ban
  - UFW
```

---

*Last updated: December 2024*
