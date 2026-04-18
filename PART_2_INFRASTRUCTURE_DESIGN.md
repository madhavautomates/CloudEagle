# Part 2: Infrastructure Design

## 1. Compute Choice: GKE (Google Kubernetes Engine)

### Evaluated Options

| Criteria | GKE (Kubernetes) | Compute Engine (VMs) | Cloud Run (Serverless) |
|---|---|---|---|
| **Scaling** | Auto-scaling (0-N pods) | Manual or VMs instance groups | Auto-scaling (0 to auto) |
| **Cost** | Moderate - pay for nodes | Fixed node cost + management | Per-request pricing (cheap) |
| **Complexity** | High (K8s learning curve) | Low (familiar VMs) | Very Low (serverless) |
| **Startup Time** | Seconds (warm pods) | Minutes (boot) | Cold starts (~1-2s) |
| **Flexibility** | Very High (full control) | High (complete access) | Limited (constraints) |
| **Stateful Apps** | ✓ Yes (StatefulSets) | ✓ Yes (easy) | ✗ No (stateless only) |
| **Custom Ports** | ✓ Yes | ✓ Yes | Limited (8080 only) |
| **Deployment Updates** | ✓ Zero-downtime (rolling) | Requires manual orchestration | Instant (zero-downtime) |
| **Monitoring** | ✓ Native (Cloud Monitoring) | ✓ Native | ✓ Native |

### Why GKE? (Justification)

**Selected: GKE (Kubernetes)**

**Reasons:**

1. **Auto-scaling for Cost Optimization**
   - Startup phase → Scale down to 1-2 nodes
   - Growth phase → Auto-scale based on demand
   - Peak hours → Scale up to handle traffic
   - Off-peak → Scale down to save costs

2. **Flexibility for Enterprise Features**
   - Multi-environment deployments (QA, Staging, Prod)
   - Blue/Green deployments
   - Canary deployments (future)
   - Custom networking and security policies

3. **Production-Grade Features**
   - Stateful services support
   - Persistent volumes for data
   - Service mesh integration (Istio - future)
   - Advanced traffic routing

4. **Cost Efficiency (despite complexity)**
   - Optimized node utilization
   - Preemptible nodes for non-critical workloads
   - Workload identity (no need for service account keys)
   - Resource limits prevent runaway costs

5. **Operational Excellence**
   - Managed Kubernetes (GKE handles master)
   - Integrated logging and monitoring
   - Automatic patching and updates
   - Network policies for security

**Startup Constraint Strategy:**
- Start with small cluster: 1-2 nodes
- Use preemptible nodes for cost savings (70% cheaper)
- Auto-scaling triggers at 70% CPU utilization
- Can scale to 10+ nodes as user base grows

---

## 2. Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                     GCP Project                              │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │          VPC (Virtual Private Cloud)                 │   │
│  │  10.0.0.0/16 (auto-scaling IP range)                │   │
│  │                                                        │   │
│  │  ┌────────────────────────────────────────────────┐  │   │
│  │  │     GKE Cluster (us-central1)                  │  │   │
│  │  │  - Node Pool: Standard (auto-scaling 1-10)    │  │   │
│  │  │  - Node Pool: Preemptible (cost optimization) │  │   │
│  │  │                                                │  │   │
│  │  │  Namespaces:                                  │  │   │
│  │  │  ├─ qa (dev cluster)                         │  │   │
│  │  │  ├─ staging (test cluster)                   │  │   │
│  │  │  └─ prod (production cluster)                │  │   │
│  │  │                                                │  │   │
│  │  │  Services & Deployments:                      │  │   │
│  │  │  ├─ sync-service (5 replicas in prod)        │  │   │
│  │  │  ├─ NATS messaging (optional)                │  │   │
│  │  │  └─ Prometheus (monitoring)                  │  │   │
│  │  └────────────────────────────────────────────────┘  │   │
│  │                                                        │   │
│  │  ┌────────────────────────────────────────────────┐  │   │
│  │  │         Ingress (HTTPS Load Balancer)         │  │   │
│  │  │  - SSL/TLS termination                        │  │   │
│  │  │  - URL routing                                │  │   │
│  │  │  - Rate limiting                              │  │   │
│  │  └────────────────────────────────────────────────┘  │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │    Cloud SQL (PostgreSQL for metadata - optional)    │   │
│  │    - Automated backups                              │   │
│  │    - High availability (Multi-zone)                 │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  MongoDB Atlas (managed outside GCP)                 │   │
│  │  - Atlas Cluster (M10: 1 primary + 2 replicas)      │   │
│  │  - Automatic backups                                │   │
│  │  - VPC Peering to GKE VPC                           │   │
│  │  - Encryption at rest + in transit                  │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │         Cloud Logging & Cloud Monitoring            │   │
│  │  - Container logs automatically collected           │   │
│  │  - Metrics scraping (Prometheus)                    │   │
│  │  - Custom dashboards                               │   │
│  │  - Alert policies                                  │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │      Google Secret Manager                           │   │
│  │  - MongoDB connection strings                        │   │
│  │  - API keys                                          │   │
│  │  - TLS certificates                                 │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
└─────────────────────────────────────────────────────────────┘

                            ↓ (Internet)
                            
