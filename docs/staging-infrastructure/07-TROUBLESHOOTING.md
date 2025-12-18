# Troubleshooting Guide

## Overview

This guide provides solutions for common issues encountered in the Endless Travel Plans staging environment.

---

## Quick Diagnostics

### System Health Check

```bash
# Run comprehensive health check
./scripts/health-check.sh

# Quick status
docker compose -f docker/docker-compose.staging.yml ps
```

### Common Commands

```bash
# View all logs
docker compose -f docker/docker-compose.staging.yml logs -f

# Check resource usage
docker stats --no-stream

# Check disk space
df -h

# Check memory
free -h
```

---

## Issue Categories

1. [Application Issues](#application-issues)
2. [Database Issues](#database-issues)
3. [Nginx/SSL Issues](#nginxssl-issues)
4. [Docker Issues](#docker-issues)
5. [Monitoring Issues](#monitoring-issues)
6. [Performance Issues](#performance-issues)
7. [Network Issues](#network-issues)

---

## Application Issues

### App Container Won't Start

**Symptoms:**
- Container exits immediately
- Status shows "Exited" or "Restarting"

**Diagnosis:**
```bash
# Check logs
docker logs endlesstravel-staging-app

# Check exit code
docker inspect endlesstravel-staging-app --format='{{.State.ExitCode}}'
```

**Common Causes & Solutions:**

| Exit Code | Cause | Solution |
|-----------|-------|----------|
| 1 | Application error | Check logs for JavaScript errors |
| 137 | OOM killed | Increase memory limit |
| 143 | SIGTERM received | Check orchestration |

**Fix: Missing Environment Variables**
```bash
# Verify all required env vars
docker exec endlesstravel-staging-app env | grep -E "DATABASE|REDIS|JWT"

# If missing, check .env.staging file
cat /opt/endlesstravel/current/environments/.env.staging | grep -v "^#"
```

**Fix: Port Already in Use**
```bash
# Find what's using the port
netstat -tlnp | grep 3000

# Kill the process or change port
```

### App Returns 500 Errors

**Diagnosis:**
```bash
# Check application logs
docker logs --tail=100 endlesstravel-staging-app | grep -i error

# Check if database is accessible
docker exec endlesstravel-staging-app nc -zv postgres 5432
```

**Common Causes:**
1. Database connection failed
2. Missing environment variables
3. Code bug

**Solution:**
```bash
# Restart application
docker compose -f docker/docker-compose.staging.yml restart app

# If persists, check database connection
docker exec endlesstravel-staging-postgres pg_isready -U endlesstravel
```

### App Slow Response Times

**Diagnosis:**
```bash
# Check app resource usage
docker stats endlesstravel-staging-app --no-stream

# Check for memory leaks
docker exec endlesstravel-staging-app node --expose-gc -e "console.log(process.memoryUsage())"
```

**Solutions:**
1. Increase container memory limit
2. Check for slow database queries
3. Review application code for bottlenecks

---

## Database Issues

### Cannot Connect to Database

**Symptoms:**
- "Connection refused" errors
- Timeout errors

**Diagnosis:**
```bash
# Check if PostgreSQL is running
docker exec endlesstravel-staging-postgres pg_isready

# Check PostgreSQL logs
docker logs endlesstravel-staging-postgres
```

**Solutions:**

**Container not running:**
```bash
docker compose -f docker/docker-compose.staging.yml up -d postgres
```

**Wrong credentials:**
```bash
# Test connection manually
docker exec -it endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging
```

**Network issue:**
```bash
# Check network
docker network inspect staging-network
```

### Database Out of Connections

**Symptoms:**
- "too many connections" error
- Application timeouts

**Diagnosis:**
```bash
docker exec endlesstravel-staging-postgres psql -U endlesstravel -c "SELECT count(*) FROM pg_stat_activity;"
```

**Solution:**
```bash
# Kill idle connections
docker exec endlesstravel-staging-postgres psql -U endlesstravel -c "
SELECT pg_terminate_backend(pid)
FROM pg_stat_activity
WHERE state = 'idle'
AND query_start < now() - interval '10 minutes';"

# Increase max connections (if needed)
docker exec endlesstravel-staging-postgres psql -U postgres -c "ALTER SYSTEM SET max_connections = 200;"
docker compose -f docker/docker-compose.staging.yml restart postgres
```

### Database Disk Full

**Diagnosis:**
```bash
docker exec endlesstravel-staging-postgres psql -U endlesstravel -c "
SELECT pg_database.datname,
       pg_size_pretty(pg_database_size(pg_database.datname)) AS size
FROM pg_database
ORDER BY pg_database_size(pg_database.datname) DESC;"
```

**Solution:**
```bash
# Vacuum to reclaim space
docker exec endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging -c "VACUUM FULL;"

# Delete old data if applicable
```

---

## Nginx/SSL Issues

### SSL Certificate Expired

**Diagnosis:**
```bash
openssl s_client -servername test.endlesstravelplans.com -connect test.endlesstravelplans.com:443 2>/dev/null | openssl x509 -noout -dates
```

**Solution:**
```bash
# Renew certificate
certbot renew --force-renewal

# Reload nginx
docker exec endlesstravel-staging-nginx nginx -s reload
```

### Nginx 502 Bad Gateway

**Diagnosis:**
```bash
# Check nginx logs
docker logs endlesstravel-staging-nginx | grep -i error

# Check if upstream (app) is running
docker exec endlesstravel-staging-nginx curl -s http://app:3000/api/health
```

**Solutions:**

**App not running:**
```bash
docker compose -f docker/docker-compose.staging.yml restart app
```

**Timeout issues:**
```bash
# Increase proxy timeout in nginx config
# proxy_read_timeout 300;
# Then reload
docker exec endlesstravel-staging-nginx nginx -s reload
```

### Nginx 504 Gateway Timeout

**Cause:** Backend taking too long to respond

**Solutions:**
1. Increase timeout values in nginx config
2. Investigate slow backend operations
3. Add caching for slow endpoints

### Rate Limiting Blocking Legitimate Traffic

**Diagnosis:**
```bash
docker logs endlesstravel-staging-nginx | grep "limiting requests"
```

**Solution:**
```bash
# Temporarily increase rate limit
# Edit nginx.staging.conf:
# limit_req_zone $binary_remote_addr zone=api:10m rate=100r/s;

# Reload
docker exec endlesstravel-staging-nginx nginx -s reload
```

---

## Docker Issues

### Container Out of Memory

**Diagnosis:**
```bash
# Check if OOM killed
dmesg | grep -i "killed process"

# Check container memory
docker stats endlesstravel-staging-app --no-stream
```

**Solution:**
```bash
# Increase memory limit in docker-compose.staging.yml
# deploy:
#   resources:
#     limits:
#       memory: 4G

docker compose -f docker/docker-compose.staging.yml up -d app
```

### Docker Disk Full

**Diagnosis:**
```bash
docker system df
df -h /var/lib/docker
```

**Solution:**
```bash
# Clean up unused resources
docker system prune -a --volumes

# Remove old images
docker image prune -a

# Remove unused volumes
docker volume prune
```

### Container Network Issues

**Diagnosis:**
```bash
# Check network
docker network ls
docker network inspect staging-network

# Test inter-container connectivity
docker exec endlesstravel-staging-app ping -c 3 postgres
```

**Solution:**
```bash
# Recreate network
docker compose -f docker/docker-compose.staging.yml down
docker network rm staging-network
docker compose -f docker/docker-compose.staging.yml up -d
```

---

## Monitoring Issues

### Prometheus Not Collecting Metrics

**Diagnosis:**
```bash
# Check Prometheus targets
curl http://localhost:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health: .health}'

# Check Prometheus logs
docker logs endlesstravel-staging-prometheus
```

**Solution:**
```bash
# Verify prometheus.yml config
cat /opt/endlesstravel/current/config/monitoring/prometheus.yml

# Restart Prometheus
docker compose -f docker/docker-compose.staging.yml restart prometheus
```

### Grafana Can't Connect to Datasource

**Diagnosis:**
1. Go to Grafana → Configuration → Data Sources
2. Click "Test" on each datasource

**Solution:**
```bash
# Verify datasource URL
# Should be http://prometheus:9090 (not localhost)

# Check Prometheus is accessible from Grafana container
docker exec endlesstravel-staging-grafana wget -q -O- http://prometheus:9090/api/v1/status/config
```

### Alerts Not Firing

**Diagnosis:**
```bash
# Check alert rules
curl http://localhost:9090/api/v1/rules | jq '.data.groups[].rules[] | {name: .name, state: .state}'
```

**Solution:**
1. Verify alert rules in `alerts.yml`
2. Check alertmanager configuration
3. Verify notification channel (Slack webhook, etc.)

---

## Performance Issues

### High CPU Usage

**Diagnosis:**
```bash
# Overall CPU
top -bn1 | head -20

# Per container
docker stats --no-stream | sort -k3 -h -r

# Inside container
docker exec endlesstravel-staging-app top -bn1 | head -10
```

**Solutions:**
1. Identify CPU-intensive processes
2. Scale horizontally if needed
3. Optimize application code

### High Memory Usage

**Diagnosis:**
```bash
# System memory
free -h

# Container memory
docker stats --no-stream --format "table {{.Name}}\t{{.MemUsage}}\t{{.MemPerc}}"
```

**Solutions:**
1. Restart memory-leaking containers
2. Increase swap (temporary)
3. Investigate memory leaks in application

### Slow Database Queries

**Diagnosis:**
```bash
# Enable slow query log
docker exec endlesstravel-staging-postgres psql -U endlesstravel -c "
SELECT query, calls, mean_time, total_time
FROM pg_stat_statements
ORDER BY total_time DESC
LIMIT 10;"
```

**Solutions:**
1. Add missing indexes
2. Optimize slow queries
3. Implement query caching

---

## Network Issues

### Cannot Access Site Externally

**Diagnosis:**
```bash
# Check from server
curl -I http://localhost:443

# Check firewall
ufw status

# Check if nginx is listening
netstat -tlnp | grep nginx
```

**Solutions:**

**Firewall blocking:**
```bash
ufw allow 443/tcp
ufw reload
```

**DNS not resolving:**
```bash
# Check DNS
dig test.endlesstravelplans.com
# Should return 64.225.59.30
```

### Intermittent Connectivity

**Diagnosis:**
```bash
# Check for packet loss
ping -c 100 test.endlesstravelplans.com

# Check server load
uptime

# Check for network saturation
iftop
```

**Solutions:**
1. Check for DDoS attacks (fail2ban logs)
2. Review rate limiting settings
3. Consider CDN (Cloudflare)

---

## Emergency Procedures

### Complete Service Failure

```bash
# 1. Check if server is accessible
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 "uptime"

# 2. Check all services
docker compose -f docker/docker-compose.staging.yml ps

# 3. Restart all services
docker compose -f docker/docker-compose.staging.yml down
docker compose -f docker/docker-compose.staging.yml up -d

# 4. If still failing, check logs
docker compose -f docker/docker-compose.staging.yml logs > /tmp/failure-logs.txt
```

### Data Corruption

```bash
# 1. Stop application immediately
docker compose -f docker/docker-compose.staging.yml stop app

# 2. Preserve current state
docker exec endlesstravel-staging-postgres pg_dump -U endlesstravel endlesstravel_staging > /tmp/corrupted-backup.sql

# 3. Restore from last known good backup
./scripts/backup.sh restore

# 4. Restart application
docker compose -f docker/docker-compose.staging.yml start app
```

---

## Getting Help

If issues persist after following this guide:

1. **Gather information:**
   - Screenshot of error
   - Relevant log entries
   - Steps to reproduce

2. **Check logs:**
   ```bash
   docker compose logs > /tmp/full-logs.txt
   ```

3. **Document timeline:**
   - When did the issue start?
   - What changed recently?

4. **Escalate:**
   - Create GitHub issue with details
   - Contact development team

---

*This guide is regularly updated. If you encounter a new issue, document the solution and add it here.*
