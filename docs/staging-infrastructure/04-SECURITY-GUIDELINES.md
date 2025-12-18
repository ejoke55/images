# Security Guidelines

## Overview

This document outlines security configurations, best practices, and guidelines for the Endless Travel Plans staging environment.

---

## Security Architecture

```
                         Internet
                            │
                            ▼
                    ┌───────────────┐
                    │   Cloudflare  │  ← DDoS Protection, WAF
                    │    (Optional) │
                    └───────┬───────┘
                            │
                            ▼
                    ┌───────────────┐
                    │   UFW         │  ← Host Firewall
                    │   Firewall    │
                    └───────┬───────┘
                            │
                            ▼
                    ┌───────────────┐
                    │   Fail2ban    │  ← Brute Force Protection
                    │               │
                    └───────┬───────┘
                            │
                            ▼
                    ┌───────────────┐
                    │    Nginx      │  ← SSL/TLS, Rate Limiting
                    │  (Port 443)   │     Security Headers
                    └───────┬───────┘
                            │
                            ▼
                    ┌───────────────┐
                    │  Application  │  ← Authentication, Authorization
                    │   Container   │     Input Validation
                    └───────────────┘
```

---

## 1. Network Security

### Firewall Configuration (UFW)

**Current Rules:**

| Port | Protocol | Source | Purpose |
|------|----------|--------|---------|
| 22 | TCP | Any | SSH (key-only) |
| 80 | TCP | Any | HTTP (redirects to HTTPS) |
| 443 | TCP | Any | HTTPS |

**Recommended Additional Rules:**

```bash
# Restrict SSH to specific IPs (if known)
ufw delete allow 22/tcp
ufw allow from YOUR_IP to any port 22

# Allow monitoring from specific IPs only
ufw allow from 10.0.0.0/8 to any port 9090  # Prometheus
```

### Rate Limiting

**Nginx Rate Limits (Configured):**

| Zone | Rate | Burst | Purpose |
|------|------|-------|---------|
| general | 10 req/s | 20 | General pages |
| api | 30 req/s | 50 | API endpoints |
| login | 5 req/min | 10 | Login attempts |

**Adjust if needed:**
```nginx
# In nginx.staging.conf
limit_req_zone $binary_remote_addr zone=api:10m rate=50r/s;  # Increase for high traffic
```

---

## 2. SSL/TLS Security

### TLS Configuration

**Configured Settings:**
- TLS 1.2 and 1.3 only (TLS 1.0/1.1 disabled)
- Strong cipher suites
- Perfect Forward Secrecy enabled
- HSTS enabled

**Test SSL Configuration:**
```bash
# Online test
# Visit: https://www.ssllabs.com/ssltest/analyze.html?d=test.endlesstravelplans.com

# Command line test
nmap --script ssl-enum-ciphers -p 443 test.endlesstravelplans.com
```

**Expected Grade:** A or A+

### Certificate Management

**Automatic Renewal:**
```bash
# Cron job is configured, but verify:
cat /etc/cron.d/certbot-renewal

# Manual renewal test
certbot renew --dry-run
```

**Monitor Expiry:**
- Prometheus alert configured for 30-day warning
- Check manually:
```bash
openssl s_client -servername test.endlesstravelplans.com -connect test.endlesstravelplans.com:443 2>/dev/null | openssl x509 -noout -enddate
```

---

## 3. Security Headers

### Configured Headers

| Header | Value | Purpose |
|--------|-------|---------|
| X-Frame-Options | SAMEORIGIN | Prevent clickjacking |
| X-Content-Type-Options | nosniff | Prevent MIME sniffing |
| X-XSS-Protection | 1; mode=block | XSS filter (legacy) |
| Referrer-Policy | strict-origin-when-cross-origin | Control referrer info |
| Strict-Transport-Security | max-age=31536000; includeSubDomains | Force HTTPS |
| Content-Security-Policy | (see below) | Prevent XSS, injection |
| Permissions-Policy | camera=(), microphone=() | Restrict browser APIs |

### Content Security Policy

**Current CSP:**
```
default-src 'self';
script-src 'self' 'unsafe-inline' 'unsafe-eval' https://www.googletagmanager.com https://www.google-analytics.com;
style-src 'self' 'unsafe-inline' https://fonts.googleapis.com;
font-src 'self' https://fonts.gstatic.com;
img-src 'self' data: https: blob:;
connect-src 'self' https://www.google-analytics.com https://api.endlesstravelplans.com;
frame-ancestors 'self';
```

**CSP Recommendations:**
- Remove `'unsafe-inline'` and `'unsafe-eval'` when possible
- Use nonces for inline scripts
- Implement CSP reporting

### Verify Headers

```bash
curl -I https://test.endlesstravelplans.com 2>/dev/null | grep -E "^(X-|Content-Security|Strict-Transport|Referrer)"
```

---

## 4. Authentication Security

### Password Requirements

**Recommended Settings:**
```javascript
// Implement in application
const passwordPolicy = {
  minLength: 12,
  requireUppercase: true,
  requireLowercase: true,
  requireNumbers: true,
  requireSpecialChars: true,
  preventCommonPasswords: true,
  preventUserInfoInPassword: true
};
```

### Session Security

**Configured Settings:**
- Session cookies: HttpOnly, Secure, SameSite=Strict
- Session timeout: 24 hours
- Session stored in Redis (server-side)

**Verify Cookie Settings:**
```bash
curl -I https://test.endlesstravelplans.com 2>/dev/null | grep -i "set-cookie"
# Should see: HttpOnly; Secure; SameSite=Strict (or Lax)
```

