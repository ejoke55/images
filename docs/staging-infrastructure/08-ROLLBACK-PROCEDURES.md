# Rollback Procedures

## Overview

This document provides detailed procedures for rolling back the staging environment in case of deployment failures or critical issues.

---

## Rollback Decision Tree

```
Deployment Issue Detected
         │
         ▼
    Is site down?
    /          \
   Yes          No
    │            │
    ▼            ▼
Immediate    Can users
Rollback     still use
    │        the site?
    │       /        \
    │      Yes        No
    │       │          │
    │       ▼          ▼
    │   Monitor &   Scheduled
    │   Investigate Rollback
    │       │          │
    └───────┴──────────┘
            │
            ▼
    Choose Rollback Type
    /        |        \
Quick   Standard   Full
(< 5min) (15min)  (1 hour)
```

---

## Rollback Types

### 1. Quick Rollback (< 5 minutes)
**When to use:** Application container failure, minor code issues
**What it does:** Restarts containers with previous image

### 2. Standard Rollback (15 minutes)
**When to use:** Deployment failure, configuration issues
**What it does:** Restores previous deployment directory

### 3. Full Rollback (1 hour)
**When to use:** Database corruption, data issues
**What it does:** Restores entire system from backup

---

## Quick Rollback Procedure

### Scenario: Application Container Failure

**Symptoms:**
- 502/503 errors
- Container keeps restarting
- New deployment caused immediate issues

**Procedure:**

```bash
# 1. SSH to server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# 2. Navigate to deployment directory
cd /opt/endlesstravel/current

# 3. Check current situation
docker compose -f docker/docker-compose.staging.yml ps
docker logs --tail=50 endlesstravel-staging-app

# 4. Roll back to previous image (if using versioned images)
docker compose -f docker/docker-compose.staging.yml pull app:previous
docker compose -f docker/docker-compose.staging.yml up -d app

# OR simply restart with previous config
docker compose -f docker/docker-compose.staging.yml down app
docker compose -f docker/docker-compose.staging.yml up -d app

# 5. Verify
curl -I https://test.endlesstravelplans.com
./scripts/health-check.sh
```

**Time to Recovery:** 2-5 minutes

---

## Standard Rollback Procedure

### Scenario: Deployment Directory Corrupted or Bad Configuration

**Symptoms:**
- Multiple services failing
- Configuration errors
- Recent deployment caused issues

**Procedure:**

```bash
# 1. SSH to server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# 2. Use the built-in rollback script
cd /opt/endlesstravel/current
./scripts/deploy.sh rollback
```

**Manual Steps (if script fails):**

```bash
# 1. Stop current deployment
cd /opt/endlesstravel/current
docker compose -f docker/docker-compose.staging.yml down

# 2. List available backups
ls -la /opt/endlesstravel/backups/
# Example output:
# backup-20241215-143022/
# backup-20241214-020000/
# backup-20241213-020000/

# 3. Identify the backup to restore
# Choose the most recent one before the issue started
BACKUP_NAME="backup-20241215-143022"

# 4. Swap directories
mv /opt/endlesstravel/current /opt/endlesstravel/failed-$(date +%Y%m%d-%H%M%S)
cp -r /opt/endlesstravel/backups/$BACKUP_NAME /opt/endlesstravel/current

# 5. Start services
cd /opt/endlesstravel/current
docker compose -f docker/docker-compose.staging.yml up -d

# 6. Verify
./scripts/health-check.sh
```

**Time to Recovery:** 10-15 minutes

---

## Full Rollback Procedure

### Scenario: Database Corruption or Data Issues

**Symptoms:**
- Database errors
- Data inconsistency
- Requires full restore including database

**Procedure:**

```bash
# 1. SSH to server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# 2. Stop all services
cd /opt/endlesstravel/current
docker compose -f docker/docker-compose.staging.yml down

# 3. List available backups with database
ls -la /opt/endlesstravel/backups/*/database.sql

# 4. Choose backup to restore
BACKUP_NAME="backup-20241215-143022"
BACKUP_PATH="/opt/endlesstravel/backups/$BACKUP_NAME"

# 5. Verify backup contents
ls -la $BACKUP_PATH
# Should contain: database.sql, docker/, config/, etc.

# 6. Restore application files
mv /opt/endlesstravel/current /opt/endlesstravel/failed-$(date +%Y%m%d-%H%M%S)
cp -r $BACKUP_PATH /opt/endlesstravel/current

# 7. Start database only
cd /opt/endlesstravel/current
docker compose -f docker/docker-compose.staging.yml up -d postgres
sleep 10  # Wait for PostgreSQL to be ready

# 8. Restore database
docker exec -i endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging < $BACKUP_PATH/database.sql

# 9. Start remaining services
docker compose -f docker/docker-compose.staging.yml up -d

# 10. Verify
./scripts/health-check.sh

# 11. Run data integrity checks (application-specific)
# Example: Check user count, order count, etc.
docker exec endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging -c "SELECT COUNT(*) FROM users;"
```

