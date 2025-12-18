#!/bin/bash
# =============================================================================
# Endless Travel Plans - Comprehensive Health Check
# Staging Environment: https://test.endlesstravelplans.com
# =============================================================================

set -euo pipefail

# =============================================================================
# Configuration
# =============================================================================
DOMAIN="test.endlesstravelplans.com"
TIMEOUT=10
VERBOSE=${VERBOSE:-false}

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Counters
CHECKS_PASSED=0
CHECKS_FAILED=0
CHECKS_WARNING=0

# =============================================================================
# Helper Functions
# =============================================================================
log() { echo -e "${BLUE}[CHECK]${NC} $1"; }
pass() { echo -e "${GREEN}  ✓ $1${NC}"; ((CHECKS_PASSED++)); }
fail() { echo -e "${RED}  ✗ $1${NC}"; ((CHECKS_FAILED++)); }
warn() { echo -e "${YELLOW}  ⚠ $1${NC}"; ((CHECKS_WARNING++)); }

# =============================================================================
# HTTP Endpoint Checks
# =============================================================================
check_http_endpoints() {
    log "Checking HTTP endpoints..."

    # Health endpoint
    local health_status=$(curl -s -o /dev/null -w "%{http_code}" --max-time $TIMEOUT "https://${DOMAIN}/api/health" 2>/dev/null || echo "000")
    if [ "$health_status" = "200" ]; then
        pass "Health endpoint: OK (HTTP $health_status)"
    else
        fail "Health endpoint: FAILED (HTTP $health_status)"
    fi

    # Homepage
    local home_status=$(curl -s -o /dev/null -w "%{http_code}" --max-time $TIMEOUT "https://${DOMAIN}/" 2>/dev/null || echo "000")
    if [ "$home_status" = "200" ]; then
        pass "Homepage: OK (HTTP $home_status)"
    else
        fail "Homepage: FAILED (HTTP $home_status)"
    fi

    # HTTP to HTTPS redirect
    local redirect_status=$(curl -s -o /dev/null -w "%{http_code}" --max-time $TIMEOUT "http://${DOMAIN}/" 2>/dev/null || echo "000")
    if [ "$redirect_status" = "301" ] || [ "$redirect_status" = "302" ]; then
        pass "HTTP redirect: OK (HTTP $redirect_status)"
    else
        warn "HTTP redirect: Expected 301/302, got $redirect_status"
    fi
}

# =============================================================================
# SSL Certificate Check
# =============================================================================
check_ssl() {
    log "Checking SSL certificate..."

    local cert_info=$(echo | openssl s_client -servername "$DOMAIN" -connect "${DOMAIN}:443" 2>/dev/null | openssl x509 -noout -dates -subject 2>/dev/null)

    if [ -n "$cert_info" ]; then
        # Extract expiry date
        local expiry=$(echo "$cert_info" | grep "notAfter" | cut -d= -f2)
        local expiry_epoch=$(date -d "$expiry" +%s 2>/dev/null || echo 0)
        local now_epoch=$(date +%s)
        local days_left=$(( (expiry_epoch - now_epoch) / 86400 ))

        if [ $days_left -gt 30 ]; then
            pass "SSL certificate valid for $days_left days"
        elif [ $days_left -gt 7 ]; then
            warn "SSL certificate expires in $days_left days"
        else
            fail "SSL certificate expires in $days_left days (CRITICAL)"
        fi

        # Check certificate chain
        if echo | openssl s_client -servername "$DOMAIN" -connect "${DOMAIN}:443" 2>/dev/null | grep -q "Verify return code: 0"; then
            pass "SSL certificate chain: Valid"
        else
            warn "SSL certificate chain: Issues detected"
        fi
    else
        fail "SSL certificate: Unable to retrieve"
    fi
}

# =============================================================================
# Container Health Checks
# =============================================================================
check_containers() {
    log "Checking Docker containers..."

    local containers=(
        "endlesstravel-staging-app"
        "endlesstravel-staging-nginx"
        "endlesstravel-staging-postgres"
        "endlesstravel-staging-redis"
    )

    for container in "${containers[@]}"; do
        local status=$(docker inspect -f '{{.State.Status}}' "$container" 2>/dev/null || echo "not_found")
        local health=$(docker inspect -f '{{.State.Health.Status}}' "$container" 2>/dev/null || echo "none")

        if [ "$status" = "running" ]; then
            if [ "$health" = "healthy" ] || [ "$health" = "none" ]; then
                pass "Container $container: $status"
            else
                warn "Container $container: $status (health: $health)"
            fi
        else
            fail "Container $container: $status"
        fi
    done
}

