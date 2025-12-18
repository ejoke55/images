#!/bin/bash
# =============================================================================
# Endless Travel Plans - Backup Script
# Staging Environment
# =============================================================================

set -euo pipefail

# =============================================================================
# Configuration
# =============================================================================
BACKUP_DIR="/opt/endlesstravel/backups"
RETENTION_DAYS=${BACKUP_RETENTION_DAYS:-7}
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
S3_BUCKET="${BACKUP_S3_BUCKET:-}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() { echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $1"; }
log_success() { echo -e "${GREEN}[$(date '+%Y-%m-%d %H:%M:%S')] ✓ $1${NC}"; }
log_error() { echo -e "${RED}[$(date '+%Y-%m-%d %H:%M:%S')] ✗ $1${NC}"; }

# =============================================================================
# Backup Database
# =============================================================================
backup_database() {
    log "Backing up PostgreSQL database..."

    local backup_file="${BACKUP_DIR}/db-${TIMESTAMP}.sql.gz"

    docker exec endlesstravel-staging-postgres pg_dump \
        -U endlesstravel \
        -d endlesstravel_staging \
        --no-owner \
        --no-acl \
        | gzip > "$backup_file"

    if [ -f "$backup_file" ] && [ -s "$backup_file" ]; then
        log_success "Database backup created: $backup_file ($(du -h "$backup_file" | cut -f1))"
    else
        log_error "Database backup failed"
        return 1
    fi
}

# =============================================================================
# Backup Redis
# =============================================================================
backup_redis() {
    log "Backing up Redis data..."

    local backup_file="${BACKUP_DIR}/redis-${TIMESTAMP}.rdb"

    # Trigger Redis BGSAVE
    docker exec endlesstravel-staging-redis redis-cli BGSAVE

    # Wait for save to complete
    sleep 5

    # Copy RDB file
    docker cp endlesstravel-staging-redis:/data/dump.rdb "$backup_file" 2>/dev/null || true

    if [ -f "$backup_file" ]; then
        gzip "$backup_file"
        log_success "Redis backup created: ${backup_file}.gz"
    else
        log "Redis backup skipped (no data)"
    fi
}

# =============================================================================
# Backup Application Files
# =============================================================================
backup_files() {
    log "Backing up application files..."

    local backup_file="${BACKUP_DIR}/files-${TIMESTAMP}.tar.gz"

    tar -czf "$backup_file" \
        -C /opt/endlesstravel/current \
        --exclude='node_modules' \
        --exclude='.next/cache' \
        --exclude='*.log' \
        . 2>/dev/null || true

    if [ -f "$backup_file" ] && [ -s "$backup_file" ]; then
        log_success "Files backup created: $backup_file ($(du -h "$backup_file" | cut -f1))"
    else
        log_error "Files backup failed"
    fi
}

# =============================================================================
# Upload to S3
# =============================================================================
upload_to_s3() {
    if [ -z "$S3_BUCKET" ]; then
        log "S3 backup disabled (BACKUP_S3_BUCKET not set)"
        return
    fi

    log "Uploading backups to S3..."

    for file in "${BACKUP_DIR}"/*-${TIMESTAMP}*; do
        if [ -f "$file" ]; then
            aws s3 cp "$file" "s3://${S3_BUCKET}/staging/$(basename "$file")" --quiet
            log_success "Uploaded: $(basename "$file")"
        fi
    done
}

# =============================================================================
# Cleanup Old Backups
# =============================================================================
cleanup_old_backups() {
    log "Cleaning up backups older than ${RETENTION_DAYS} days..."

    # Local cleanup
    find "$BACKUP_DIR" -name "*.gz" -mtime +${RETENTION_DAYS} -delete 2>/dev/null || true
    find "$BACKUP_DIR" -name "*.sql" -mtime +${RETENTION_DAYS} -delete 2>/dev/null || true

    # S3 cleanup (if configured)
    if [ -n "$S3_BUCKET" ]; then
        # List and delete old objects
        aws s3 ls "s3://${S3_BUCKET}/staging/" | while read -r line; do
            file_date=$(echo "$line" | awk '{print $1}')
            file_name=$(echo "$line" | awk '{print $4}')
            if [ -n "$file_date" ] && [ -n "$file_name" ]; then
                days_old=$(( ($(date +%s) - $(date -d "$file_date" +%s)) / 86400 ))
                if [ $days_old -gt $RETENTION_DAYS ]; then
                    aws s3 rm "s3://${S3_BUCKET}/staging/${file_name}" --quiet
                    log "Deleted old S3 backup: $file_name"
                fi
            fi
        done
    fi

    log_success "Cleanup completed"
}

# =============================================================================
# Verify Backup
# =============================================================================
verify_backup() {
    log "Verifying backup integrity..."

    local db_backup=$(ls -t "${BACKUP_DIR}"/db-${TIMESTAMP}*.gz 2>/dev/null | head -1)

    if [ -n "$db_backup" ] && [ -f "$db_backup" ]; then
        # Test gzip integrity
        if gzip -t "$db_backup" 2>/dev/null; then
            log_success "Database backup verified"
        else
            log_error "Database backup corrupted!"
            return 1
        fi
    fi
}

# =============================================================================
# Main
# =============================================================================
main() {
    local command="${1:-full}"

    mkdir -p "$BACKUP_DIR"

    log "================================================"
    log "Endless Travel Plans - Backup"
    log "Command: $command"
    log "Timestamp: $TIMESTAMP"
    log "================================================"

    case "$command" in
        full)
            backup_database
            backup_redis
            backup_files
            upload_to_s3
            verify_backup
            cleanup_old_backups
            ;;
        database)
            backup_database
            verify_backup
            ;;
        redis)
            backup_redis
            ;;
        files)
            backup_files
            ;;
        cleanup)
            cleanup_old_backups
            ;;
        *)
            echo "Usage: $0 {full|database|redis|files|cleanup}"
            exit 1
            ;;
    esac

    log_success "Backup completed successfully"
}

main "$@"
