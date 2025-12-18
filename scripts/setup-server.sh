#!/bin/bash
# =============================================================================
# Endless Travel Plans - Server Setup Script
# Target Server: 64.225.59.30
# Domain: test.endlesstravelplans.com
# =============================================================================
# Usage: ssh -i ~/.ssh/endlesstravel_staging root@64.225.59.30 'bash -s' < setup-server.sh
# =============================================================================

set -euo pipefail

# =============================================================================
# Configuration
# =============================================================================
DOMAIN="test.endlesstravelplans.com"
DEPLOY_USER="deploy"
DEPLOY_DIR="/opt/endlesstravel"
EMAIL="admin@endlesstravelplans.com"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log() { echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} $1"; }
log_success() { echo -e "${GREEN}[$(date '+%Y-%m-%d %H:%M:%S')] ✓ $1${NC}"; }
log_warning() { echo -e "${YELLOW}[$(date '+%Y-%m-%d %H:%M:%S')] ⚠ $1${NC}"; }
log_error() { echo -e "${RED}[$(date '+%Y-%m-%d %H:%M:%S')] ✗ $1${NC}"; }

# =============================================================================
# System Updates
# =============================================================================
update_system() {
    log "Updating system packages..."
    apt-get update
    apt-get upgrade -y
    apt-get install -y \
        apt-transport-https \
        ca-certificates \
        curl \
        gnupg \
        lsb-release \
        software-properties-common \
        git \
        htop \
        vim \
        wget \
        unzip \
        jq \
        fail2ban \
        ufw
    log_success "System updated"
}

# =============================================================================
# Install Docker
# =============================================================================
install_docker() {
    log "Installing Docker..."

    if command -v docker &> /dev/null; then
        log_warning "Docker already installed"
        return
    fi

    # Add Docker's official GPG key
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    chmod a+r /etc/apt/keyrings/docker.gpg

    # Add repository
    echo \
        "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
        $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
        tee /etc/apt/sources.list.d/docker.list > /dev/null

    # Install Docker
    apt-get update
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    # Enable Docker
    systemctl enable docker
    systemctl start docker

    log_success "Docker installed"
}

# =============================================================================
# Configure Firewall
# =============================================================================
configure_firewall() {
    log "Configuring firewall..."

    # Reset UFW
    ufw --force reset

    # Default policies
    ufw default deny incoming
    ufw default allow outgoing

    # Allow SSH
    ufw allow 22/tcp

    # Allow HTTP/HTTPS
    ufw allow 80/tcp
    ufw allow 443/tcp

    # Allow Prometheus (internal only - should be restricted in production)
    ufw allow from 127.0.0.1 to any port 9090

    # Enable firewall
    ufw --force enable

    log_success "Firewall configured"
}

