# Architecture Diagram - CloudEagle Sync Service

## System Architecture (ASCII)

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                                 INTERNET                                     │
└────────────────────────────────────────┬────────────────────────────────────┘
                                         │
                    ┌────────────────────┴─────────────────────┐
                    │                                          │
            ┌───────▼────────┐                      ┌──────────▼────────┐
            │  DNS (A record) │                      │   Cloud Armor    │
            │  api.sync.com   │                      │   DDoS Protection│
            └───────┬────────┘                      └──────────┬────────┘
                    │                                          │
            ┌───────▼──────────────────────────────────────────▼──────────┐
            │          Google Cloud Load Balancer (L7)                    │
            │  - HTTPS/SSL Termination                                   │
            │  - Path-based routing                                      │
            │  - Rate limiting (API)                                     │
            │  - Health check (/actuator/health)                         │
            └─────────────────────┬──────────────────────────────────────┘
                                  │
                    ┌─────────────┴──────────────┐
                    │                            │
        ┌───────────▼───────────┐    ┌──────────▼─────────────┐
        │  GKE Cluster          │    │  Cloud CDN            │
        │  (us-central1)        │    │  (Static Asset Cache) │
        │                       │    └──────────────────────┘
        │  ┌─────────────────┐  │
        │  │  VPC Network    │  │
        │  │  10.0.0.0/16    │  │
        │  │                 │  │
        │  │  ┌───────────┐  │  │
        │  │  │  Ingress  │  │  │
        │  │  │  Service  │  │  │
        │  │  └───────┬───┘  │  │
        │  │          │      │  │
        │  │  ┌───────▼─────────────────────────────┐
        │  │  │   Namespace: prod                   │
        │  │  │                                     │
        │  │  │  Deployment: sync-service (5 reps) │
        │  │  │  - Replicas: 5 (prod) / 2 (qa)     │
        │  │  │  - Image: sync-service:latest      │
        │  │  │  - CPU: 500m-1000m per pod         │
        │  │  │  - Memory: 512Mi-1024Mi per pod    │
        │  │  │  - HPA: 70% CPU threshold         │
        │  │  │  - Min replicas: 3, Max: 10       │
        │  │  │                                     │
        │  │  │  Service: sync-service-lb          │
        │  │  │  - Type: ClusterIP                 │
        │  │  │  - Port: 80 → 8080                 │
        │  │  │  - Metrics: 9090                   │
        │  │  │                                     │
        │  │  └─────────────────────────────────────┘
        │  │
        │  │  ┌─────────────────────────────────────┐
        │  │  │  ConfigMap: sync-service-config     │
        │  │  │  - APP_ENVIRONMENT                  │
        │  │  │  - APP_LOG_LEVEL                    │
        │  │  │  - METRICS_ENABLED                  │
        │  │  │  - Feature flags                    │
        │  │  └─────────────────────────────────────┘
        │  │
        │  │  ┌─────────────────────────────────────┐
        │  │  │  Secrets: sync-service-secrets      │
        │  │  │  (From Google Secret Manager)       │
        │  │  │  - MONGO_URI                        │
        │  │  │  - API_KEY                          │
        │  │  │  - JWT_SECRET                       │
        │  │  │  - TLS certificates                 │
        │  │  └─────────────────────────────────────┘
        │  │
        │  │  ┌─────────────────────────────────────┐
        │  │  │  Service Account                    │
        │  │  │  - Workload Identity enabled       │
        │  │  │  - Access to Secret Manager        │
        │  │  │  - Cloud Logging write access      │
        │  │  │  - Cloud Monitoring metrics        │
        │  │  └─────────────────────────────────────┘
        │  │
        │  │  ┌─────────────────────────────────────┐
        │  │  │  Monitoring Stack                   │
        │  │  │  - Prometheus (metrics scrape)      │
        │  │  │  - ServiceMonitor                   │
        │  │  │  - AlertmanagerConfig               │
        │  │  └─────────────────────────────────────┘
        │  │
        │  └─────────────────────────────────────────
        │
        │  ┌─────────────────────────────────────────┐
        │  │  Node Pools (Auto-scaling)              │
        │  │  ┌───────────────────────────────────┐  │
        │  │  │ Pool: standard                    │  │
        │  │  │ - Machine: n1-standard-2          │  │
        │  │  │ - Min nodes: 1                    │  │
        │  │  │ - Max nodes: 10                   │  │
        │  │  │ - Disk: 50GB SSD                  │  │
        │  │  │ - Preemptible: No                 │  │
        │  │  └───────────────────────────────────┘  │
        │  │  ┌───────────────────────────────────┐  │
        │  │  │ Pool: preemptible (cost-saving)   │  │
        │  │  │ - Machine: n1-standard-2          │  │
        │  │  │ - Min nodes: 0                    │  │
        │  │  │ - Max nodes: 5                    │  │
        │  │  │ - Preemptible: Yes (70% cheaper)  │  │
        │  │  └───────────────────────────────────┘  │
        │  └─────────────────────────────────────────┘
        │
        └───────────────────┬──────────────────────────
                            │
        ┌───────────────────┼──────────────────────────┐
        │                   │                          │
        │                   │                          │
