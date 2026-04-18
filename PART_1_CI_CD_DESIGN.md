# Part 1: Deployment & CI/CD Design

## 1. Branching Strategy

### Git Flow Implementation

```
main (production)
  ↑
  └─ release/v1.x.x (staging)
       ↑
       └─ develop (QA)
            ↑
            └─ feature/*, bugfix/*, hotfix/* (developer branches)
```

### Branch-to-Environment Mapping

| Branch Pattern | Environment | Deployment | Requirements |
|---|---|---|---|
| `main` | **Production** | Auto-deploy | Requires code review, 2 approvals |
| `release/v*` | **Staging** | Auto-deploy | Must be PR from develop |
| `develop` | **QA** | Auto-deploy on merge | Feature branches merge here first |
| `feature/*`, `bugfix/*` | **Development** | Manual testing | Creates PR to develop |
| `hotfix/*` | **Production** | Direct to main | For critical prod fixes only |

### Safety Mechanisms to Prevent Accidental Production Deployments

1. **Branch Protection Rules** (GitHub/GitLab)
   - Require code reviews before merge to `main`
   - Require at least 2 approvals for `main`
   - Restrict who can push to `main`
   - Require CI/CD checks to pass

2. **Manual Approval Gate**
   - Production deployments require manual approval in Jenkins
   - Separate approval team for prod changes
   - Approval requires explicit version number confirmation

3. **Tagging Strategy**
   - All production releases must be tagged: `v1.2.3`
   - Tags trigger production deployment pipeline
   - Prevents accidental main branch merges

4. **Environment-specific Credentials**
   - Prod credentials stored separately with restricted access
   - Different IAM roles for different environments

---

## 2. Jenkins Pipeline Design

### High-Level Pipeline Stages

```
┌─────────────────────────────────────────────────────────┐
│ 1. TRIGGER (GitHub webhook)                              │
├─────────────────────────────────────────────────────────┤
│ 2. CHECKOUT (Clone repo)                                 │
├─────────────────────────────────────────────────────────┤
│ 3. BUILD                                                 │
│    └─ Compile Spring Boot app                           │
│    └─ Run unit tests                                    │
│    └─ Code quality checks (SonarQube)                   │
├─────────────────────────────────────────────────────────┤
│ 4. ARTIFACTS                                             │
│    └─ Build Docker image                                │
│    └─ Push to GCR (Google Container Registry)          │
├─────────────────────────────────────────────────────────┤
│ 5. INTEGRATION TESTS                                     │
│    └─ Run against test MongoDB                          │
│    └─ API endpoint validation                           │
├─────────────────────────────────────────────────────────┤
│ 6. DEPLOY TO ENVIRONMENT                                │
│    └─ QA: Auto-deploy on develop merge                 │
│    └─ Staging: Auto-deploy on release/* merge          │
│    └─ Prod: Manual approval required                   │
├─────────────────────────────────────────────────────────┤
│ 7. SMOKE TESTS                                           │
│    └─ Health check endpoints                           │
│    └─ Database connectivity                            │
├─────────────────────────────────────────────────────────┤
│ 8. NOTIFY                                                │
│    └─ Slack/Email notifications                        │
└─────────────────────────────────────────────────────────┘
```

### PR vs Merge Workflows

#### On Pull Request (PR Created)
```
✓ Build application
✓ Run tests
✓ Code quality checks
✓ Build Docker image
✗ NO deployment
✓ Report status to GitHub
```

**Actions:**
- GitHub shows build status
- Comments with test results
- Links to build artifacts
- Blocks merge if checks fail

#### On Merge (PR Merged)
```
✓ All PR checks already passed
✓ Merge to target branch
✓ Auto-deploy to corresponding environment
✓ Run smoke tests
✓ Send notifications
```

**Environment-Specific Actions:**

- **develop → QA**
  - Auto-deploy immediately
  - QA team tests new features
  