┌─────────────────────────────────────────────────────────────┐
│              Cloud CDN & DDoS Protection                     │
│            (Managed by Google Cloud Armor)                  │
└─────────────────────────────────────────────────────────────┘
```

---

## 3. Networking Architecture

### VPC Configuration

```yaml
apiVersion: compute.cnrm.cloud.google.com/v1beta1
kind: ComputeNetwork
metadata:
  name: sync-service-vpc
spec:
  routingMode: REGIONAL
  autoCreateSubnetworks: false
---
apiVersion: compute.cnrm.cloud.google.com/v1beta1
kind: ComputeSubnetwork
metadata:
  name: gke-subnet
spec:
  network:
    name: sync-service-vpc
  ipCifdrRange: 10.0.0.0/24
  region: us-central1
  secondaryIpRange:
  - rangeName: pods
    ipCidrRange: 10.4.0.0/14    # Pod IP range
  - rangeName: services
    ipCidrRange: 10.0.0.0/20    # Service IP range
  privateIpGoogleAccess: true
```

### Ingress & Load Balancing

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: sync-service-ingress
  namespace: prod
  annotations:
    kubernetes.io/ingress.class: "gce"
    kubernetes.io/ingress.global-static-ip-name: "sync-service-ip"
    networking.gke.io/managed-certificates: "sync-service-cert"
    kubernetes.io/ingress.allow-http: "false"  # Force HTTPS
spec:
  rules:
  - host: "api.sync-service.com"
    http:
      paths:
      - path: "/*"
        pathType: ImplementationSpecific
        backend:
          service:
            name: sync-service-lb
            port:
              number: 80
---
apiVersion: networking.gke.io/v1
kind: ManagedCertificate
metadata:
  name: sync-service-cert
  namespace: prod
spec:
  domains:
  - api.sync-service.com
```

### Firewall Rules

```yaml
apiVersion: compute.cnrm.cloud.google.com/v1beta1
kind: ComputeFirewall
metadata:
  name: allow-https-ingress
spec:
  network:
    name: sync-service-vpc
  direction: INGRESS
  priority: 1000
  allowed:
  - IPProtocol: tcp
    ports:
    - "443"
    - "80"
  sourceRanges:
  - "0.0.0.0/0"
---
apiVersion: compute.cnrm.cloud.google.com/v1beta1
kind: ComputeFirewall
metadata:
  name: allow-internal
spec:
  network:
    name: sync-service-vpc
  direction: INGRESS
  priority: 1000
  allowed:
  - IPProtocol: tcp
  sourceRanges:
  - "10.0.0.0/8"  # Internal communication
```

---

## 4. MongoDB Hosting

### Option Analysis

| Aspect | Self-Hosted | Cloud SQL | Atlas (MongoDB) |
|---|---|---|---|
| **Management** | Full | Managed by GCP | Managed by MongoDB |
| **Backup** | Manual | Automatic | Automatic |
| **Scaling** | Manual | Semi-automatic | Automatic sharding |
| **Cost** | Low (but labor) | Moderate | Moderate |
| **HA Setup** | Complex | Easy | Easy |
| **Encryption** | Manual | Native | Native |

### Selected: MongoDB Atlas

**Why Atlas?**
1. ✓ Native MongoDB (not SQL variant)
2. ✓ Multi-region replication
3. ✓ Automatic backup (daily)
4. ✓ Point-in-time recovery
5. ✓ VPC peering to GKE
6. ✓ Monitoring dashboards
7. ✓ Security: IP allowlisting, TLS, encryption

### Atlas Configuration