┌───────▼────────┐  ┌───────▼─────────┐  ┌───────────▼────────┐
│ Secret Manager │  │ Cloud Logging   │  │Cloud Monitoring    │
│                │  │                 │  │                    │
│ - Mongo URI    │  │ - Pod logs      │  │ - CPU/Memory       │
│ - API Keys     │  │ - App logs      │  │ - Network          │
│ - TLS Certs    │  │ - Audit logs    │  │ - Pod status       │
│ - Encryption   │  │ - 30 day ret.   │  │ - Custom metrics   │
│                │  │ - Log explorer  │  │ - Alerts           │
└────────────────┘  └─────────────────┘  └────────────────────┘
        │                   │                          │
        └───────────────────┼──────────────────────────┘
                            │
                    ┌───────▼────────────┐
                    │  Alert Manager     │
                    │                    │
                    │ - Email alerts     │
                    │ - Slack            │
                    │ - PagerDuty        │
                    │ - OpsGenie         │
                    └────────────────────┘
```

---

## Data Flow Diagram

```
Client Request
      │
      ▼
   DNS Query
      │
      ▼
Load Balancer (HTTPS)
   - Certificate validation
   - Path routing
   - Rate limiting
      │
      ▼
GKE Ingress
   - SSL/TLS termination
   - URL rewriting
      │
      ▼
Service (LoadBalancer / ClusterIP)
      │
      ▼
Pod Selector
      │
      ├─▶ sync-service Pod 1  (Ready)
      ├─▶ sync-service Pod 2  (Ready)
      ├─▶ sync-service Pod 3  (Ready)
      ├─▶ sync-service Pod 4  (Ready)
      └─▶ sync-service Pod 5  (Ready)
      
            ▼
   Application Logic
   (Spring Boot)
      │
      ├─▶ MongoDB Atlas  ◄──── VPC Peering
      │   - Read query
      │   - Write document
      │   - Update cache
      │
      ├─▶ Secret Manager
      │   - Fetch connection string
      │   - Validate credentials
      │
      └─▶ Prometheus Metrics
          - Request counter
          - Latency histogram
          - Error rate
      
      │
      ▼
Response
   └─▶ Load Balancer (compress, cache)
      │
      ▼
   Cloud CDN
      │
      ▼
   Client Browser
```

---

## Deployment Architecture

```
DEVELOPMENT FLOW:

Developer
   │
   ├─ git commit & push
   │
   ▼
GitHub
   │
   ├─ Webhook trigger Jenkins
   │
   ▼
Jenkins Pipeline
   │
   ├─ Checkout code
   ├─ Build Maven project
   ├─ Unit tests
   ├─ Code quality
   ├─ Build Docker image
   ├─ Push to GCR
   ├─ Integration tests
   ├─ Deploy to Green (QA/Staging/Prod)
   ├─ Smoke tests on Green
   ├─ Traffic switch (Blue→Green)
   ├─ Monitor for 5 minutes
   ├─ If healthy: Scale down Blue
   └─ If unhealthy: Rollback to Blue

GKE Deployment
   │
   ├─ Blue environment (current prod)
   ├─ Green environment (new version)
   │
   ▼
Load Balancer routes 100% traffic
   │
   ├─ After validation: Green becomes Blue
   └─ Blue scaled down (saved as backup)
