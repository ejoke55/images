#!/bin/bash
# =============================================================================
# Endless Travel Plans - Staging Deployment Script
# Target: https://test.endlesstravelplans.com
# Server: 64.225.59.30
# =============================================================================

set -euo pipefail
IFS=$'\n\t'

# =============================================================================
# Configuration
# =============================================================================
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
DEPLOY_DIR="/opt/endlesstravel"
BACKUP_DIR="${DEPLOY_DIR}/backups"
LOG_FILE="/var/log/endlesstravel/deploy.log"
MAX_BACKUPS=5

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# =============================================================================
# Logging Functions
# =============================================================================
log() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${BLUE}[${timestamp}]${NC} $1"
    echo "[${timestamp}] $1" >> "$LOG_FILE" 2>/dev/null || true
}

log_success() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${GREEN}[${timestamp}] ✓ $1${NC}"
    echo "[${timestamp}] SUCCESS: $1" >> "$LOG_FILE" 2>/dev/null || true
}

log_warning() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${YELLOW}[${timestamp}] ⚠ $1${NC}"
    echo "[${timestamp}] WARNING: $1" >> "$LOG_FILE" 2>/dev/null || true
}

log_error() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${RED}[${timestamp}] ✗ $1${NC}"
    echo "[${timestamp}] ERROR: $1" >> "$LOG_FILE" 2>/dev/null || true
}

# =============================================================================
# Pre-flight Checks
# =============================================================================
preflight_checks() {
    log "Running pre-flight checks..."

    # Check Docker
    if ! command -v docker &> /dev/null; then
        log_error "Docker is not installed"
        exit 1
    fi

    # Check Docker Compose
    if ! docker compose version &> /dev/null; then
        log_error "Docker Compose is not installed"
        exit 1
    fi

    # Check disk space (require at least 5GB free)
    local free_space=$(df -BG /opt | awk 'NR==2 {print $4}' | tr -d 'G')
    if [ "$free_space" -lt 5 ]; then
        log_error "Insufficient disk space. Need at least 5GB, have ${free_space}GB"
        exit 1
    fi

    # Check environment file
    if [ ! -f "${PROJECT_ROOT}/environments/.env.staging" ]; then
        log_error "Environment file not found: environments/.env.staging"
        log "Please copy environments/.env.staging.template to environments/.env.staging and configure it"
        exit 1
    fi

    log_success "Pre-flight checks passed"
}

# =============================================================================
# Backup Current Deployment
# =============================================================================
backup_current() {
    log "Creating backup of current deployment..."

    mkdir -p "$BACKUP_DIR"

    local backup_name="backup-$(date +%Y%m%d-%H%M%S)"
    local backup_path="${BACKUP_DIR}/${backup_name}"

    if [ -d "${DEPLOY_DIR}/current" ]; then
        # Backup current deployment
        cp -r "${DEPLOY_DIR}/current" "$backup_path"

        # Backup database
        if docker ps --format '{{.Names}}' | grep -q "endlesstravel-staging-postgres"; then
            log "Backing up database..."
            docker exec endlesstravel-staging-postgres pg_dump -U endlesstravel endlesstravel_staging > "${backup_path}/database.sql" 2>/dev/null || true
        fi

        log_success "Backup created: $backup_name"
    else
        log_warning "No current deployment to backup"
    fi

    # Clean up old backups
    cleanup_old_backups
}

# =============================================================================
# Cleanup Old Backups
# =============================================================================
cleanup_old_backups() {
    log "Cleaning up old backups (keeping last ${MAX_BACKUPS})..."

    local backup_count=$(ls -1 "$BACKUP_DIR" 2>/dev/null | wc -l)

    if [ "$backup_count" -gt "$MAX_BACKUPS" ]; then
        ls -1t "$BACKUP_DIR" | tail -n +$((MAX_BACKUPS + 1)) | while read backup; do
            log "Removing old backup: $backup"
            rm -rf "${BACKUP_DIR}/${backup}"
        done
    fi
}

# =============================================================================
# Pull Latest Images
# =============================================================================
pull_images() {
    log "Pulling latest Docker images..."

    cd "$PROJECT_ROOT"
    docker compose -f docker/docker-compose.staging.yml pull

    log_success "Images pulled successfully"
}

# =============================================================================
# Deploy Application
# =============================================================================
deploy() {
    log "Deploying application..."

    cd "$PROJECT_ROOT"

    # Stop current containers gracefully
    log "Stopping current containers..."
    docker compose -f docker/docker-compose.staging.yml down --remove-orphans || true

    # Start new containers
    log "Starting new containers..."
    docker compose -f docker/docker-compose.staging.yml up -d

    # Wait for containers to be ready
    log "Waiting for containers to be healthy..."
    local max_wait=120
    local wait_time=0

    while [ $wait_time -lt $max_wait ]; do
        if docker compose -f docker/docker-compose.staging.yml ps | grep -q "healthy"; then
            break
        fi
        sleep 5
        wait_time=$((wait_time + 5))
        log "Waiting... (${wait_time}s/${max_wait}s)"
    done

    log_success "Containers started"
}