```yaml
# terraform/atlas.tf
resource "mongodbatlas_cluster" "sync_service" {
  project_id             = var.atlas_project_id
  name                   = "sync-service-cluster"
  mongo_db_major_version = "5.0"
  
  # Cluster tier
  provider_name           = "GCP"
  provider_instance_size_name = "M10"  # 2GB RAM
  
  # High availability
  provider_region_name    = "NORTH_AMERICA"  # us-central1 equivalent
  num_shards              = 1
  replication_factor      = 3  # 1 primary + 2 replicas
  
  # Backup
  backup_enabled                  = true
  provisioned_backup_enabled      = true
  pit_enabled                     = true
  
  # Encryption
  encryption_at_rest_provider = "GCP"
  
  # Network
  tags {
    key   = "environment"
    value = "production"
  }
  tags {
    key   = "team"
    value = "devops"
  }
}

# VPC Peering
resource "mongodbatlas_network_peering" "gke_to_atlas" {
  project_id             = var.atlas_project_id
  container_id           = mongodbatlas_cluster.sync_service.container_id
  provider_name          = "GCP"
  gcp_project_id         = var.gcp_project_id
  network_name           = "sync-service-vpc"
}
```

### Connection String

```bash
# Store in Secret Manager
mongodb+srv://sync-service-user:PASSWORD@sync-service-cluster.qrlyf.gcp.mongodb.net/sync-db?retryWrites=true&w=majority
```

---

## 5. Secrets & IAM Management

### Google Secret Manager

```bash
# Create secrets
echo -n "mongodb+srv://user:pass@cluster.mongodb.net/db" | \
  gcloud secrets create mongo-uri --data-file=-

echo -n "sk_live_abc123def456" | \
  gcloud secrets create stripe-api-key --data-file=-

# Grant access
gcloud secrets add-iam-policy-binding mongo-uri \
  --member=serviceAccount:sync-service@project.iam.gserviceaccount.com \
  --role=roles/secretmanager.secretAccessor
```

### Service Accounts & IAM

```yaml
# Kubernetes Service Account
apiVersion: v1
kind: ServiceAccount
metadata:
  name: sync-service
  namespace: prod
---
# Workload Identity Binding (K8s SA → GCP SA)
apiVersion: iam.cnrm.cloud.google.com/v1beta1
kind: IAMServiceAccount
metadata:
  name: sync-service
  namespace: cnrm-system
spec:
  displayName: "sync-service"
---
# IAM Policy Binding
apiVersion: iam.cnrm.cloud.google.com/v1beta1
kind: IAMPolicy
metadata:
  name: sync-service-workload-identity
spec:
  resourceRef:
    apiVersion: iam.cnrm.cloud.google.com/v1beta1
    kind: IAMServiceAccount
    name: sync-service
  bindings:
  - role: roles/iam.workloadIdentityUser
    members:
    - serviceAccount:cloudeagle-project-id.svc.id.goog[prod/sync-service]
```

### IAM Roles

```bash
# Grant Secret Manager access
gcloud projects add-iam-policy-binding PROJECT_ID \
  --member=serviceAccount:sync-service@project.iam.gserviceaccount.com \
  --role=roles/secretmanager.secretAccessor

# Grant Cloud Logging write access
gcloud projects add-iam-policy-binding PROJECT_ID \
  --member=serviceAccount:sync-service@project.iam.gserviceaccount.com \
  --role=roles/logging.logWriter

# Grant Cloud Monitoring metric writer
gcloud projects add-iam-policy-binding PROJECT_ID \
  --member=serviceAccount:sync-service@project.iam.gserviceaccount.com \
  --role=roles/monitoring.metricWriter
```

---

## 6. Logging & Monitoring Stack

### Cloud Logging Configuration

**Automatic Collection:**
- All container stdout/stderr → Cloud Logging
- All pod logs searchable & queryable
- Retention: 30 days (configurable)

**Log Filtering:**
```bash
# View application logs
gcloud logging read "resource.type=k8s_container AND resource.labels.pod_name=sync-service-*" \
  --limit 50 \
  --format json

# Filter by severity
gcloud logging read "severity>=ERROR AND resource.type=k8s_container" \
  --limit 50

# View logs with stack trace
gcloud logging read "resource.type=k8s_container" \
  --format "value(jsonPayload.message, jsonPayload.stackTrace)"
```

### Cloud Monitoring (Metrics)

**Kubernetes Metrics (Automatic):**
- Node CPU, memory, disk
- Pod CPU, memory, network
- Container restart count
- PVC usage

**Application Metrics (via Prometheus):**
```yaml
apiVersion: v1
kind: Service
metadata:
  name: sync-service-metrics
  namespace: prod
  labels:
    app: sync-service
spec:
  ports:
  - name: metrics
    port: 9090
    targetPort: 9090
  selector:
    app: sync-service
---
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: sync-service
  namespace: prod
spec:
  selector:
    matchLabels:
      app: sync-service
  endpoints:
  - port: metrics
    interval: 30s
```

