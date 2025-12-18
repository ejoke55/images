# Maintenance Procedures

## Overview

This document outlines routine maintenance tasks required to keep the staging environment healthy, secure, and performant.

---

## Maintenance Schedule

### Daily (Automated)

| Task | Time | Automation |
|------|------|------------|
| Log rotation | 00:00 UTC | logrotate |
| Health checks | Every 30s | Prometheus |
| SSL validation | Every 12h | Certbot |

### Weekly (Manual Review)

| Task | Recommended Day | Duration |
|------|-----------------|----------|
| Review monitoring dashboards | Monday | 15 min |
| Check disk usage | Monday | 5 min |
| Review error logs | Wednesday | 15 min |
| Verify backups | Friday | 10 min |

### Monthly

| Task | Recommended Date | Duration |
|------|------------------|----------|
| Security updates | 1st week | 30 min |
| Docker image updates | 1st week | 30 min |
| Review and rotate secrets | Last week | 20 min |
| Performance review | Last week | 30 min |

### Quarterly

| Task | Duration |
|------|----------|
| SSL certificate review | 15 min |
| Full security audit | 2 hours |
| Disaster recovery test | 1 hour |
| Documentation review | 30 min |

---

## Daily Automated Tasks

### Health Check Verification

```bash
# Verify Prometheus is collecting health data
curl -s http://localhost:9090/api/v1/query?query=up | jq '.data.result[] | {job: .metric.job, status: .value[1]}'
```

### Log Rotation Status

```bash
# Check logrotate status
cat /var/lib/logrotate/status | grep endlesstravel
```

---

## Weekly Maintenance Tasks

### 1. Dashboard Review (Monday)

**Access Grafana:**
```
URL: https://test.endlesstravelplans.com/grafana
```

**Check for:**
- [ ] Error rate spikes
- [ ] Response time anomalies
- [ ] Resource utilization trends
- [ ] Failed health checks

### 2. Disk Usage Check (Monday)

```bash
# SSH to server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# Check overall disk usage
df -h

# Check Docker disk usage
docker system df

# If disk usage > 80%, clean up
docker system prune -a --volumes
```

### 3. Error Log Review (Wednesday)

```bash
# View recent application errors
docker logs --since 7d endlesstravel-staging-app 2>&1 | grep -i error | tail -100

# View nginx errors
docker logs --since 7d endlesstravel-staging-nginx 2>&1 | grep -i error | tail -50

# Or query in Grafana/Loki:
# {job="endlesstravel-app"} |= "error" | json | level="error"
```

### 4. Backup Verification (Friday)

```bash
# List recent backups
ls -lah /opt/endlesstravel/backups/

# Verify backup integrity
./scripts/backup.sh verify

# Check backup size trend
du -sh /opt/endlesstravel/backups/* | tail -5
```

---

## Monthly Maintenance Tasks

### 1. Security Updates (First Week)

```bash
# SSH to server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# Update system packages
apt update && apt upgrade -y

# Reboot if kernel updated
if [ -f /var/run/reboot-required ]; then
    echo "Reboot required"
    # Schedule during maintenance window
fi
```

### 2. Docker Image Updates (First Week)

```bash
# Check for newer base images
docker pull node:20-alpine
docker pull nginx:alpine
docker pull postgres:16-alpine
docker pull redis:7-alpine

# Rebuild application with updated base
cd /opt/endlesstravel/current
docker compose -f docker/docker-compose.staging.yml build --no-cache

# Redeploy
./scripts/deploy.sh deploy
```

### 3. Secret Rotation (Last Week)

**Rotate these secrets monthly or quarterly:**

```bash
# Generate new secrets
NEW_SESSION_SECRET=$(openssl rand -base64 64)
NEW_CSRF_SECRET=$(openssl rand -base64 32)

# Update in .env.staging
nano /opt/endlesstravel/current/environments/.env.staging

# Restart application
docker compose -f docker/docker-compose.staging.yml restart app
```

**Database password rotation (quarterly):**
```bash
# Change PostgreSQL password
docker exec -it endlesstravel-staging-postgres psql -U postgres -c "ALTER USER endlesstravel PASSWORD 'new_password';"

# Update .env.staging
# Restart application
```

### 4. Performance Review (Last Week)

**Check resource trends in Grafana:**
- CPU utilization trend
- Memory usage pattern
- Database query performance
- Response time percentiles

**Actions based on findings:**
| Finding | Action |
|---------|--------|
| CPU > 70% average | Consider scaling up |
| Memory > 80% | Investigate leaks, increase limit |
| Slow queries | Optimize or add indexes |
| High latency | Review application code |

---

## Quarterly Maintenance Tasks

### 1. SSL Certificate Review

