# Step-by-Step Deployment Guide

## Overview

This guide provides detailed instructions for deploying the Endless Travel Plans staging environment. Follow each step carefully and verify completion before proceeding.

**Prerequisites:** Complete the [Pre-Deployment Checklist](01-PRE-DEPLOYMENT-CHECKLIST.md) first.

---

## Phase 1: Server Preparation

### Step 1.1: Initial Server Connection

```bash
# Connect to the server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# Verify you're on the correct server
hostname
ip addr show | grep "inet "
```

**Expected output:** Server hostname and IP `64.225.59.30`

### Step 1.2: Run Server Setup Script

From your **local machine**:

```bash
# Navigate to the infrastructure repository
cd /path/to/images

# Run the setup script on the server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 'bash -s' < scripts/setup-server.sh
```

**This script will:**
- Update system packages
- Install Docker and Docker Compose
- Configure UFW firewall
- Setup Fail2ban
- Create deploy user
- Install Certbot
- Configure log rotation
- Install monitoring agents

**Duration:** ~10-15 minutes

### Step 1.3: Verify Server Setup

```bash
# Connect to server
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30

# Verify Docker
docker --version
docker compose version

# Verify firewall
ufw status

# Verify Fail2ban
systemctl status fail2ban

# Verify directories
ls -la /opt/endlesstravel/
```

---

## Phase 2: SSL Certificate Setup

### Step 2.1: Verify DNS Resolution

```bash
# From the server
dig test.endlesstravelplans.com +short

# Should return: 64.225.59.30
```

**If DNS is not resolving:** Wait for propagation or check DNS configuration.

### Step 2.2: Obtain SSL Certificate

```bash
# On the server
certbot certonly --standalone \
  -d test.endlesstravelplans.com \
  --email admin@endlesstravelplans.com \
  --agree-tos \
  --non-interactive
```

**Expected output:** Certificate saved to `/etc/letsencrypt/live/test.endlesstravelplans.com/`

### Step 2.3: Verify Certificate

```bash
# Check certificate files exist
ls -la /etc/letsencrypt/live/test.endlesstravelplans.com/

# Verify certificate details
openssl x509 -in /etc/letsencrypt/live/test.endlesstravelplans.com/fullchain.pem -text -noout | head -20
```

---

## Phase 3: Application Deployment

### Step 3.1: Upload Infrastructure Files

From your **local machine**:

```bash
# Create deployment package
cd /path/to/images

tar -czf deploy-package.tar.gz \
  docker/ \
  config/ \
  scripts/ \
  environments/.env.staging.template \
  images-selected/

# Upload to server
scp -i ~/.ssh/endlesstravel_staging deploy-package.tar.gz root@64.225.59.30:/opt/endlesstravel/
```

### Step 3.2: Extract and Configure

```bash
# On the server
cd /opt/endlesstravel

# Extract files
tar -xzf deploy-package.tar.gz -C current/
rm deploy-package.tar.gz

# Navigate to current deployment
cd current
```

### Step 3.3: Configure Environment

```bash
# Copy environment template
cp environments/.env.staging.template environments/.env.staging

# Edit with your actual values
nano environments/.env.staging
```

**Required values to configure:**

```bash
# Database (generate new password)
POSTGRES_PASSWORD=<your-generated-password>

# Authentication secrets
JWT_SECRET=<your-64-char-secret>
SESSION_SECRET=<your-64-char-secret>

# Monitoring
GRAFANA_PASSWORD=<your-grafana-password>

# Optional: External services
SENDGRID_API_KEY=<if-using-sendgrid>
SENTRY_DSN=<if-using-sentry>
```

### Step 3.4: Start Services

```bash
# Navigate to deployment directory
cd /opt/endlesstravel/current

# Pull Docker images
docker compose -f docker/docker-compose.staging.yml pull

# Start all services
docker compose -f docker/docker-compose.staging.yml up -d

# Watch logs for startup
docker compose -f docker/docker-compose.staging.yml logs -f
# Press Ctrl+C after services are running
```

---

## Phase 4: Verification

### Step 4.1: Check Container Status

```bash
# View all containers
docker compose -f docker/docker-compose.staging.yml ps

# Expected: All containers should show "Up" or "healthy"
```