### Custom Dashboards

```python
# Create dashboard for sync-service
from google.cloud import monitoring_dashboard
import json

dashboard = {
    "displayName": "sync-service Production Dashboard",
    "mosaicLayout": {
        "columns": 12,
        "tiles": [
            {
                "width": 6,
                "height": 4,
                "widget": {
                    "title": "Request Rate (5min avg)",
                    "xyChart": {
                        "dataSets": [{
                            "timeSeriesQuery": {
                                "timeSeriesFilter": {
                                    "filter": 'resource.type="k8s_container" '
                                              'resource.labels.pod_name=~"sync-service-.*" '
                                              'metric.type="prometheus.googleapis.com/request_total"'
                                }
                            }
                        }]
                    }
                }
            },
            {
                "xPos": 6,
                "width": 6,
                "height": 4,
                "widget": {
                    "title": "P95 Latency (ms)",
                    "xyChart": {
                        "dataSets": [{
                            "timeSeriesQuery": {
                                "timeSeriesFilter": {
                                    "filter": 'metric.type="prometheus.googleapis.com/request_duration_seconds"'
                                }
                            }
                        }]
                    }
                }
            },
            {
                "yPos": 4,
                "width": 6,
                "height": 4,
                "widget": {
                    "title": "Error Rate (%)",
                    "xyChart": {
                        "dataSets": [{
                            "timeSeriesQuery": {
                                "timeSeriesFilter": {
                                    "filter": 'metric.type="prometheus.googleapis.com/request_errors_total"'
                                }
                            }
                        }]
                    }
                }
            },
            {
                "xPos": 6,
                "yPos": 4,
                "width": 6,
                "height": 4,
                "widget": {
                    "title": "Pod Resource Usage",
                    "xyChart": {
                        "dataSets": [{
                            "timeSeriesQuery": {
                                "timeSeriesFilter": {
                                    "filter": 'resource.type="k8s_pod"'
                                }
                            }
                        }]
                    }
                }
            }
        ]
    }
}

client = monitoring_dashboard.v1.DashboardsServiceClient()
project_name = f"projects/cloudeagle-project-id"
created_dashboard = client.create_dashboard(name=project_name, dashboard=dashboard)
```

### Alert Policies

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: sync-service-alerts
  namespace: prod
spec:
  groups:
  - name: sync-service
    interval: 30s
    rules:
    - alert: HighErrorRate
      expr: |
        (increase(request_errors_total[5m]) / increase(request_total[5m])) > 0.05
      for: 5m
      annotations:
        summary: "High error rate on sync-service (>5%)"
        description: "Error rate: {{ $value | humanizePercentage }}"
    
    - alert: HighLatency
      expr: |
        histogram_quantile(0.95, rate(request_duration_seconds_bucket[5m])) > 2
      for: 10m
      annotations:
        summary: "High P95 latency on sync-service (>2s)"
        description: "P95 latency: {{ $value | humanizeDuration }}"
    
    - alert: PodCrashing
      expr: |
        increase(container_last_seen{pod=~"sync-service.*"}[5m]) == 0
      for: 2m
      annotations:
        summary: "Pod {{ $labels.pod }} is crashing"
    
    - alert: NodeNotReady
      expr: |
        kube_node_status_condition{condition="Ready", status="true"} == 0
      for: 5m
      annotations:
        summary: "Node {{ $labels.node }} is not ready"
```

---

## 7. Auto-Scaling Configuration

### Horizontal Pod Autoscaler (HPA)

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: sync-service-hpa
  namespace: prod
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: sync-service
  minReplicas: 3
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 80
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 300
      policies:
      - type: Percent
        value: 50
        periodSeconds: 60
    scaleUp:
      stabilizationWindowSeconds: 60
      policies:
      - type: Percent
        value: 100
        periodSeconds: 30
```

### Node Auto-Scaling

```bash
# Create node pool with auto-scaling
gcloud container node-pools create auto-scaling-pool \
  --cluster=production-gke \
  --min-nodes=1 \
  --max-nodes=10 \
  --enable-autoscaling \
  --machine-type=n1-standard-2 \
  --disk-type=pd-ssd \
  --disk-size=50GB \
  --region=us-central1 \
  --project=cloudeagle-project-id

# Preemptible nodes pool (cost optimization)
gcloud container node-pools create preemptible-pool \
  --cluster=production-gke \
  --min-nodes=0 \
  --max-nodes=5 \
  --enable-autoscaling \
  --preemptible \
  --machine-type=n1-standard-2 \
  --region=us-central1 \
  --project=cloudeagle-project-id
```

