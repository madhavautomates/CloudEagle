#!/bin/bash
#
# Rollback Script - Rollback sync-service deployment
# Usage: ./rollback.sh [environment] [--to-revision N]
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
REVISION="${2:-}"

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

# Validate environment
if [[ ! "$ENVIRONMENT" =~ ^(qa|staging|prod)$ ]]; then
    log_error "Invalid environment: $ENVIRONMENT"
    exit 1
fi

# Connect to GKE
log_info "Connecting to GKE cluster..."
gcloud container clusters get-credentials "${GKE_CLUSTER_NAME}" \
    --zone "${GKE_ZONE}" \
    --project "${GCP_PROJECT_ID}"
log_success "Connected"

# Get rollout history
log_info "Fetching deployment history..."
kubectl rollout history deployment/${APP_NAME} -n "${ENVIRONMENT}"

# Determine revision to rollback to
if [[ -z "$REVISION" ]]; then
    log_info "Rolling back to previous version..."
    REVISION_ARG=""
else
    log_warning "Rolling back to specific revision: ${REVISION}"
    REVISION_ARG="--to-revision=${REVISION}"
fi

# Confirm rollback
if [[ "$ENVIRONMENT" == "prod" ]]; then
    log_warning "🔴 PRODUCTION ROLLBACK - Please confirm:"
    read -p "Type 'ROLLBACK' to proceed: " confirmation
    if [[ "$confirmation" != "ROLLBACK" ]]; then
        log_error "Rollback cancelled"
        exit 1
    fi
fi

# Execute rollback
log_info "Executing rollback for ${APP_NAME} in ${ENVIRONMENT}..."
kubectl rollout undo deployment/${APP_NAME} ${REVISION_ARG} -n "${ENVIRONMENT}"

# Wait for rollback
log_info "Waiting for rollback to complete..."
kubectl rollout status deployment/${APP_NAME} -n "${ENVIRONMENT}" --timeout=5m
log_success "Rollback successful!"

# Verify pods
log_info "Verifying pods..."
kubectl get pods -n "${ENVIRONMENT}" -l "app=${APP_NAME}"

# Health check
log_info "Running health checks..."
POD_NAME=$(kubectl get pods -n "${ENVIRONMENT}" -l "app=${APP_NAME}" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)

if [[ -n "$POD_NAME" ]]; then
    kubectl port-forward -n "${ENVIRONMENT}" "pod/${POD_NAME}" 8080:8080 &
    PF_PID=$!
    sleep 2
    
    if curl -s http://localhost:8080/actuator/health | grep -q '"status":"UP"'; then
        log_success "Health check passed"
    else
        log_warning "Health check may have failed"
    fi
    
    kill $PF_PID 2>/dev/null || true
fi

log_success "✓ Rollback completed successfully"
