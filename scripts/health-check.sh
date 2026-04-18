#!/bin/bash
#
# Health Check Script - Verify sync-service health
# Usage: ./health-check.sh [environment] [deployment_name]
#

set -euo pipefail

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
GCP_PROJECT_ID="${GCP_PROJECT_ID:-cloudeagle-project-id}"
GKE_CLUSTER_NAME="${GKE_CLUSTER_NAME:-production-gke}"
GKE_ZONE="${GKE_ZONE:-us-central1-a}"
APP_NAME="sync-service"

# Parse arguments
ENVIRONMENT="${1:-qa}"
DEPLOYMENT="${2:-${APP_NAME}}"

# Logging functions
log_info() {
    echo -e "${BLUE}ℹ ${1}${NC}"
}

log_success() {
    echo -e "${GREEN}✓ ${1}${NC}"
}

log_warning() {
    echo -e "${YELLOW}⚠ ${1}${NC}"
}

log_error() {
    echo -e "${RED}✗ ${1}${NC}"
}

# Connect to GKE
log_info "Connecting to GKE cluster..."
gcloud container clusters get-credentials "${GKE_CLUSTER_NAME}" \
    --zone "${GKE_ZONE}" \
    --project "${GCP_PROJECT_ID}"
log_success "Connected"

# Health check function
run_health_checks() {
    local total_checks=0
    local passed_checks=0
    
    log_info "Running health checks for ${DEPLOYMENT} in ${ENVIRONMENT}..."
    
    # Check 1: Deployment exists
    log_info "[1/5] Checking deployment exists..."
    if kubectl get deployment "${DEPLOYMENT}" -n "${ENVIRONMENT}" &>/dev/null; then
        log_success "Deployment exists"
        ((passed_checks++))
    else
        log_error "Deployment not found"
    fi
    ((total_checks++))
    
    # Check 2: Pods are running
    log_info "[2/5] Checking pods are running..."
    RUNNING_PODS=$(kubectl get pods -n "${ENVIRONMENT}" -l "app=${APP_NAME}" --field-selector=status.phase=Running -o json | jq '.items | length')
    DESIRED_REPLICAS=$(kubectl get deployment "${DEPLOYMENT}" -n "${ENVIRONMENT}" -o jsonpath='{.spec.replicas}')
    
    if [[ $RUNNING_PODS -ge $DESIRED_REPLICAS ]]; then
        log_success "All pods running: ${RUNNING_PODS}/${DESIRED_REPLICAS}"
        ((passed_checks++))
    else
        log_warning "Not all pods running: ${RUNNING_PODS}/${DESIRED_REPLICAS}"
    fi
    ((total_checks++))
    
    # Check 3: No pod restarts
    log_info "[3/5] Checking pod restart count..."
    MAX_RESTARTS=$(kubectl get pods -n "${ENVIRONMENT}" -l "app=${APP_NAME}" -o jsonpath='{.items[*].status.containerStatuses[*].restartCount}' | tr ' ' '\n' | sort -rn | head -1)
    
    if [[ ${MAX_RESTARTS:-0} -lt 3 ]]; then
        log_success "Pod restart count acceptable: ${MAX_RESTARTS:-0}"
        ((passed_checks++))
    else
        log_warning "High restart count detected: ${MAX_RESTARTS}"
    fi
    ((total_checks++))
    
    # Check 4: Service endpoints
    log_info "[4/5] Checking service endpoints..."
    ENDPOINTS=$(kubectl get service "${APP_NAME}-lb" -n "${ENVIRONMENT}" -o jsonpath='{.status.loadBalancer.ingress[*].ip}' 2>/dev/null || echo "")
    
    if [[ -n "$ENDPOINTS" ]]; then
        log_success "Service has endpoints: $ENDPOINTS"
        ((passed_checks++))
    else
        log_warning "Service endpoints not yet assigned"
    fi
    ((total_checks++))
    
    # Check 5: Pod health endpoints
    log_info "[5/5] Checking pod health endpoints..."
    POD_NAME=$(kubectl get pods -n "${ENVIRONMENT}" -l "app=${APP_NAME}" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
    
    if [[ -n "$POD_NAME" ]]; then
        kubectl port-forward -n "${ENVIRONMENT}" "pod/${POD_NAME}" 8080:8080 >/dev/null 2>&1 &
        PF_PID=$!
        sleep 2
        
        HEALTH_RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/actuator/health 2>/dev/null || echo "000")
        
        if [[ "$HEALTH_RESPONSE" == "200" ]]; then
            log_success "Health endpoint responding (HTTP $HEALTH_RESPONSE)"
            ((passed_checks++))
        else
            log_warning "Health endpoint returned HTTP $HEALTH_RESPONSE"
        fi
        
        kill $PF_PID 2>/dev/null || true
    else
        log_warning "No pods available to test"
    fi
    ((total_checks++))
    
    # Summary
    log_info "═════════════════════════════════════════"
    log_info "Health Check Summary"
    log_info "═════════════════════════════════════════"
    log_info "Total Checks: ${total_checks}"
    log_info "Passed: ${passed_checks}"
    log_info "Failed: $((total_checks - passed_checks))"
    log_info "═════════════════════════════════════════"
    
    if [[ $passed_checks -eq $total_checks ]]; then
        log_success "All health checks passed!"
        return 0
    else
        log_warning "Some health checks failed or warnings present"
        return 1
    fi
}

# Display pod details
show_pod_details() {
    log_info "Pod Details:"
    kubectl get pods -n "${ENVIRONMENT}" -l "app=${APP_NAME}" -o wide
    
    log_info "\nDeployment Status:"
    kubectl get deployment "${DEPLOYMENT}" -n "${ENVIRONMENT}"
    
    log_info "\nRecent Events:"
    kubectl get events -n "${ENVIRONMENT}" --sort-by='.lastTimestamp' | tail -10
}

# Main execution
log_info "╔═════════════════════════════════════════╗"
log_info "║   Sync-Service Health Check Tool       ║"
log_info "╚═════════════════════════════════════════╝"

log_info "Environment: ${ENVIRONMENT}"
log_info "Deployment: ${DEPLOYMENT}"

run_health_checks
HEALTH_STATUS=$?

show_pod_details

exit $HEALTH_STATUS