```bash
# Check certificate expiry
openssl s_client -servername test.endlesstravelplans.com -connect test.endlesstravelplans.com:443 2>/dev/null | openssl x509 -noout -dates

# Verify auto-renewal is working
certbot renew --dry-run
```

### 2. Full Security Audit

**Checklist:**
- [ ] Review firewall rules (`ufw status`)
- [ ] Check Fail2ban logs for patterns
- [ ] Review user access and remove unused accounts
- [ ] Scan for vulnerabilities (`trivy image`)
- [ ] Test SSL configuration (ssllabs.com)
- [ ] Review security headers (securityheaders.com)
- [ ] Check for exposed ports (`nmap -sT localhost`)

### 3. Disaster Recovery Test

```bash
# 1. Create a test backup
./scripts/backup.sh full

# 2. Stop application (during maintenance window)
docker compose -f docker/docker-compose.staging.yml down

# 3. Simulate recovery
# (In a separate test environment ideally)
./scripts/backup.sh restore-test

# 4. Verify data integrity
# Run application tests against restored data

# 5. Restart production
docker compose -f docker/docker-compose.staging.yml up -d
```

### 4. Documentation Review

- [ ] Update deployment guide if procedures changed
- [ ] Add new troubleshooting entries
- [ ] Review and update architecture diagram
- [ ] Update contact information

---

## Ad-Hoc Maintenance Tasks

### Clearing Redis Cache

```bash
# Clear all cache (use carefully)
docker exec endlesstravel-staging-redis redis-cli FLUSHDB

# Clear specific pattern
docker exec endlesstravel-staging-redis redis-cli KEYS "cache:*" | xargs docker exec -i endlesstravel-staging-redis redis-cli DEL
```

### Database Maintenance

```bash
# Vacuum database (reclaim space)
docker exec endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging -c "VACUUM ANALYZE;"

# Check table sizes
docker exec endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging -c "
SELECT relname, pg_size_pretty(pg_total_relation_size(relid))
FROM pg_catalog.pg_statio_user_tables
ORDER BY pg_total_relation_size(relid) DESC
LIMIT 10;"
```

### Restarting Individual Services

```bash
# Restart specific service
docker compose -f docker/docker-compose.staging.yml restart app

# Restart with fresh container
docker compose -f docker/docker-compose.staging.yml up -d --force-recreate app
```

### Viewing Real-Time Logs

```bash
# All services
docker compose -f docker/docker-compose.staging.yml logs -f

# Specific service with timestamps
docker compose -f docker/docker-compose.staging.yml logs -f --timestamps app

# Last N lines
docker compose -f docker/docker-compose.staging.yml logs --tail=100 app
```

---

## Maintenance Windows

### Recommended Schedule

| Type | Day | Time (UTC) | Duration |
|------|-----|------------|----------|
| Minor updates | Tuesday | 06:00-08:00 | 2 hours |
| Major updates | Saturday | 04:00-08:00 | 4 hours |
| Emergency | As needed | ASAP | Varies |

### Pre-Maintenance Checklist

- [ ] Notify team of maintenance window
- [ ] Create fresh backup
- [ ] Document current state
- [ ] Prepare rollback plan
- [ ] Have monitoring ready

### Post-Maintenance Checklist

- [ ] Verify all services running
- [ ] Run health checks
- [ ] Run smoke tests
- [ ] Check monitoring for anomalies
- [ ] Document changes made
- [ ] Notify team of completion

---

## Automation Scripts

### Weekly Maintenance Script

```bash
#!/bin/bash
# /opt/endlesstravel/scripts/weekly-maintenance.sh

echo "=== Weekly Maintenance $(date) ==="

# Disk cleanup
echo "Cleaning up Docker..."
docker system prune -f

# Check disk space
echo "Disk usage:"
df -h /

# Backup verification
echo "Recent backups:"
ls -lah /opt/endlesstravel/backups/ | tail -5

# Error summary
echo "Error count (last 7 days):"
docker logs --since 168h endlesstravel-staging-app 2>&1 | grep -c -i error

echo "=== Maintenance Complete ==="
```

**Add to crontab:**
```bash
0 6 * * 1 /opt/endlesstravel/scripts/weekly-maintenance.sh >> /var/log/maintenance.log 2>&1
```

---

## Maintenance Log Template

```markdown
## Maintenance Log - [DATE]

**Performed by:** [NAME]
**Type:** [Routine/Emergency/Upgrade]
**Duration:** [START TIME] - [END TIME]

### Tasks Completed
- [ ] Task 1
- [ ] Task 2

### Issues Found
- Issue 1: Description and resolution

### Changes Made
- Change 1
- Change 2

### Verification
- [ ] All services running
- [ ] Health checks passing
- [ ] No errors in logs

### Notes
Additional observations or recommendations
```

---

*Regular maintenance is essential for a healthy staging environment. Stick to the schedule and document all activities.*
