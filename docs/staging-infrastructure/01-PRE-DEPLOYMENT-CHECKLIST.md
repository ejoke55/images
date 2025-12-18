# Pre-Deployment Checklist

## Overview

Complete ALL items in this checklist before initiating deployment to the staging environment.

---

## 1. DNS & Domain Configuration

### Required Actions

- [ ] **Verify domain ownership** of `endlesstravelplans.com`
- [ ] **Create DNS A record**: `test.endlesstravelplans.com` → `64.225.59.30`
- [ ] **Wait for DNS propagation** (can take up to 48 hours, typically 15-30 minutes)
- [ ] **Verify DNS resolution**:
  ```bash
  # Run this command to verify
  dig test.endlesstravelplans.com +short
  # Should return: 64.225.59.30

  # Or use nslookup
  nslookup test.endlesstravelplans.com
  ```

### DNS Provider Instructions

If using common providers:

| Provider | Location |
|----------|----------|
| Cloudflare | DNS → Add Record → Type: A, Name: test, Content: 64.225.59.30 |
| GoDaddy | DNS Management → Add → A Record |
| Namecheap | Advanced DNS → Add New Record |
| Route53 | Hosted Zones → Create Record |

---

## 2. Server Access Verification

### SSH Access Test

- [ ] **Verify SSH key exists**:
  ```bash
  ls -la ~/.ssh/endlesstravel_staging
  # Should show the private key file
  ```

- [ ] **Test SSH connection**:
  ```bash
  ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 "echo 'Connection successful'"
  ```

- [ ] **Verify server specs**:
  ```bash
  ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 "free -h && df -h && nproc"
  ```

### Minimum Server Requirements

| Resource | Minimum | Recommended |
|----------|---------|-------------|
| RAM | 4 GB | 8 GB |
| CPU | 2 cores | 4 cores |
| Storage | 50 GB | 100 GB |
| OS | Ubuntu 20.04+ | Ubuntu 22.04 LTS |

---

## 3. Environment Secrets Preparation

### Generate Required Secrets

Before deployment, generate these secrets and store them securely:

- [ ] **Database Password** (PostgreSQL):
  ```bash
  openssl rand -base64 32
  # Example output: K8x2mP9qL4nR7vT1wY3zB5cF6dH8jM0s
  ```

- [ ] **JWT Secret**:
  ```bash
  openssl rand -base64 64
  ```

- [ ] **Session Secret**:
  ```bash
  openssl rand -base64 64
  ```

- [ ] **CSRF Secret**:
  ```bash
  openssl rand -base64 32
  ```

- [ ] **Grafana Admin Password**:
  ```bash
  openssl rand -base64 24
  ```

### Secret Storage Checklist

- [ ] Store secrets in a password manager (1Password, LastPass, Bitwarden)
- [ ] Document which secrets go where
- [ ] Never commit secrets to Git
- [ ] Share secrets securely with team members (not via email/Slack)

---

## 4. External Services Setup

### Required Services

- [ ] **Email Service** (choose one):
  - [ ] SendGrid account created
  - [ ] API key generated
  - [ ] Sender domain verified

  OR

  - [ ] Postmark account created
  - [ ] Server token obtained

### Optional Services

- [ ] **Sentry** (Error Tracking):
  - [ ] Project created
  - [ ] DSN obtained

- [ ] **AWS S3** (Backups):
  - [ ] S3 bucket created
  - [ ] IAM user with S3 access
  - [ ] Access keys generated

- [ ] **Slack** (Notifications):
  - [ ] Incoming webhook URL created

- [ ] **Google Analytics**:
  - [ ] GA4 property created
  - [ ] Measurement ID obtained

---

## 5. Application Code Preparation

### Verify Application Repository

- [ ] **Application code** is in a deployable state
- [ ] **All tests pass** locally
- [ ] **Build succeeds** locally:
  ```bash
  pnpm install
  pnpm build
  ```
- [ ] **No security vulnerabilities**:
  ```bash
  pnpm audit
  ```

### Required Application Files

Ensure your application has:

- [ ] `package.json` with all dependencies
- [ ] `pnpm-lock.yaml` (or equivalent lockfile)
- [ ] Next.js configuration (`next.config.js`)
- [ ] Database migrations ready
- [ ] Health check endpoint (`/api/health`)

---

## 6. Backup & Recovery Preparation

### Before First Deployment

- [ ] **Document current state** of any existing server data
- [ ] **Create snapshot** of server (if provider supports it):
  - DigitalOcean: Droplet → Snapshots → Take Snapshot
  - AWS: EC2 → Create Image

- [ ] **Backup existing data** (if any):
  ```bash
  # If there's existing data on the server
  ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 "tar -czf /tmp/pre-deploy-backup.tar.gz /var/www /etc/nginx 2>/dev/null || echo 'No existing data'"
  ```

---

## 7. Team Preparation

### Communication

- [ ] **Notify team** of planned deployment
- [ ] **Schedule deployment window** (recommend off-peak hours)
- [ ] **Ensure availability** of someone who can rollback if needed
- [ ] **Document emergency contacts**

### Access Distribution

- [ ] All required team members have:
  - [ ] SSH key access
  - [ ] GitHub repository access
  - [ ] Grafana credentials (after deployment)

---

## 8. Final Verification

### Pre-Flight Checks

Run these commands to verify readiness:

```bash
# 1. DNS Check
dig test.endlesstravelplans.com +short

# 2. SSH Check
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 "hostname && uptime"

# 3. Port Check (from server)
ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 "netstat -tlnp | grep -E ':(80|443|22) '"
```

### Checklist Summary

| Category | Items | Completed |
|----------|-------|-----------|
| DNS | 4 items | [ ] |
| Server Access | 3 items | [ ] |
| Secrets | 6 items | [ ] |
| External Services | Varies | [ ] |
| Application | 5 items | [ ] |
| Backup | 3 items | [ ] |
| Team | 4 items | [ ] |

---

## Ready to Deploy?

Once ALL items above are checked:

1. Proceed to **[Step-by-Step Deployment Guide](03-DEPLOYMENT-GUIDE.md)**
2. Keep this checklist open for reference
3. Document any deviations or issues encountered

---

*Last updated: December 2024*