### JWT Security

**Best Practices:**
- Use RS256 or ES256 (asymmetric) over HS256 for production
- Set appropriate expiration (7 days for access, 30 days for refresh)
- Include `iat` (issued at) claim
- Implement token revocation

---

## 5. Database Security

### PostgreSQL Security

**Configured:**
- Non-root user for application
- Password authentication required
- Network isolation (Docker internal network)

**Additional Recommendations:**
```sql
-- Create read-only user for reporting
CREATE USER readonly_user WITH PASSWORD 'secure_password';
GRANT CONNECT ON DATABASE endlesstravel_staging TO readonly_user;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly_user;

-- Enable audit logging
ALTER SYSTEM SET log_statement = 'all';
ALTER SYSTEM SET log_connections = 'on';
ALTER SYSTEM SET log_disconnections = 'on';
```

### Connection Security

```bash
# Verify database is not exposed externally
netstat -tlnp | grep 5432
# Should only show 127.0.0.1:5432 or Docker internal IP
```

---

## 6. Fail2ban Configuration

### Active Jails

| Jail | Max Retries | Ban Time | Purpose |
|------|-------------|----------|---------|
| sshd | 3 | 1 hour | SSH brute force |
| nginx-http-auth | 5 | 1 hour | HTTP auth attacks |
| nginx-limit-req | 10 | 1 hour | Rate limit violations |

### Monitor Fail2ban

```bash
# Check status
fail2ban-client status

# Check specific jail
fail2ban-client status sshd

# View banned IPs
fail2ban-client get sshd banned

# Unban an IP (if needed)
fail2ban-client set sshd unbanip 1.2.3.4
```

### Custom Jail (Optional)

```ini
# /etc/fail2ban/jail.local - Add custom jail
[endlesstravel-login]
enabled = true
filter = endlesstravel-login
port = http,https
logpath = /var/log/nginx/access.log
maxretry = 5
bantime = 3600
findtime = 600
```

---

## 7. Container Security

### Docker Security

**Implemented:**
- Non-root user in containers
- Read-only filesystem where possible
- Resource limits (CPU/memory)
- No privileged containers

**Verify Container Security:**
```bash
# Check user in container
docker exec endlesstravel-staging-app whoami
# Should NOT be root

# Check capabilities
docker inspect --format='{{.HostConfig.CapDrop}}' endlesstravel-staging-app
```

### Image Security

```bash
# Scan images for vulnerabilities
docker scout cves endlesstravel-staging-app

# Or use Trivy
trivy image endlesstravel-staging-app:latest
```

---

## 8. Secrets Management

### Current Approach

Secrets are stored in `.env.staging` file with:
- File permissions: 600
- Not committed to Git
- Accessible only to root

### Recommended Improvements

1. **HashiCorp Vault:**
```bash
# Example integration
export VAULT_ADDR='https://vault.yourcompany.com'
vault kv get -field=password secret/staging/database
```

2. **Docker Secrets:**
```yaml
# docker-compose.staging.yml
secrets:
  db_password:
    external: true
services:
  app:
    secrets:
      - db_password
```

3. **Environment Variable Injection:**
```bash
# Load from secure source at runtime
source <(vault kv get -format=json secret/staging/env | jq -r '.data.data | to_entries | .[] | "export \(.key)=\(.value)"')
```

---

## 9. Logging & Audit Trail

### What's Logged

| Log Type | Location | Retention |
|----------|----------|-----------|
| Application | Loki | 7 days |
| Nginx Access | Loki | 7 days |
| Auth Events | Loki | 7 days |
| System | /var/log/syslog | 14 days |

### Audit Requirements

For compliance, ensure logging of:
- [ ] User authentication (success/failure)
- [ ] Authorization failures
- [ ] Data modifications
- [ ] Administrative actions
- [ ] Security-relevant errors

### Log Query Examples

```logql
# Failed login attempts
{job="endlesstravel-app"} |= "login" |= "failed"

# Security events
{job="auth"} |~ "Failed|Invalid|denied"

# Rate limit hits
{job="nginx-error"} |= "limiting requests"
```

---

## 10. Security Checklist

### Pre-Deployment

- [ ] All secrets are unique and strong
- [ ] SSH key authentication only
- [ ] Firewall configured and enabled
- [ ] Fail2ban active
- [ ] SSL certificates valid

### Post-Deployment

- [ ] Security headers present (test with securityheaders.com)
- [ ] SSL configuration secure (test with ssllabs.com)
- [ ] No sensitive data in logs
- [ ] Rate limiting working
- [ ] Monitoring alerts configured

### Periodic (Monthly)

- [ ] Review access logs for anomalies
- [ ] Check for failed login attempts
- [ ] Verify SSL certificate expiry
- [ ] Update Docker images for security patches
- [ ] Review and rotate secrets

---

## Security Incident Response

### If Security Breach Suspected

1. **Isolate:** Block suspicious IPs
   ```bash
   ufw deny from SUSPICIOUS_IP
   ```

2. **Preserve:** Save logs before they rotate
   ```bash
   docker compose logs > /tmp/incident-logs-$(date +%s).txt
   ```

3. **Investigate:** Check access patterns
   ```bash
   grep "SUSPICIOUS_IP" /var/log/nginx/access.log
   ```

4. **Respond:** Take appropriate action based on findings

5. **Report:** Document incident and response

---

*Security is an ongoing process. Review and update these guidelines regularly.*