---

## 8. Cost Optimization Strategy

### Current Estimate (Startup)
```
GKE Cluster:
  - 2 n1-standard-2 nodes (always-on)  = $120/month
  - Auto-scaling nodes (pay-as-needed) = ~$50/month
  
MongoDB Atlas:
  - M10 cluster (2GB, 3 replicas)      = $295/month
  
Networking/Ingress:
  - Load Balancer                      = $15/month
  - Data transfer                      = ~$10/month

Total: ~$490/month
```

### Cost Reduction Tips
1. **Use Preemptible Nodes**: 70% cheaper (~$35 vs $120/node-month)
2. **Reserved Instances**: 35% discount for 1-year commitment
3. **Committed Use Discounts**: 37% discount for 1-year commitment
4. **Downsize MongoDB**: Start with M5 (1GB) = $57/month
5. **Rightsizing**: Monitor actual usage, adjust node types

### Example: Budget Cluster (First Year)
```
GKE:
  - 1 n1-standard-1 node (prod)        = $25/month
  - 2 preemptible nodes (auto-scaling) = $35/month
  
MongoDB:
  - M5 shared tier                     = $57/month
  
Networking:
  - Ingress + data transfer            = $20/month

Total: ~$137/month (with room to grow)
```

---

## 9. Security Architecture

### Network Security

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: sync-service-deny-all
  namespace: prod
spec:
  podSelector:
    matchLabels:
      app: sync-service
  policyTypes:
  - Ingress
  - Egress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: sync-service-allow-traffic
  namespace: prod
spec:
  podSelector:
    matchLabels:
      app: sync-service
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: ingress-nginx
    ports:
    - protocol: TCP
      port: 8080
  egress:
  - to:
    - namespaceSelector: {}
    ports:
    - protocol: TCP
      port: 27017  # MongoDB
  - to:
    - podSelector: {}
    ports:
    - protocol: TCP
      port: 53  # DNS
```

### Pod Security Policy

```yaml
apiVersion: policy/v1beta1
kind: PodSecurityPolicy
metadata:
  name: sync-service-restricted
spec:
  privileged: false
  allowPrivilegeEscalation: false
  requiredDropCapabilities:
  - ALL
  volumes:
  - 'configMap'
  - 'emptyDir'
  - 'projected'
  - 'secret'
  - 'downwardAPI'
  - 'persistentVolumeClaim'
  hostNetwork: false
  hostIPC: false
  hostPID: false
  runAsUser:
    rule: 'MustRunAsNonRoot'
  seLinux:
    rule: 'MustRunAs'
    seLinuxOptions:
      level: "s0:c123,c456"
  readOnlyRootFilesystem: true
```

### RBAC Configuration

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: sync-service-role
  namespace: prod
rules:
- apiGroups: [""]
  resources: ["configmaps"]
  verbs: ["get", "list", "watch"]
- apiGroups: [""]
  resources: ["secrets"]
  verbs: ["get"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: sync-service-binding
  namespace: prod
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: sync-service-role
subjects:
- kind: ServiceAccount
  name: sync-service
  namespace: prod
```

---

## 10. Disaster Recovery

### Backup Strategy

**Kubernetes Resources:**
```bash
# Backup all resources
kubectl get all -n prod -o yaml > backup-prod-$(date +%Y%m%d).yaml

# Restore from backup
kubectl apply -f backup-prod-20240418.yaml
```

**MongoDB Backups:**
- Atlas automatic daily backups
- Retention: 35 days default
- Point-in-time recovery available

### Recovery Time Objectives (RTO/RPO)

| Component | RTO | RPO | Method |
|---|---|---|---|
| **Application Pods** | 1 min | 0 min | Auto-restart on node failure |
| **Configuration** | 5 min | 0 min | Kubernetes resource backup |
| **Database** | 15 min | 1 hour | MongoDB Atlas backup restore |
| **Full Cluster** | 1 hour | 0 min | GKE cluster restore from backup |

---

## Summary

This infrastructure design provides:
- ✅ Scalable, managed Kubernetes platform (GKE)
- ✅ Cost-optimized startup configuration
- ✅ Enterprise-grade security with IAM, network policies, secrets management
- ✅ High availability with multi-replica MongoDB and auto-scaling
- ✅ Comprehensive logging, monitoring, and alerting
- ✅ Zero-downtime deployment via Blue/Green strategy
- ✅ Disaster recovery with backup and restore capabilities
- ✅ Compliance-ready with encryption, audit logging, and network isolation