- **release/* → Staging**
  - Auto-deploy immediately
  - Staging for UAT/client testing
  
- **main (via tag) → Production**
  - Manual approval required
  - Requires explicit version confirmation
  - Blue/Green deployment

---

## 3. Rollback Strategy

### Automatic Rollback (On Deployment Failure)

**Triggers:**
- Health check fails (3 consecutive failures)
- High error rate detected (>5% errors)
- Response time exceeds threshold (>2s p95)
- Pod crashes during deployment

**Process:**
```
Deployment Failed
    ↓
Automatic Trigger Rollback
    ↓
Revert to Previous Stable Version
    ↓
Run Health Checks
    ↓
Alert Operations Team
```

**Implementation:**
```bash
if [ $deployment_status -ne 0 ]; then
  kubectl rollout undo deployment/sync-service -n $ENVIRONMENT
  send_alert "Deployment failed - Rolled back to previous version"
fi
```

### Manual Rollback

**Command:**
```bash
kubectl rollout undo deployment/sync-service -n qa --to-revision=3
kubectl rollout undo deployment/sync-service -n staging --to-revision=5
kubectl rollout undo deployment/sync-service -n prod --to-revision=12
```

**Verification:**
```bash
kubectl rollout status deployment/sync-service -n prod
kubectl get pods -n prod
```

### Rollback Approval

| Environment | Approval Required | Process |
|---|---|---|
| QA | Optional | Dev can rollback immediately |
| Staging | Yes (1 approval) | 15-min window, then auto-approved |
| Production | Yes (2 approvals) | Requires explicit version to restore |

---

## 4. Configuration Management

### Environment-Specific Configurations

**File Structure:**
```
config/
├── qa.env
├── staging.env
└── prod.env
```

**Example: qa.env**
```properties
# Application Settings
APP_NAME=sync-service
APP_ENVIRONMENT=qa
APP_LOG_LEVEL=DEBUG

# Database
MONGO_URI=mongodb+srv://qa-user@qa-cluster.gcp.mongodb.net/sync-db-qa?retryWrites=true
MONGO_DB_NAME=sync-db-qa
MONGO_POOL_SIZE=20

# API Configuration
API_PORT=8080
API_TIMEOUT=30s

# Feature Flags
FEATURE_NEW_SYNC_ALGORITHM=true
FEATURE_ASYNC_PROCESSING=true

# Monitoring
METRICS_ENABLED=true
METRICS_PORT=9090
```

**Example: prod.env**
```properties
APP_NAME=sync-service
APP_ENVIRONMENT=production
APP_LOG_LEVEL=INFO

MONGO_DB_NAME=sync-db-prod
MONGO_POOL_SIZE=100

API_PORT=8080
API_TIMEOUT=60s

FEATURE_NEW_SYNC_ALGORITHM=false
FEATURE_ASYNC_PROCESSING=true

METRICS_ENABLED=true
METRICS_PORT=9090
```

### Configuration Injection Methods

#### Method 1: ConfigMap (for non-sensitive data)
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: sync-service-config
  namespace: prod
data:
  APP_ENVIRONMENT: production
  APP_LOG_LEVEL: INFO
  METRICS_ENABLED: "true"
```

#### Method 2: Kubernetes Secrets (for sensitive data)
```bash
kubectl create secret generic sync-service-secrets \
  --from-literal=MONGO_URI=$MONGO_URI \
  --from-literal=API_KEY=$API_KEY \
  -n prod
```

#### Method 3: Google Secret Manager (recommended)
```
projects/PROJECT_ID/secrets/sync-service-mongo-uri/versions/latest
projects/PROJECT_ID/secrets/sync-service-api-key/versions/latest
```

---

## 5. Secrets Handling

### Secrets Management Strategy

**Sensitive Data:**
- MongoDB credentials
- API keys
- Database passwords
- TLS certificates
- OAuth tokens

### Secret Storage (Recommended: Google Secret Manager)

**Why Google Secret Manager?**
- ✓ Native GCP integration
- ✓ Automatic rotation support
- ✓ Audit logging
- ✓ IAM-based access control
- ✓ Encryption at rest and in transit

**Creating a Secret:**
```bash
echo -n "mongodb+srv://user:pass@cluster.mongodb.net" | gcloud secrets create mongo-uri --data-file=-
```

**Accessing in Kubernetes Pod:**
```bash
gcloud secrets versions access latest --secret="mongo-uri"
```

**Kubernetes External Secrets Operator Integration:**
```yaml
apiVersion: external-secrets.io/v1beta1
kind: SecretStore
metadata:
  name: gcpsm-secret-store
spec:
  provider:
    gcpsm:
      projectID: "my-project-id"
      auth:
        workloadIdentity:
          clusterLocation: us-central1
          clusterName: production-gke
          serviceAccountRef:
            name: external-secrets-sa
---
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: sync-service-secrets
spec:
  refreshInterval: 1h
  secretStoreRef:
    name: gcpsm-secret-store
    kind: SecretStore
  target:
    name: sync-service-secrets
  data:
  - secretKey: mongo-uri
    remoteRef:
      key: mongo-uri
  - secretKey: api-key
    remoteRef:
      key: sync-service-api-key
```

### Jenkins Secret Handling

**Store secrets in Jenkins Credentials:**
```groovy
withCredentials([
  string(credentialsId: 'mongo-uri-prod', variable: 'MONGO_URI'),
  string(credentialsId: 'api-key-prod', variable: 'API_KEY')
]) {
  sh '''
    export MONGO_URI=$MONGO_URI
    export API_KEY=$API_KEY
    ./deploy.sh
  '''
}
```

---

## 6. Deployment Strategy: Blue/Green

### Why Blue/Green?

| Strategy | Downtime | Rollback | Complexity | Cost |
|---|---|---|---|---|
| **Blue/Green** | Zero | Instant | Medium | Higher |
| Rolling | ~Few seconds | Sequential | Low | Same |
| Recreate | Full service down | Moderate | Low | Same |

**We chose Blue/Green because:**
1. ✓ Zero downtime deployment
2. ✓ Instant rollback if issues detected
3. ✓ Easy to test before switching traffic
4. ✓ No user impact during deployment

### Blue/Green Implementation

```
BLUE ENVIRONMENT (Current Production)
├─ sync-service v1.2.3
├─ 5 replicas
└─ Receiving 100% traffic

GREEN ENVIRONMENT (New Version)
├─ Deployed in parallel
├─ sync-service v1.3.0
├─ 5 replicas
└─ NOT receiving traffic (yet)

Load Balancer
├─ 100% traffic → Blue
└─ 0% traffic → Green
```

### Deployment Flow

```
1. Deploy NEW VERSION to Green environment
   ↓
2. Run smoke tests on Green
   ↓
3. If tests pass: Proceed to traffic switch
   If tests fail: Delete Green, alert team
   ↓
4. Traffic switch: LB switches 100% → Green
   ↓
5. Monitor Green for 5 minutes
   ↓
6. If stable: Keep Green, clean up Blue
   If issues: Switch back to Blue (instant rollback)
   ↓
7. Old Blue becomes new Green for next deployment
```

### Implementation with Kubernetes

**Current Production (Blue):**
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: sync-service-blue
  namespace: prod
spec:
  replicas: 5
  selector:
    matchLabels:
      app: sync-service
      version: blue
  template:
    metadata:
      labels:
        app: sync-service
        version: blue
    spec:
      containers:
      - name: sync-service
        image: gcr.io/my-project/sync-service:v1.2.3
        ports:
        - containerPort: 8080
```

**New Version (Green):**
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: sync-service-green
  namespace: prod
spec:
  replicas: 5
  selector:
    matchLabels:
      app: sync-service
      version: green
  template:
    metadata:
      labels:
        app: sync-service
        version: green
    spec:
      containers:
      - name: sync-service
        image: gcr.io/my-project/sync-service:v1.3.0
```

**Load Balancer Service (Routes Traffic):**
```yaml
apiVersion: v1
kind: Service
metadata:
  name: sync-service-lb
  namespace: prod
spec:
  type: LoadBalancer
  selector:
    app: sync-service
    version: blue  # ← This label switches between blue/green
  ports:
  - protocol: TCP
    port: 80
    targetPort: 8080
```

**Traffic Switch Script:**
```bash
#!/bin/bash
# Switch traffic from Blue to Green

NAMESPACE="prod"
SERVICE="sync-service-lb"

# Check Green is healthy
kubectl rollout status deployment/sync-service-green -n $NAMESPACE

# Run smoke tests against Green
./health-check.sh sync-service-green

# Switch traffic
kubectl patch service $SERVICE -n $NAMESPACE -p '{"spec":{"selector":{"version":"green"}}}'

# Monitor for 5 minutes
sleep 300

# Verify stability
if kubectl get deployment sync-service-green -n $NAMESPACE -o jsonpath='{.status.conditions[?(@.type=="Available")].status}' | grep -q True; then
  echo "✓ Green deployment stable - switching permanent"
  # Scale down Blue
  kubectl scale deployment sync-service-blue --replicas=0 -n $NAMESPACE
else
  echo "✗ Green deployment failed - rolling back"
  kubectl patch service $SERVICE -n $NAMESPACE -p '{"spec":{"selector":{"version":"blue"}}}'
  exit 1
fi
```

### Zero/Minimal Downtime Approach

**Key Techniques:**

1. **Connection Draining**
   - Give existing connections 30 seconds to complete
   - New connections route to Green
   
2. **Pod Disruption Budget**
   ```yaml
   apiVersion: policy/v1
   kind: PodDisruptionBudget
   metadata:
     name: sync-service-pdb
   spec:
     minAvailable: 3  # Keep 3 pods running always
     selector:
       matchLabels:
         app: sync-service
   ```

3. **Graceful Shutdown**
   ```properties
   server.shutdown=graceful
   spring.lifecycle.timeout-per-shutdown-phase=30s
   ```

4. **Health Checks**
   - Liveness probe: Restart unhealthy pods
   - Readiness probe: Remove unhealthy pods from load balancer
   - Startup probe: Wait for app initialization

---

## Summary

This CI/CD design ensures:
- ✅ Safe production deployments with multiple safeguards
- ✅ Automated testing and validation
- ✅ Zero-downtime deployments via Blue/Green
- ✅ Quick rollback capability
- ✅ Secure secrets management
- ✅ Environment isolation
- ✅ Audit trail for compliance
