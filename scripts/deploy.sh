#!/bin/bash
#
# Deployment Script - Deploy sync-service to GKE
# Usage: ./deploy.sh [environment] [version]
#

set -euo pipefail

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
GCP_PROJECT_ID="${GCP_PROJECT_ID:-cloudeagle-project-id}"
GKE_CLUSTER_NAME="${GKE_CLUSTER_NAME:-production-gke}"
GKE_ZONE="${GKE_ZONE:-us-central1-a}"
DOCKER_REGISTRY="gcr.io"
APP_NAME="sync-service"
DOCKER_IMAGE="${DOCKER_REGISTRY}/${GCP_PROJECT_ID}/${APP_NAME}"

# Parse arguments
ENVIRONMENT="${1:-qa}"
VERSION="${2:-latest}"

# Validate environment
if [[ ! "$ENVIRONMENT" =~ ^(qa|staging|prod)$ ]]; then
    echo -e "${RED}✗ Invalid environment: $ENVIRONMENT${NC}"
    echo "  Supported: qa, staging, prod"
    exit 1
fi

# Function to print colored output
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

# Main deployment function
deploy() {
    log_info "Starting deployment of ${APP_NAME}:${VERSION} to ${ENVIRONMENT}"
    
    # Setup GKE credentials
    log_info "Connecting to GKE cluster: ${GKE_CLUSTER_NAME}"
    gcloud container clusters get-credentials "${GKE_CLUSTER_NAME}" \
        --zone "${GKE_ZONE}" \
        --project "${GCP_PROJECT_ID}"
    log_success "Connected to GKE cluster"
    
    # Create namespace if not exists
    log_info "Ensuring namespace '${ENVIRONMENT}' exists..."
    kubectl create namespace "${ENVIRONMENT}" --dry-run=client -o yaml | kubectl apply -f -
    log_success "Namespace ready"
    
    # Create/Update secrets from Google Secret Manager
    log_info "Creating secrets from Google Secret Manager..."
    create_secrets
    
    # Create ConfigMap
    log_info "Creating ConfigMap..."
    kubectl create configmap "${APP_NAME}-config" \
        --from-env-file="config/${ENVIRONMENT}.env" \
        --namespace="${ENVIRONMENT}" \
        --dry-run=client -o yaml | kubectl apply -f -
    log_success "ConfigMap created/updated"
    
    # Prepare deployment file
    log_info "Preparing deployment file for ${ENVIRONMENT}..."
    
    # Set replicas based on environment
    case "$ENVIRONMENT" in
        qa)
            REPLICAS=2
            MIN_REPLICAS=2
            MAX_REPLICAS=5
            ;;
        staging)
            REPLICAS=3
            MIN_REPLICAS=3
            MAX_REPLICAS=8
            ;;
        prod)
            REPLICAS=5
            MIN_REPLICAS=3
            MAX_REPLICAS=10
            ;;
    esac
    
    # Create deployment manifest
    cat kubernetes/deployment-template.yaml | \
        sed "s|NAMESPACE_PLACEHOLDER|${ENVIRONMENT}|g" | \
        sed "s|REPLICAS_PLACEHOLDER|${REPLICAS}|g" | \
        sed "s|MIN_REPLICAS_PLACEHOLDER|${MIN_REPLICAS}|g" | \
        sed "s|MAX_REPLICAS_PLACEHOLDER|${MAX_REPLICAS}|g" | \
        sed "s|ENVIRONMENT_PLACEHOLDER|${ENVIRONMENT}|g" | \
        sed "s|REPLACE_WITH_PROJECT|${GCP_PROJECT_ID}|g" | \
        sed "s|REPLACE_WITH_VERSION|${VERSION}|g" > "/tmp/${APP_NAME}-${ENVIRONMENT}-deployment.yaml"
    
    # Apply deployment
    log_info "Deploying to ${ENVIRONMENT}..."
    kubectl apply -f "/tmp/${APP_NAME}-${ENVIRONMENT}-deployment.yaml"
    
    # Wait for rollout
    log_info "Waiting for deployment rollout (this may take a few minutes)..."
    kubectl rollout status "deployment/${APP_NAME}" \
        --namespace="${ENVIRONMENT}" \
        --timeout=5m
    log_success "Deployment successful!"
    
    # Verify pods are running
    log_info "Verifying pods..."
    kubectl get pods -n "${ENVIRONMENT}" -l "app=${APP_NAME}"
    
    # Port forward test (optional)
    if [[ "${ENVIRONMENT}" == "qa" || "${ENVIRONMENT}" == "staging" ]]; then
        log_info "Testing service accessibility..."
        test_service_health
    fi
    
    log_success "✓ Deployment to ${ENVIRONMENT} completed successfully"
}

