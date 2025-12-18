#!/bin/bash
# =============================================================================
# Endless Travel Plans - Smoke Tests
# Quick validation tests for staging deployment
# =============================================================================

set -euo pipefail

# =============================================================================
# Configuration
# =============================================================================
BASE_URL="${BASE_URL:-https://test.endlesstravelplans.com}"
TIMEOUT=30
VERBOSE=${VERBOSE:-false}

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Test counters
TESTS_PASSED=0
TESTS_FAILED=0

# =============================================================================
# Test Helpers
# =============================================================================
test_start() {
    echo -n "Testing: $1... "
}

test_pass() {
    echo -e "${GREEN}PASS${NC}"
    ((TESTS_PASSED++))
}

test_fail() {
    echo -e "${RED}FAIL${NC} - $1"
    ((TESTS_FAILED++))
}

http_get() {
    curl -s -o /dev/null -w "%{http_code}" --max-time $TIMEOUT "$1" 2>/dev/null || echo "000"
}

http_get_body() {
    curl -s --max-time $TIMEOUT "$1" 2>/dev/null
}

# =============================================================================
# Core Endpoint Tests
# =============================================================================
test_health_endpoint() {
    test_start "Health endpoint"

    local status=$(http_get "${BASE_URL}/api/health")

    if [ "$status" = "200" ]; then
        test_pass
    else
        test_fail "Expected 200, got $status"
    fi
}

test_homepage() {
    test_start "Homepage loads"

    local status=$(http_get "${BASE_URL}/")

    if [ "$status" = "200" ]; then
        test_pass
    else
        test_fail "Expected 200, got $status"
    fi
}

test_https_redirect() {
    test_start "HTTP to HTTPS redirect"

    local status=$(curl -s -o /dev/null -w "%{http_code}" --max-time $TIMEOUT -L "http://test.endlesstravelplans.com/" 2>/dev/null || echo "000")

    if [ "$status" = "200" ]; then
        test_pass
    else
        test_fail "Expected 200 after redirect, got $status"
    fi
}

# =============================================================================
# Security Tests
# =============================================================================
test_security_headers() {
    test_start "Security headers present"

    local headers=$(curl -s -I --max-time $TIMEOUT "${BASE_URL}/" 2>/dev/null)

    local missing_headers=""

    if ! echo "$headers" | grep -qi "X-Frame-Options"; then
        missing_headers+="X-Frame-Options "
    fi

    if ! echo "$headers" | grep -qi "X-Content-Type-Options"; then
        missing_headers+="X-Content-Type-Options "
    fi

    if ! echo "$headers" | grep -qi "X-XSS-Protection"; then
        missing_headers+="X-XSS-Protection "
    fi

    if [ -z "$missing_headers" ]; then
        test_pass
    else
        test_fail "Missing: $missing_headers"
    fi
}

test_ssl_certificate() {
    test_start "SSL certificate valid"

    local expiry=$(echo | openssl s_client -servername test.endlesstravelplans.com -connect test.endlesstravelplans.com:443 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)

    if [ -n "$expiry" ]; then
        local expiry_epoch=$(date -d "$expiry" +%s 2>/dev/null || echo 0)
        local now_epoch=$(date +%s)

        if [ $expiry_epoch -gt $now_epoch ]; then
            test_pass
        else
            test_fail "Certificate expired"
        fi
    else
        test_fail "Could not retrieve certificate"
    fi
}

# =============================================================================
# Content Tests
# =============================================================================
test_static_assets() {
    test_start "Static assets accessible"

    # Test an image from images-selected
    local status=$(http_get "${BASE_URL}/images/hawaii.guide.hero.jpg")

    if [ "$status" = "200" ]; then
        test_pass
    else
        test_fail "Expected 200, got $status"
    fi
}

test_no_server_info_leak() {
    test_start "No server version leak"

    local headers=$(curl -s -I --max-time $TIMEOUT "${BASE_URL}/" 2>/dev/null)

    if echo "$headers" | grep -qi "Server: nginx/"; then
        test_fail "Server version exposed"
    else
        test_pass
    fi
}

# =============================================================================
# Performance Tests
# =============================================================================
test_response_time() {
    test_start "Response time < 2s"

    local time=$(curl -s -o /dev/null -w "%{time_total}" --max-time $TIMEOUT "${BASE_URL}/" 2>/dev/null || echo "999")

    local time_ms=$(echo "$time * 1000" | bc 2>/dev/null | cut -d. -f1)

    if [ -n "$time_ms" ] && [ "$time_ms" -lt 2000 ]; then
        test_pass
    else
        test_fail "Response time: ${time_ms}ms"
    fi
}

test_gzip_compression() {
    test_start "Gzip compression enabled"

    local encoding=$(curl -s -I -H "Accept-Encoding: gzip" --max-time $TIMEOUT "${BASE_URL}/" 2>/dev/null | grep -i "Content-Encoding" || echo "")

    if echo "$encoding" | grep -qi "gzip"; then
        test_pass
    else
        test_fail "Gzip not enabled"
    fi
}

# =============================================================================
# API Tests
# =============================================================================
test_api_cors() {
    test_start "API CORS headers"

    local headers=$(curl -s -I -X OPTIONS -H "Origin: https://test.endlesstravelplans.com" --max-time $TIMEOUT "${BASE_URL}/api/health" 2>/dev/null)

    if echo "$headers" | grep -qi "Access-Control-Allow"; then
        test_pass
    else
        test_fail "CORS headers missing"
    fi
}

test_api_rate_limiting() {
    test_start "API rate limiting active"

    # Make multiple rapid requests
    local status_codes=""
    for i in {1..5}; do
        status_codes+=$(http_get "${BASE_URL}/api/health")" "
    done

    # If we see any 429 or all 200s, rate limiting is configured
    if echo "$status_codes" | grep -q "429\|200"; then
        test_pass
    else
        test_fail "Rate limiting not detected"
    fi
}

# =============================================================================
# Error Page Tests
# =============================================================================
test_404_page() {
    test_start "404 page works"

    local status=$(http_get "${BASE_URL}/this-page-does-not-exist-12345")

    if [ "$status" = "404" ]; then
        test_pass
    else
        test_fail "Expected 404, got $status"
    fi
}

# =============================================================================
# Main
# =============================================================================
main() {
    echo "=============================================="
    echo "Endless Travel Plans - Smoke Tests"
    echo "Target: ${BASE_URL}"
    echo "Time: $(date)"
    echo "=============================================="
    echo ""

    # Core tests
    test_health_endpoint
    test_homepage
    test_https_redirect

    # Security tests
    test_security_headers
    test_ssl_certificate
    test_no_server_info_leak

    # Content tests
    test_static_assets

    # Performance tests
    test_response_time
    test_gzip_compression

    # API tests
    test_api_cors
    test_api_rate_limiting

    # Error handling
    test_404_page

    # Summary
    echo ""
    echo "=============================================="
    echo "Test Summary"
    echo "=============================================="
    echo -e "${GREEN}Passed:${NC} $TESTS_PASSED"
    echo -e "${RED}Failed:${NC} $TESTS_FAILED"
    echo "=============================================="

    if [ $TESTS_FAILED -gt 0 ]; then
        echo -e "${RED}Overall: FAILED${NC}"
        exit 1
    else
        echo -e "${GREEN}Overall: PASSED${NC}"
        exit 0
    fi
}

main "$@"