# =============================================================================
# Health Check
# =============================================================================
health_check() {
    log "Running health checks..."

    local max_retries=10
    local retry_count=0
    local health_url="https://test.endlesstravelplans.com/api/health"

    while [ $retry_count -lt $max_retries ]; do
        local status_code=$(curl -s -o /dev/null -w "%{http_code}" "$health_url" 2>/dev/null || echo "000")

        if [ "$status_code" = "200" ]; then
            log_success "Health check passed!"
            return 0
        fi

        retry_count=$((retry_count + 1))
        log_warning "Health check attempt ${retry_count}/${max_retries} failed (HTTP ${status_code})"
        sleep 10
    done

    log_error "Health check failed after ${max_retries} attempts"
    return 1
}

# =============================================================================
# Rollback Deployment
# =============================================================================
rollback() {
    log_warning "Rolling back to previous deployment..."

    local latest_backup=$(ls -1t "$BACKUP_DIR" 2>/dev/null | head -1)

    if [ -z "$latest_backup" ]; then
        log_error "No backup available for rollback"
        exit 1
    fi

    log "Rolling back to: $latest_backup"

    # Stop current containers
    cd "$PROJECT_ROOT"
    docker compose -f docker/docker-compose.staging.yml down || true

    # Restore backup
    rm -rf "${DEPLOY_DIR}/current"
    cp -r "${BACKUP_DIR}/${latest_backup}" "${DEPLOY_DIR}/current"

    # Restore database if backup exists
    if [ -f "${BACKUP_DIR}/${latest_backup}/database.sql" ]; then
        log "Restoring database..."
        docker compose -f docker/docker-compose.staging.yml up -d postgres
        sleep 10
        docker exec -i endlesstravel-staging-postgres psql -U endlesstravel endlesstravel_staging < "${BACKUP_DIR}/${latest_backup}/database.sql"
    fi

    # Start containers
    cd "${DEPLOY_DIR}/current"
    docker compose -f docker/docker-compose.staging.yml up -d

    log_success "Rollback completed"
}

# =============================================================================
# Post-Deploy Tasks
# =============================================================================
post_deploy() {
    log "Running post-deployment tasks..."

    # Run database migrations
    log "Running database migrations..."
    docker exec endlesstravel-staging-app pnpm db:migrate 2>/dev/null || true

    # Clear application cache
    log "Clearing application cache..."
    docker exec endlesstravel-staging-redis redis-cli FLUSHDB 2>/dev/null || true

    # Reload nginx
    log "Reloading nginx configuration..."
    docker exec endlesstravel-staging-nginx nginx -s reload 2>/dev/null || true

    log_success "Post-deployment tasks completed"
}

# =============================================================================
# Display Status
# =============================================================================
status() {
    log "Deployment Status"
    echo "================================================"

    echo -e "\n${BLUE}Container Status:${NC}"
    docker compose -f "${PROJECT_ROOT}/docker/docker-compose.staging.yml" ps

    echo -e "\n${BLUE}Resource Usage:${NC}"
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}" \
        $(docker compose -f "${PROJECT_ROOT}/docker/docker-compose.staging.yml" ps -q) 2>/dev/null || true

    echo -e "\n${BLUE}Recent Logs:${NC}"
    docker compose -f "${PROJECT_ROOT}/docker/docker-compose.staging.yml" logs --tail=20 app 2>/dev/null || true

    echo "================================================"
}

# =============================================================================
# Main
# =============================================================================
main() {
    local command="${1:-deploy}"

    # Create log directory
    mkdir -p "$(dirname "$LOG_FILE")"

    log "================================================"
    log "Endless Travel Plans - Staging Deployment"
    log "Command: $command"
    log "================================================"

    case "$command" in
        deploy)
            preflight_checks
            backup_current
            pull_images
            deploy

            if health_check; then
                post_deploy
                log_success "Deployment completed successfully!"
                status
            else
                log_error "Deployment failed, initiating rollback..."
                rollback
                exit 1
            fi
            ;;
        rollback)
            rollback
            health_check
            ;;
        status)
            status
            ;;
        backup)
            backup_current
            ;;
        health)
            health_check
            ;;
        *)
            echo "Usage: $0 {deploy|rollback|status|backup|health}"
            exit 1
            ;;
    esac
}

# Run main function
main "$@"