```

---

## Environment Separation

```
┌─────────────────────────────────────────────────────────┐
│                  Single GKE Cluster                      │
├─────────────────────────────────────────────────────────┤
│                                                          │
│  ┌──────────────────────────────────────────────────┐  │
│  │  Namespace: qa                                   │  │
│  │  - Environment: Development/Testing              │  │
│  │  - Replicas: 2                                   │  │
│  │  - Resources: 250m CPU, 256Mi memory per pod    │  │
│  │  - DB: qa-cluster.mongodb.net                   │  │
│  │  - Image pull: Always (latest)                  │  │
│  └──────────────────────────────────────────────────┘  │
│                                                          │
│  ┌──────────────────────────────────────────────────┐  │
│  │  Namespace: staging                             │  │
│  │  - Environment: UAT/Pre-production               │  │
│  │  - Replicas: 3                                   │  │
│  │  - Resources: 500m CPU, 512Mi memory per pod    │  │
│  │  - DB: staging-cluster.mongodb.net              │  │
│  │  - Image pull: IfNotPresent (versioned)         │  │
│  │  - Pod disruption budget: Min 2 available       │  │
│  └──────────────────────────────────────────────────┘  │
│                                                          │
│  ┌──────────────────────────────────────────────────┐  │
│  │  Namespace: prod                                │  │
│  │  - Environment: Production/Live                  │  │
│  │  - Replicas: 5 (auto-scales 3-10)              │  │
│  │  - Resources: 1000m CPU, 1024Mi memory          │  │
│  │  - DB: prod-cluster.mongodb.net                 │  │
│  │  - Image pull: Never (pre-pulled)               │  │
│  │  - Pod disruption budget: Min 3 available       │  │
│  │  - Network policy: Restricted access            │  │
│  │  - Blue/Green deployment enabled                │  │
│  └──────────────────────────────────────────────────┘  │
│                                                          │
│  ┌──────────────────────────────────────────────────┐  │
│  │  Namespace: monitoring                           │  │
│  │  - Prometheus                                    │  │
│  │  - Grafana (future)                              │  │
│  │  - AlertManager                                  │  │
│  └──────────────────────────────────────────────────┘  │
│                                                          │
│  ┌──────────────────────────────────────────────────┐  │
│  │  Namespace: kube-system                          │  │
│  │  - CoreDNS                                       │  │
│  │  - kube-proxy                                    │  │
│  │  - GKE system pods                               │  │
│  └──────────────────────────────────────────────────┘  │
│                                                          │
└─────────────────────────────────────────────────────────┘
```

---

## High Availability Architecture

```
MongoDB Atlas (Multi-zone Replication)

┌──────────────────────────────────────────────────┐
│               MongoDB Cluster                     │
├──────────────────────────────────────────────────┤
│                                                  │
│  ┌────────────────┐                             │
│  │  Primary (US) │                             │
│  │  - Accepts R/W│                             │
│  │  - Zone A      │                             │
│  └────────┬───────┘                             │
│           │ (replication stream)                │
│  ┌────────▼───────┐     ┌────────────────┐     │
│  │Secondary 1     │     │  Secondary 2   │     │
│  │ (Zone B)       │     │  (Zone C)      │     │
│  │ - Read-only    │     │  - Read-only   │     │
│  │ - Async sync   │     │  - Async sync  │     │
│  └────────────────┘     └────────────────┘     │
│                                                  │
│  Automated Failover: Primary failure → Secondary promoted
│                                                  │
└──────────────────────────────────────────────────┘


GKE Cluster (Multi-zone Replication)

┌────────────────────────────────────────────────┐
│           GKE Cluster (us-central1)            │
├────────────────────────────────────────────────┤
│                                                │
│  Zone: us-central1-a       Zone: us-central1-b│
│  ┌───────────────────┐   ┌───────────────────┐│
│  │ Node-1            │   │ Node-2            ││
│  │  Pod-1 (sync-svc) │   │  Pod-3 (sync-svc) ││
│  │  Pod-2 (sync-svc) │   │  Pod-4 (sync-svc) ││
│  └───────────────────┘   └───────────────────┘│
│           ▲                      ▲             │
│           │                      │             │
│           └──────────┬───────────┘             │
│                      │                         │
│           Load Balancer (Pod-5 in any zone)   │
│                      │                         │
│            Zone: us-central1-c                │
│  ┌───────────────────────────────────┐        │
│  │ Node-3                            │        │
│  │  Pod-5 (sync-svc)                │        │
│  │  Prometheus, AlertManager        │        │
│  └───────────────────────────────────┘        │
│                                               │
│  If Zone A fails: Pods in B & C continue     │
│  If Zone B fails: Pods in A & C continue     │
│  If Zone C fails: Pods in A & B continue     │
│                                               │
└────────────────────────────────────────────────┘
```

---

## Disaster Recovery Flow

```
Normal Operation:
   sync-service → MongoDB (healthy)


Failure Scenario 1: Node Crashes
   
   Failed Node ✗                    Other Nodes ✓
   └─ Pod evicted                  └─ Kubelet reschedules pods
      └─ PVC unbound               └─ New pod starts on healthy node
      └─ Lost local data           └─ Reconnects to MongoDB
      
   RTO: 1-2 minutes
   RPO: 0 (database intact)


Failure Scenario 2: MongoDB Primary Down

   Primary ✗                        Secondaries → New Primary
   └─ Connection fails             └─ Automatic failover
   └─ All pods error out           └─ Pods reconnect to new primary
   
   RTO: 30 seconds (Atlas auto-failover)
   RPO: Near 0 (sync replication)