# =============================================================================
# Database Health Check
# =============================================================================
check_database() {
    log "Checking PostgreSQL database..."

    # Connection check
    if docker exec endlesstravel-staging-postgres pg_isready -U endlesstravel -d endlesstravel_staging > /dev/null 2>&1; then
        pass "PostgreSQL connection: OK"
    else
        fail "PostgreSQL connection: FAILED"
        return
    fi

    # Query check
    local result=$(docker exec endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging -t -c "SELECT 1;" 2>/dev/null | tr -d ' \n')
    if [ "$result" = "1" ]; then
        pass "PostgreSQL query: OK"
    else
        fail "PostgreSQL query: FAILED"
    fi

    # Connection count
    local conn_count=$(docker exec endlesstravel-staging-postgres psql -U endlesstravel -d endlesstravel_staging -t -c "SELECT count(*) FROM pg_stat_activity;" 2>/dev/null | tr -d ' \n')
    if [ -n "$conn_count" ] && [ "$conn_count" -lt 80 ]; then
        pass "PostgreSQL connections: $conn_count active"
    else
        warn "PostgreSQL connections: $conn_count (high)"
    fi
}

# =============================================================================
# Redis Health Check
# =============================================================================
check_redis() {
    log "Checking Redis cache..."

    # Ping check
    if docker exec endlesstravel-staging-redis redis-cli PING 2>/dev/null | grep -q "PONG"; then
        pass "Redis connection: OK"
    else
        fail "Redis connection: FAILED"
        return
    fi

    # Memory check
    local used_memory=$(docker exec endlesstravel-staging-redis redis-cli INFO memory 2>/dev/null | grep "used_memory_human" | cut -d: -f2 | tr -d '\r')
    if [ -n "$used_memory" ]; then
        pass "Redis memory: $used_memory"
    fi
}

# =============================================================================
# Disk Space Check
# =============================================================================
check_disk() {
    log "Checking disk space..."

    local disk_usage=$(df -h / | awk 'NR==2 {print $5}' | tr -d '%')

    if [ "$disk_usage" -lt 70 ]; then
        pass "Disk usage: ${disk_usage}%"
    elif [ "$disk_usage" -lt 85 ]; then
        warn "Disk usage: ${disk_usage}% (consider cleanup)"
    else
        fail "Disk usage: ${disk_usage}% (CRITICAL)"
    fi

    # Docker disk usage
    local docker_usage=$(docker system df --format "{{.Size}}" 2>/dev/null | head -1)
    if [ -n "$docker_usage" ]; then
        pass "Docker disk usage: $docker_usage"
    fi
}

# =============================================================================
# Memory Check
# =============================================================================
check_memory() {
    log "Checking memory..."

    local mem_info=$(free -m | awk 'NR==2')
    local total=$(echo "$mem_info" | awk '{print $2}')
    local used=$(echo "$mem_info" | awk '{print $3}')
    local usage=$((used * 100 / total))

    if [ "$usage" -lt 80 ]; then
        pass "Memory usage: ${usage}% (${used}MB / ${total}MB)"
    elif [ "$usage" -lt 90 ]; then
        warn "Memory usage: ${usage}% (${used}MB / ${total}MB)"
    else
        fail "Memory usage: ${usage}% (CRITICAL)"
    fi
}

# =============================================================================
# Response Time Check
# =============================================================================
check_response_time() {
    log "Checking response times..."

    # Measure response time
    local response_time=$(curl -s -o /dev/null -w "%{time_total}" --max-time $TIMEOUT "https://${DOMAIN}/api/health" 2>/dev/null || echo "999")

    local response_ms=$(echo "$response_time * 1000" | bc 2>/dev/null | cut -d. -f1)

    if [ -n "$response_ms" ] && [ "$response_ms" -lt 500 ]; then
        pass "API response time: ${response_ms}ms"
    elif [ -n "$response_ms" ] && [ "$response_ms" -lt 2000 ]; then
        warn "API response time: ${response_ms}ms (slow)"
    else
        fail "API response time: ${response_ms}ms (very slow)"
    fi
}

# =============================================================================
# Summary
# =============================================================================
print_summary() {
    echo ""
    echo "================================================"
    echo "Health Check Summary"
    echo "================================================"
    echo -e "${GREEN}Passed:${NC}  $CHECKS_PASSED"
    echo -e "${YELLOW}Warning:${NC} $CHECKS_WARNING"
    echo -e "${RED}Failed:${NC}  $CHECKS_FAILED"
    echo "================================================"

    if [ $CHECKS_FAILED -gt 0 ]; then
        echo -e "${RED}Overall Status: UNHEALTHY${NC}"
        return 1
    elif [ $CHECKS_WARNING -gt 0 ]; then
        echo -e "${YELLOW}Overall Status: DEGRADED${NC}"
        return 0
    else
        echo -e "${GREEN}Overall Status: HEALTHY${NC}"
        return 0
    fi
}

# =============================================================================
# Main
# =============================================================================
main() {
    echo "================================================"
    echo "Endless Travel Plans - Health Check"
    echo "Target: https://${DOMAIN}"
    echo "Time: $(date)"
    echo "================================================"
    echo ""

    check_http_endpoints
    check_ssl
    check_containers
    check_database
    check_redis
    check_disk
    check_memory
    check_response_time

    print_summary
}

main "$@"