# Create secrets from Google Secret Manager
create_secrets() {
    # Check if secrets already exist
    if kubectl get secret "${APP_NAME}-secrets" -n "${ENVIRONMENT}" &>/dev/null; then
        log_warning "Secrets already exist. Skipping creation..."
        return
    fi
    
    log_info "Fetching secrets from Google Secret Manager..."
    
    # Fetch secrets
    MONGO_URI=$(gcloud secrets versions access latest --secret="${APP_NAME}-mongo-uri" 2>/dev/null || echo "")
    API_KEY=$(gcloud secrets versions access latest --secret="${APP_NAME}-api-key" 2>/dev/null || echo "")
    JWT_SECRET=$(gcloud secrets versions access latest --secret="${APP_NAME}-jwt-secret" 2>/dev/null || echo "")
    
    if [[ -z "$MONGO_URI" ]]; then
        log_error "MongoDB URI not found in Secret Manager"
        exit 1
    fi
    
    # Create Kubernetes secret
    kubectl create secret generic "${APP_NAME}-secrets" \
        --from-literal="mongo-uri=${MONGO_URI}" \
        --from-literal="api-key=${API_KEY}" \
        --from-literal="jwt-secret=${JWT_SECRET}" \
        --namespace="${ENVIRONMENT}" \
        --dry-run=client -o yaml | kubectl apply -f -
    
    log_success "Secrets created/updated"
}

# Test service health
test_service_health() {
    POD_NAME=$(kubectl get pods -n "${ENVIRONMENT}" -l "app=${APP_NAME}" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
    
    if [[ -z "$POD_NAME" ]]; then
        log_warning "No pods found to test"
        return
    fi
    
    log_info "Testing pod: ${POD_NAME}"
    
    # Port forward
    kubectl port-forward -n "${ENVIRONMENT}" "pod/${POD_NAME}" 8080:8080 &
    PF_PID=$!
    sleep 2
    
    # Health check
    if curl -s http://localhost:8080/actuator/health | grep -q '"status":"UP"'; then
        log_success "Health check passed"
    else
        log_warning "Health check may have failed (pod might still be starting)"
    fi
    
    kill $PF_PID 2>/dev/null || true
}

# Cleanup function
cleanup() {
    log_info "Cleaning up temporary files..."
    rm -f "/tmp/${APP_NAME}-${ENVIRONMENT}-deployment.yaml"
}

# Main execution
main() {
    log_info "═══════════════════════════════════════════════════════════"
    log_info "  Deployment Summary"
    log_info "═══════════════════════════════════════════════════════════"
    log_info "Application: ${APP_NAME}"
    log_info "Version: ${VERSION}"
    log_info "Environment: ${ENVIRONMENT}"
    log_info "Image: ${DOCKER_IMAGE}:${VERSION}"
    log_info "GKE Cluster: ${GKE_CLUSTER_NAME}"
    log_info "GCP Project: ${GCP_PROJECT_ID}"
    log_info "═══════════════════════════════════════════════════════════"
    
    # Confirm deployment (only for prod)
    if [[ "$ENVIRONMENT" == "prod" ]]; then
        log_warning "🔴 PRODUCTION DEPLOYMENT - Please confirm:"
        read -p "Type 'DEPLOY' to proceed: " confirmation
        if [[ "$confirmation" != "DEPLOY" ]]; then
            log_error "Deployment cancelled"
            exit 1
        fi
    fi
    
    # Execute deployment
    deploy
    
    # Cleanup
    cleanup
    
    log_success "═══════════════════════════════════════════════════════════"
    log_success "All done! Your ${APP_NAME} is deployed to ${ENVIRONMENT}"
    log_success "═══════════════════════════════════════════════════════════"
}

# Error handler
trap 'log_error "Script failed at line $LINENO"; exit 1' ERR

# Execute main function
main "$@"