Failure Scenario 3: Entire Zone Down

   Zone A ✗                         Zones B & C ✓
   (Pods, nodes gone)              (Pods still serving)
   └─ Load balancer fails over     └─ Continue serving requests
   └─ Nodes in other zones         └─ 3-5 minutes to scale
     absorb traffic
   
   RTO: <30 seconds
   RPO: 0 (replicated data)


Full Cluster Disaster:

   Entire GKE Cluster ✗
   └─ Activate DR plan
   └─ Deploy to backup region (us-west1)
   └─ Switch DNS to new cluster
   
   RTO: 30 minutes
   RPO: Last backup (1 hour)
```

---

## Security Perimeter

```
┌────────────────────────────────────────────────────────────┐
│                       INTERNET                              │
└──────────────────────┬─────────────────────────────────────┘
                       │
              ┌────────▼───────┐
              │ Cloud Armor    │
              │ DDoS filtering │
              │ WAF rules      │
              └────────┬───────┘
                       │
         ┌─────────────▼──────────────┐
         │  Cloud Load Balancer       │
         │ - Managed SSL/TLS          │
         │ - Rate limiting            │
         │ - IP allowlisting          │
         └──────────┬─────────────────┘
                    │
    ┌───────────────▼────────────────┐
    │     GCP Firewall               │
    │  - Ingress/Egress rules        │
    │  - HTTPS only (port 443)       │
    │  - Internal traffic allowed    │
    └──────────┬─────────────────────┘
               │
    ┌──────────▼──────────────────────┐
    │   GKE VPC Network               │
    │  - 10.0.0.0/16 (private)        │
    │  - Network policies enabled     │
    │                                 │
    │  ┌────────────────────────────┐ │
    │  │ Namespace: prod            │ │
    │  │ ┌──────────────────────┐   │ │
    │  │ │ Network Policy       │   │ │
    │  │ │ - Deny all egress    │   │ │
    │  │ │ - Allow to MongoDB   │   │ │
    │  │ │ - Allow DNS (53)     │   │ │
    │  │ │ - Deny all ingress   │   │ │
    │  │ │ - Allow from Ingress │   │ │
    │  │ └──────────────────────┘   │ │
    │  │                            │ │
    │  │ Pod Security Policy:       │ │
    │  │ - No root                  │ │
    │  │ - No privilege escalation  │ │
    │  │ - No privileged mode       │ │
    │  │ - Read-only root FS        │ │
    │  └────────────────────────────┘ │
    │                                 │
    │  Secrets (Google Secret Mgr):   │
    │  - MongoDB URI (encrypted)      │
    │  - API keys (encrypted)         │
    │  - TLS certs (encrypted)        │
    │  - Accessible only via IAM      │
    └─────────────────────────────────┘
               │
    ┌──────────▼──────────────────────┐
    │ MongoDB Atlas                   │
    │ - IP allowlist (GKE VPC)        │
    │ - TLS encryption required       │
    │ - Encryption at rest            │
    │ - VPC peering (private link)    │
    │ - Audit logging enabled         │
    └─────────────────────────────────┘
```

---

## Cost Breakdown (Startup Model)

```
Monthly Cost Estimate:

┌─────────────────────────────────────────┐
│   GKE Cluster                           │
├─────────────────────────────────────────┤
│ Node: n1-standard-2 (always-on) 1x      │  $60
│ Node: n1-standard-2 (reserved, 1yr) 0.5x│  $32
│ Auto-scaling buffer (0-5 nodes, 50%)    │  $75
│ Persistent volumes (50GB SSD)           │  $10
│ Load Balancer ingress                   │  $15
│                                         │─────
│ GKE Subtotal                            │ $192
└─────────────────────────────────────────┘

┌─────────────────────────────────────────┐
│   MongoDB Atlas                         │
├─────────────────────────────────────────┤
│ M10 Tier (2GB RAM, 3 nodes)             │ $295
│ Backup retention                        │  $30
│ Data transfer (100GB/month)             │  $20
│                                         │─────
│ Database Subtotal                       │ $345
└─────────────────────────────────────────┘

┌─────────────────────────────────────────┐
│   Google Cloud Services                 │
├─────────────────────────────────────────┤
│ Cloud Logging (retention)               │  $10
│ Cloud Monitoring (custom metrics)       │  $15
│ Secret Manager (secrets)                │  $5
│ VPC Peering to MongoDB                  │  $0
│ Cloud Armor basic (5 rules)             │  $10
│                                         │─────
│ Services Subtotal                       │  $40
└─────────────────────────────────────────┘

┌─────────────────────────────────────────┐
│   TOTAL MONTHLY COST                    │ $577
│   (Can reduce to ~$400 with discounts)  │
└─────────────────────────────────────────┘

Scaling Up (as users grow):
  Month 1:   $577
  Month 6:   $750 (increased load, 3 nodes)
  Month 12:  $900 (peak capacity, 5 nodes)
```

