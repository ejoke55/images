# Cost Analysis

## Overview

This document provides a breakdown of infrastructure costs for the Endless Travel Plans staging environment.

---

## Current Infrastructure Costs

### Server (DigitalOcean Droplet - Estimated)

Based on server IP `64.225.59.30` (appears to be DigitalOcean):

| Resource | Specification | Monthly Cost |
|----------|---------------|--------------|
| Droplet | 4GB RAM / 2 vCPU | ~$24/month |
| Storage | 80GB SSD (included) | Included |
| Bandwidth | 4TB (included) | Included |
| **Subtotal** | | **$24/month** |

### Domain & SSL

| Service | Provider | Monthly Cost |
|---------|----------|--------------|
| Domain | (Existing) | ~$1-2/month (amortized) |
| SSL | Let's Encrypt | Free |
| **Subtotal** | | **~$2/month** |

### Optional Services

| Service | Tier | Monthly Cost |
|---------|------|--------------|
| Cloudflare | Free | $0 |
| Cloudflare | Pro (recommended) | $20/month |
| SendGrid | Free (100 emails/day) | $0 |
| SendGrid | Essentials | $20/month |
| Sentry | Free (5K errors) | $0 |
| Sentry | Team | $26/month |
| **Subtotal (Free tier)** | | **$0** |
| **Subtotal (Paid tiers)** | | **$66/month** |

---

## Total Monthly Cost Estimates

### Minimum (Free tiers)

| Category | Cost |
|----------|------|
| Server | $24 |
| Domain | $2 |
| SSL | $0 |
| Services | $0 |
| **Total** | **$26/month** |

### Recommended (Paid services)

| Category | Cost |
|----------|------|
| Server | $24 |
| Domain | $2 |
| SSL | $0 |
| Cloudflare Pro | $20 |
| SendGrid Essentials | $20 |
| S3 Backups (~5GB) | $1 |
| **Total** | **$67/month** |

### Production-Ready

| Category | Cost |
|----------|------|
| Server (8GB/4vCPU) | $48 |
| Domain | $2 |
| SSL | $0 |
| Cloudflare Pro | $20 |
| SendGrid Pro | $90 |
| Sentry Team | $26 |
| S3 Backups (~20GB) | $3 |
| Managed DB (optional) | $15 |
| **Total** | **$204/month** |

---

## Cost Comparison by Provider

### Compute Options

| Provider | 4GB RAM / 2 vCPU | 8GB RAM / 4 vCPU |
|----------|------------------|------------------|
| DigitalOcean | $24/month | $48/month |
| Linode | $24/month | $48/month |
| Vultr | $24/month | $48/month |
| AWS EC2 (t3.medium) | ~$30/month | ~$60/month |
| Google Cloud (e2-medium) | ~$25/month | ~$50/month |
| Hetzner | €4.15/month (~$5) | €8.30/month (~$9) |

**Recommendation:** Current DigitalOcean pricing is competitive. Hetzner offers significant savings but with EU data centers.

### Managed Database Options

If moving database to managed service:

| Provider | PostgreSQL (1GB) | PostgreSQL (4GB) |
|----------|------------------|------------------|
| DigitalOcean | $15/month | $60/month |
| AWS RDS | ~$25/month | ~$100/month |
| Supabase | Free (500MB) | $25/month |
| Neon | Free (0.5GB) | $19/month |

---

## Cost Optimization Strategies

### 1. Right-Size Resources

**Current allocation may be oversized for staging:**

```yaml
# Current Docker resource limits
app: 2 CPU, 2GB RAM      # May only need 1 CPU, 1GB
postgres: 1 CPU, 1GB RAM # Appropriate
redis: 0.5 CPU, 512MB    # May only need 256MB
```

**Action:** Monitor for 2 weeks, then adjust.

### 2. Use Reserved Instances

If committing to 1+ year:

| Provider | 1-Year Savings | 3-Year Savings |
|----------|----------------|----------------|
| DigitalOcean | N/A | N/A |
| AWS Reserved | 30-40% | 50-60% |
| GCP Committed | 30-37% | 50-57% |

### 3. Optimize Storage

```bash
# Check actual storage usage
df -h

# If using <20GB, consider smaller droplet with external storage
```

### 4. Free Tier Maximization

| Service | Free Tier Limit |
|---------|-----------------|
| Cloudflare | Unlimited (basic features) |
| Let's Encrypt | Unlimited certificates |
| SendGrid | 100 emails/day |
| Sentry | 5,000 errors/month |
| Grafana Cloud | 10K metrics, 50GB logs |
| GitHub Actions | 2,000 minutes/month |

---

## Annual Cost Projection

### Year 1 (Staging Only)

| Month | Cost | Notes |
|-------|------|-------|
| 1 | $26 | Basic setup |
| 2-12 | $26 × 11 = $286 | Ongoing |
| **Year 1 Total** | **$312** | Minimum tier |

### Year 1 (Recommended Setup)

| Month | Cost | Notes |
|-------|------|-------|
| 1 | $67 + $50 setup | Initial setup time |
| 2-12 | $67 × 11 = $737 | Ongoing |
| **Year 1 Total** | **$854** | With paid services |

---

## ROI Considerations

### Value Provided by Staging Environment

1. **Bug Prevention:** Catch issues before production
   - Average bug fix cost in production: $100-1,000
   - Bugs caught in staging: ~$10-50 to fix
   - **Potential savings:** 10x cost reduction

2. **Confidence in Deployments:**
   - Reduced deployment anxiety
   - Faster release cycles
   - Better testing coverage

3. **Training Ground:**
   - Safe environment for team learning
   - Test new features without risk

### Break-Even Analysis

If staging prevents just **1 production incident per year** that would:
- Cost 4+ hours of developer time ($200+)
- Result in customer impact/refunds ($500+)
- Require emergency response ($300+)

**Total potential savings:** $1,000+ per incident avoided

**Staging cost:** ~$300-800/year

**ROI:** Positive if staging prevents even 1 significant incident

---

## Billing Alerts Setup

### DigitalOcean

1. Go to **Billing** → **Settings**
2. Set alert at **$30/month** (20% above expected)
3. Enable email notifications

### AWS (if applicable)

```bash
# Create billing alarm via CLI
aws cloudwatch put-metric-alarm \
  --alarm-name "Staging-Budget-Alert" \
  --metric-name EstimatedCharges \
  --namespace AWS/Billing \
  --threshold 100 \
  --comparison-operator GreaterThanThreshold
```

### General Best Practice

- Set alerts at 50%, 80%, 100% of budget
- Review costs weekly for first month
- Review monthly thereafter

---

## Cost Summary

| Setup Level | Monthly | Annual |
|-------------|---------|--------|
| Minimum | $26 | $312 |
| Recommended | $67 | $804 |
| Production-Ready | $204 | $2,448 |

**Current setup (as configured):** Approximately **$26-30/month** with free tier services.

---

*Costs are estimates based on December 2024 pricing and may vary.*