**Time to Recovery:** 30-60 minutes

---

## Rollback Verification Checklist

After any rollback, verify:

- [ ] All containers running (`docker compose ps`)
- [ ] Health endpoint returns 200
- [ ] Homepage loads correctly
- [ ] SSL certificate valid
- [ ] Can login to application (if applicable)
- [ ] API endpoints responding
- [ ] Database queries working
- [ ] Redis cache accessible
- [ ] Monitoring showing green
- [ ] No errors in recent logs

**Verification Commands:**

```bash
# Quick verification script
echo "=== Rollback Verification ==="

echo "1. Container Status:"
docker compose -f docker/docker-compose.staging.yml ps

echo -e "\n2. Health Check:"
curl -s https://test.endlesstravelplans.com/api/health

echo -e "\n3. SSL Check:"
curl -I https://test.endlesstravelplans.com 2>&1 | head -5

echo -e "\n4. Database Check:"
docker exec endlesstravel-staging-postgres pg_isready -U endlesstravel

echo -e "\n5. Redis Check:"
docker exec endlesstravel-staging-redis redis-cli PING

echo -e "\n6. Recent Errors:"
docker logs --since 5m endlesstravel-staging-app 2>&1 | grep -i error | tail -5

echo -e "\n=== Verification Complete ==="
```

---

## Rollback from Specific Scenarios

### Bad Environment Variables

```bash
# 1. Identify the issue
docker logs endlesstravel-staging-app | grep -i "env\|config\|undefined"

# 2. Restore previous .env.staging
cp /opt/endlesstravel/backups/backup-YYYYMMDD-HHMMSS/environments/.env.staging \
   /opt/endlesstravel/current/environments/.env.staging

# 3. Restart
docker compose -f docker/docker-compose.staging.yml restart app
```

### Nginx Configuration Error

```bash
# 1. Test current config
docker exec endlesstravel-staging-nginx nginx -t

# 2. If failed, restore previous config
cp /opt/endlesstravel/backups/backup-YYYYMMDD-HHMMSS/config/nginx/nginx.staging.conf \
   /opt/endlesstravel/current/config/nginx/nginx.staging.conf

# 3. Test new config
docker exec endlesstravel-staging-nginx nginx -t

# 4. Reload
docker exec endlesstravel-staging-nginx nginx -s reload
```

### Database Migration Failed

```bash
# 1. Stop application
docker compose -f docker/docker-compose.staging.yml stop app

# 2. Connect to database
docker exec -it endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging

# 3. In PostgreSQL, manually revert migration
# (This depends on your migration system)
# Example for Prisma:
# docker exec endlesstravel-staging-app npx prisma migrate reset

# 4. Or restore from backup
docker exec -i endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging < /opt/endlesstravel/backups/latest/database.sql

# 5. Restart
docker compose -f docker/docker-compose.staging.yml start app
```

---

## Preventing Future Rollbacks

### Pre-Deployment Checklist

Before deploying:
- [ ] Run tests locally
- [ ] Review changes in staging branch
- [ ] Check for breaking changes
- [ ] Verify environment variables
- [ ] Test database migrations on copy

### Deployment Best Practices

1. **Always create backup before deployment**
   ```bash
   ./scripts/backup.sh full
   ```

2. **Deploy during low-traffic periods**
   - Recommended: Tuesday-Thursday, 10 AM - 2 PM

3. **Monitor closely after deployment**
   - Watch logs for 15 minutes
   - Check error rates in Grafana

4. **Have rollback plan ready**
   - Know which backup to use
   - Have commands prepared

### Automated Rollback (CI/CD)

The GitHub Actions workflow includes automatic rollback:

```yaml
# In staging-deploy.yml
- name: Verify deployment
  run: |
    if ! curl -f https://test.endlesstravelplans.com/api/health; then
      echo "Health check failed, rolling back..."
      ./scripts/deploy.sh rollback
      exit 1
    fi
```

---

## Rollback Communication Template

When performing a rollback, communicate with the team:

```markdown
## Rollback Notification

**Time:** [TIMESTAMP]
**Performed by:** [NAME]
**Type:** [Quick/Standard/Full]

### Reason
[Brief description of why rollback was needed]

### Impact
- Duration of issue: [X minutes]
- Users affected: [Estimate]
- Data loss: [None/Minimal/Description]

### Actions Taken
1. [Action 1]
2. [Action 2]

### Current Status
- Site: [Up/Down/Degraded]
- Next steps: [Investigation/Monitoring/None]

### Root Cause (if known)
[Description or "Under investigation"]
```

---

## Emergency Contacts

For critical rollback situations:

| Role | Contact |
|------|---------|
| Primary On-Call | [Contact info] |
| Secondary On-Call | [Contact info] |
| Infrastructure Lead | [Contact info] |
| Database Admin | [Contact info] |

---

*Practice rollback procedures periodically to ensure they work when needed.*