# =============================================================================
# Configure Fail2ban
# =============================================================================
configure_fail2ban() {
    log "Configuring Fail2ban..."

    cat > /etc/fail2ban/jail.local << 'EOF'
[DEFAULT]
bantime = 3600
findtime = 600
maxretry = 5
backend = systemd

[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3

[nginx-http-auth]
enabled = true
filter = nginx-http-auth
port = http,https
logpath = /var/log/nginx/error.log

[nginx-limit-req]
enabled = true
filter = nginx-limit-req
port = http,https
logpath = /var/log/nginx/error.log
maxretry = 10
EOF

    systemctl enable fail2ban
    systemctl restart fail2ban

    log_success "Fail2ban configured"
}

# =============================================================================
# Create Deploy User
# =============================================================================
create_deploy_user() {
    log "Creating deploy user..."

    if id "$DEPLOY_USER" &>/dev/null; then
        log_warning "User $DEPLOY_USER already exists"
    else
        useradd -m -s /bin/bash "$DEPLOY_USER"
        usermod -aG docker "$DEPLOY_USER"
    fi

    # Setup SSH for deploy user
    mkdir -p "/home/${DEPLOY_USER}/.ssh"
    cp /root/.ssh/authorized_keys "/home/${DEPLOY_USER}/.ssh/" 2>/dev/null || true
    chown -R "${DEPLOY_USER}:${DEPLOY_USER}" "/home/${DEPLOY_USER}/.ssh"
    chmod 700 "/home/${DEPLOY_USER}/.ssh"
    chmod 600 "/home/${DEPLOY_USER}/.ssh/authorized_keys" 2>/dev/null || true

    log_success "Deploy user created"
}

# =============================================================================
# Create Directory Structure
# =============================================================================
create_directories() {
    log "Creating directory structure..."

    mkdir -p "${DEPLOY_DIR}"/{current,backups,logs,ssl}
    mkdir -p /var/log/endlesstravel

    chown -R "${DEPLOY_USER}:${DEPLOY_USER}" "${DEPLOY_DIR}"
    chown -R "${DEPLOY_USER}:${DEPLOY_USER}" /var/log/endlesstravel

    log_success "Directories created"
}

# =============================================================================
# Install Certbot for SSL
# =============================================================================
install_certbot() {
    log "Installing Certbot..."

    apt-get install -y certbot

    log_success "Certbot installed"
}

# =============================================================================
# Setup SSL Certificate
# =============================================================================
setup_ssl() {
    log "Setting up SSL certificate for ${DOMAIN}..."

    # Stop nginx if running (for standalone mode)
    docker stop endlesstravel-staging-nginx 2>/dev/null || true

    # Get certificate
    certbot certonly --standalone \
        -d "${DOMAIN}" \
        --non-interactive \
        --agree-tos \
        --email "${EMAIL}" \
        --no-eff-email

    # Setup auto-renewal
    cat > /etc/cron.d/certbot-renewal << 'EOF'
0 0,12 * * * root certbot renew --quiet --deploy-hook "docker exec endlesstravel-staging-nginx nginx -s reload"
EOF

    log_success "SSL certificate obtained"
}

# =============================================================================
# System Security Hardening
# =============================================================================
harden_system() {
    log "Applying security hardening..."

    # Disable root password login (require SSH key)
    sed -i 's/PermitRootLogin yes/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config
    sed -i 's/#PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config
    systemctl reload sshd

    # Set proper permissions
    chmod 700 /root
    chmod 700 "/home/${DEPLOY_USER}"

    # Configure sysctl for security
    cat >> /etc/sysctl.conf << 'EOF'
# Security hardening
net.ipv4.tcp_syncookies = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv6.conf.all.accept_source_route = 0
kernel.sysrq = 0
EOF

    sysctl -p

    log_success "Security hardening applied"
}

# =============================================================================
# Setup Log Rotation
# =============================================================================
setup_log_rotation() {
    log "Setting up log rotation..."

    cat > /etc/logrotate.d/endlesstravel << 'EOF'
/var/log/endlesstravel/*.log {
    daily
    missingok
    rotate 14
    compress
    delaycompress
    notifempty
    create 0640 deploy deploy
    sharedscripts
    postrotate
        docker exec endlesstravel-staging-nginx nginx -s reopen 2>/dev/null || true
    endscript
}
EOF

    log_success "Log rotation configured"
}

# =============================================================================
# Setup Monitoring Agent
# =============================================================================
setup_monitoring() {
    log "Setting up monitoring..."

    # Install node_exporter for Prometheus
    wget https://github.com/prometheus/node_exporter/releases/download/v1.7.0/node_exporter-1.7.0.linux-amd64.tar.gz
    tar xvfz node_exporter-1.7.0.linux-amd64.tar.gz
    mv node_exporter-1.7.0.linux-amd64/node_exporter /usr/local/bin/
    rm -rf node_exporter-1.7.0.linux-amd64*

    # Create systemd service
    cat > /etc/systemd/system/node_exporter.service << 'EOF'
[Unit]
Description=Node Exporter
After=network.target

[Service]
User=root
Group=root
Type=simple
ExecStart=/usr/local/bin/node_exporter

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable node_exporter
    systemctl start node_exporter

    log_success "Monitoring configured"
}

# =============================================================================
# Display Summary
# =============================================================================
display_summary() {
    echo ""
    echo "================================================"
    echo -e "${GREEN}Server Setup Complete!${NC}"
    echo "================================================"
    echo ""
    echo "Server Configuration:"
    echo "  - IP: 64.225.59.30"
    echo "  - Domain: ${DOMAIN}"
    echo "  - Deploy Directory: ${DEPLOY_DIR}"
    echo "  - Deploy User: ${DEPLOY_USER}"
    echo ""
    echo "Next Steps:"
    echo "  1. Copy your application files to ${DEPLOY_DIR}/current"
    echo "  2. Create environments/.env.staging from template"
    echo "  3. Run: cd ${DEPLOY_DIR}/current && ./scripts/deploy.sh"
    echo ""
    echo "Access:"
    echo "  - Application: https://${DOMAIN}"
    echo "  - Grafana: https://${DOMAIN}/grafana"
    echo ""
    echo "================================================"
}

# =============================================================================
# Main
# =============================================================================
main() {
    log "================================================"
    log "Endless Travel Plans - Server Setup"
    log "Target: ${DOMAIN}"
    log "================================================"

    update_system
    install_docker
    configure_firewall
    configure_fail2ban
    create_deploy_user
    create_directories
    install_certbot
    harden_system
    setup_log_rotation
    setup_monitoring

    # SSL setup is optional and can fail if domain not pointed yet
    setup_ssl || log_warning "SSL setup failed - ensure domain is pointed to this server"

    display_summary
}

main "$@"