**Expected output:**
```
NAME                              STATUS
endlesstravel-staging-app         Up (healthy)
endlesstravel-staging-nginx       Up
endlesstravel-staging-postgres    Up (healthy)
endlesstravel-staging-redis       Up (healthy)
endlesstravel-staging-prometheus  Up
endlesstravel-staging-grafana     Up
endlesstravel-staging-loki        Up
```

### Step 4.2: Run Health Checks

```bash
# Run comprehensive health check
./scripts/health-check.sh
```

**All checks should pass or show warnings (not failures).**

### Step 4.3: Test External Access

From your **local machine**:

```bash
# Test HTTPS
curl -I https://test.endlesstravelplans.com

# Test health endpoint
curl https://test.endlesstravelplans.com/api/health

# Test HTTP redirect
curl -I http://test.endlesstravelplans.com
```

**Expected:**
- HTTPS: HTTP 200
- Health: JSON response with status "ok"
- HTTP: HTTP 301 redirect to HTTPS

### Step 4.4: Run Smoke Tests

```bash
# From server
./tests/smoke-tests.sh

# Or from local machine
BASE_URL=https://test.endlesstravelplans.com ./tests/smoke-tests.sh
```

---

## Phase 5: Post-Deployment Configuration

### Step 5.1: Access Grafana

1. Open browser: `https://test.endlesstravelplans.com/grafana`
2. Login with:
   - Username: `admin`
   - Password: (from your `.env.staging` GRAFANA_PASSWORD)
3. Change password on first login

### Step 5.2: Verify Monitoring

In Grafana:
1. Go to **Explore**
2. Select **Prometheus** datasource
3. Query: `up` - All targets should show `1`

### Step 5.3: Configure Alerts (Optional)

Edit alert notification channels in Grafana:
1. **Alerting** → **Notification channels**
2. Add Slack webhook or email
3. Test notification

### Step 5.4: Verify Backups

```bash
# Run a test backup
./scripts/backup.sh full

# Verify backup files
ls -la /opt/endlesstravel/backups/
```

---

## Deployment Verification Checklist

After deployment, verify:

- [ ] All containers running and healthy
- [ ] HTTPS accessible from browser
- [ ] HTTP redirects to HTTPS
- [ ] Health endpoint returns 200
- [ ] Static images load correctly
- [ ] Grafana accessible and showing metrics
- [ ] Database connection working
- [ ] Redis connection working
- [ ] Logs appearing in Loki
- [ ] Backup script runs successfully

---

## Rollback Procedure

If deployment fails:

### Quick Rollback

```bash
# On server
cd /opt/endlesstravel/current
./scripts/deploy.sh rollback
```

### Manual Rollback

```bash
# Stop current deployment
docker compose -f docker/docker-compose.staging.yml down

# List backups
ls -la /opt/endlesstravel/backups/

# Restore from backup
# (follow restore procedures in 08-ROLLBACK-PROCEDURES.md)
```

---

## Common Issues During Deployment

### SSL Certificate Fails

**Error:** `certbot` cannot verify domain

**Solution:**
1. Verify DNS is pointing to server
2. Ensure port 80 is not blocked
3. Check firewall allows HTTP traffic

### Container Won't Start

**Error:** Container exits immediately

**Solution:**
```bash
# Check logs
docker compose -f docker/docker-compose.staging.yml logs app

# Common issues:
# - Missing environment variables
# - Port already in use
# - Insufficient memory
```

### Database Connection Failed

**Error:** Application can't connect to PostgreSQL

**Solution:**
```bash
# Check PostgreSQL is running
docker exec endlesstravel-staging-postgres pg_isready

# Verify credentials in .env.staging match
docker exec endlesstravel-staging-postgres psql -U endlesstravel -c "SELECT 1"
```

---

## Next Steps After Successful Deployment

1. **Monitor** the application for 24-48 hours
2. **Review** Grafana dashboards for anomalies
3. **Configure** additional alerting as needed
4. **Document** any environment-specific changes
5. **Share** access credentials with team (securely)

---

*For issues not covered here, see [Troubleshooting Guide](07-TROUBLESHOOTING.md)*
