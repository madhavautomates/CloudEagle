# CloudEagle DevOps Assignment - Complete Solution

## 📋 Overview

This repository contains a **complete, production-ready** DevOps solution for deploying and managing a Spring Boot microservice (`sync-service`) on Google Cloud Platform (GCP) with Kubernetes, MongoDB, and CI/CD automation.

---

## 📁 Repository Structure

```
cloudeagle/
├── README.md                          # This file
├── PART_1_CI_CD_DESIGN.md            # CI/CD Architecture & Strategy
├── PART_2_INFRASTRUCTURE_DESIGN.md   # Infrastructure & GCP Setup
├── GETTING_STARTED.md                # Step-by-step setup guide
├── Jenkinsfile                       # Jenkins pipeline configuration
├── Dockerfile                        # Application container image
├── .gitignore                        # Git ignore rules
│
├── config/                           # Environment configurations
│   ├── qa.env                        # QA environment variables
│   ├── staging.env                   # Staging environment variables
│   └── prod.env                      # Production environment variables
│
├── kubernetes/                       # Kubernetes manifests
│   ├── deployment-template.yaml      # Deployment, Service, HPA, RBAC
│   ├── configmap.yaml                # Configuration management
│   ├── secrets-template.yaml         # Secret management
│   └── network-policy.yaml           # Network policies
│
├── scripts/                          # Operational scripts
│   ├── deploy.sh                     # Deployment script
│   ├── rollback.sh                   # Rollback script
│   ├── health-check.sh               # Health verification
│   └── monitoring-setup.sh           # Monitoring configuration
│
├── terraform/                        # Infrastructure as Code (optional)
│   ├── main.tf                       # Main Terraform configuration
│   ├── gke.tf                        # GKE cluster setup
│   ├── mongodb.tf                    # MongoDB Atlas setup
│   └── monitoring.tf                 # Monitoring setup
│
└── architecture-diagram.md           # System architecture diagrams
```

---

## 🎯 What This Solution Provides

### Part 1: CI/CD Pipeline Design
- ✅ **Branching Strategy**: Git Flow with environment mapping
- ✅ **Jenkins Pipeline**: Multi-stage pipeline with PR and merge workflows
- ✅ **Safety Mechanisms**: Multiple safeguards against accidental prod deployments
- ✅ **Rollback Strategy**: Automatic and manual rollback with health checks
- ✅ **Configuration Management**: Environment-specific configs via ConfigMaps
- ✅ **Secrets Handling**: Google Secret Manager integration
- ✅ **Blue/Green Deployment**: Zero-downtime deployment strategy

### Part 2: Infrastructure Design
- ✅ **GKE Cluster**: Managed Kubernetes with auto-scaling
- ✅ **MongoDB Atlas**: Managed MongoDB with replication
- ✅ **Networking**: VPC, Load Balancing, Network Policies
- ✅ **Security**: IAM, RBAC, Secrets Management, Network Policies
- ✅ **Monitoring**: Cloud Logging & Cloud Monitoring
- ✅ **Cost Optimization**: Preemptible nodes, resource limits, auto-scaling

---

## 🚀 Quick Start (5 Minutes)

### Prerequisites
```bash
# Install tools
gcloud components install kubectl
git --version
docker --version
```

### Deploy to QA (First Time)
```bash
# 1. Clone this repository
git clone https://github.com/YOUR_USERNAME/cloudeagle.git
cd cloudeagle

# 2. Set GCP project
export GCP_PROJECT_ID="your-project-id"
gcloud config set project $GCP_PROJECT_ID

# 3. Deploy to QA
chmod +x scripts/deploy.sh
./scripts/deploy.sh qa v1.0.0

# 4. Verify
./scripts/health-check.sh qa
```

### Promote to Staging
```bash
./scripts/deploy.sh staging v1.0.0
```

### Deploy to Production
```bash
./scripts/deploy.sh prod v1.0.0  # Requires manual approval
```

---

## 📚 Key Documentation

### Read First
1. **[PART_1_CI_CD_DESIGN.md](PART_1_CI_CD_DESIGN.md)** - CI/CD architecture and strategy
   - Understand the branching strategy
   - How the Jenkins pipeline works
   - Rollback procedures

2. **[PART_2_INFRASTRUCTURE_DESIGN.md](PART_2_INFRASTRUCTURE_DESIGN.md)** - Infrastructure design
   - Why GKE was chosen
   - MongoDB hosting approach
   - Security and monitoring setup

3. **[GETTING_STARTED.md](GETTING_STARTED.md)** - Setup instructions
   - GCP project setup
   - GKE cluster creation
   - MongoDB Atlas configuration
   - Jenkins installation

### Reference
- **[architecture-diagram.md](architecture-diagram.md)** - Visual system architecture
- **[Jenkinsfile](Jenkinsfile)** - Actual pipeline configuration
- **[Deployment Scripts](scripts/)** - Operational automation

---

## 🔄 CI/CD Workflow

### Developer Workflow
```
1. Create feature branch from develop
   git checkout -b feature/new-feature develop

2. Make changes and commit
   git add .
   git commit -m "Add new feature"

3. Push and create Pull Request
   git push origin feature/new-feature

4. Jenkins automatically:
   - Builds the app
   - Runs tests
   - Checks code quality
   - Builds Docker image

5. After review, merge to develop
   GitHub → Merge PR

6. Jenkins automatically:
   - Deploys to QA environment
   - Runs smoke tests
   - Notifies team on Slack
```

### Release Workflow
```
1. Create release branch
   git checkout -b release/v1.1.0 develop

2. Create PR to main
   - Triggers staging deployment
   - QA team tests

3. After approval, merge to main
   - Creates git tag: v1.1.0
   - Triggers production deployment
   - Requires manual approval in Jenkins
```

---

## 🛠️ Operations Guide

### Deploy to Any Environment
```bash
./scripts/deploy.sh [qa|staging|prod] [version]

# Examples
./scripts/deploy.sh qa v1.0.0
./scripts/deploy.sh staging v1.0.0
./scripts/deploy.sh prod v1.0.0
```

### Check Health
```bash
./scripts/health-check.sh [environment] [deployment]

# Example
./scripts/health-check.sh prod sync-service
```

### Rollback Deployment
```bash
./scripts/rollback.sh [environment] [--to-revision N]

# Rollback to previous version
./scripts/rollback.sh prod

# Rollback to specific revision
./scripts/rollback.sh prod --to-revision 3
```

### View Logs
```bash
# GCP Cloud Logging
gcloud logging read "resource.type=k8s_container" --limit 50

# Kubectl logs
kubectl logs -n prod deployment/sync-service --follow

# Specific pod
kubectl logs -n prod sync-service-xyz123 --tail 100
```

---

## 🔐 Security Features

### Built-in Security
- ✅ **Network Policies**: Restrict pod-to-pod communication
- ✅ **RBAC**: Role-based access control
- ✅ **Secrets Management**: Google Secret Manager
- ✅ **Pod Security**: Non-root user, read-only filesystem
- ✅ **TLS/HTTPS**: Encrypted communication
- ✅ **IAM**: Fine-grained access control
- ✅ **Audit Logging**: All API calls logged

### Multi-Environment Isolation
```
QA        → Separate namespace, relaxed security
Staging   → Medium security, closer to prod
Prod      → Maximum security, all safeguards enabled
```

---

## 📊 Monitoring & Alerting

### Built-in Monitoring
- ✅ **Cloud Logging**: All container logs automatically collected
- ✅ **Cloud Monitoring**: Metrics (CPU, Memory, Network)
- ✅ **Prometheus**: Application-level metrics
- ✅ **Alert Policies**: Auto-alerts on errors, high latency, etc.

### View Dashboards
```bash
# Cloud Console
gcloud console monitor --project=$GCP_PROJECT_ID

# Or go to: console.cloud.google.com → Monitoring
```

---

## 💰 Cost Optimization

### Current Estimate
- **GKE**: ~$192/month (scales with usage)
- **MongoDB**: ~$295/month (M10 tier)
- **Other services**: ~$40/month
- **Total**: ~$527/month (can be reduced to ~$300 with discounts)

### Cost Saving Tips
1. Use preemptible nodes (70% cheaper)
2. Reserved instances (35% discount)
3. Committed use discounts (37% discount)
4. Start with smaller MongoDB tier and scale up
5. Use Cloud Spot VMs for non-critical workloads

---

## 🔄 Blue/Green Deployment (Zero-Downtime)

### How It Works
```
BEFORE:
  Load Balancer → Blue (v1.2.3, active) ← 100% traffic

DEPLOYMENT:
  Load Balancer → Blue (v1.2.3, active) ← 100% traffic
              → Green (v1.3.0, new)     ← 0% traffic

TEST:
  Run smoke tests on Green
  If tests fail: Delete Green, alert team
  If tests pass: Proceed to switch

SWITCH:
  Load Balancer → Blue (v1.2.3, active) ← 0% traffic
              → Green (v1.3.0, new)     ← 100% traffic

MONITOR:
  Monitor Green for 5 minutes
  If stable: Keep Green, scale down Blue
  If issues: Switch back to Blue (instant rollback)
```

---

## 🚨 Disaster Recovery

### RTO/RPO Targets
| Scenario | RTO | RPO |
|---|---|---|
| Pod crash | 1 min | 0 |
| Node failure | 2 min | 0 |
| DB failure | 30 sec | Near 0 |
| Zone outage | <30 sec | 0 |
| Full cluster | 30 min | 1 hour |

### Backup & Recovery
```bash
# Manual backup
kubectl get all -n prod -o yaml > backup-prod.yaml

# Restore from backup
kubectl apply -f backup-prod.yaml

# MongoDB Atlas: Automatic daily backups (35 days retention)
# Point-in-time recovery: 7 days
```

---

## 📝 Example Workflows

### Scenario 1: Deploy New Feature to Production
```bash
# 1. Create feature branch
git checkout -b feature/user-sync develop

# 2. Make changes
echo "new feature" > src/NewFeature.java
git add src/NewFeature.java
git commit -m "Add user sync feature"

# 3. Push and create PR
git push origin feature/user-sync
# Create PR on GitHub → Triggers Jenkins build

# 4. After review, merge to develop
# Jenkins deploys to QA automatically

# 5. Create release branch
git checkout -b release/v1.1.0 develop
git push origin release/v1.1.0
# Jenkins deploys to staging automatically

# 6. Merge to main (after staging approval)
git checkout main
git merge --no-ff release/v1.1.0
git tag -a v1.1.0 -m "Release v1.1.0"
git push origin main --tags
# Jenkins deploys to production (requires manual approval)

# 7. Verify deployment
./scripts/health-check.sh prod
```

### Scenario 2: Rollback Production Deployment
```bash
# Problem: High error rate after deployment

# 1. Check deployment history
kubectl rollout history deployment/sync-service -n prod

# 2. Rollback to previous version
./scripts/rollback.sh prod

# 3. Verify
./scripts/health-check.sh prod

# 4. Investigate issue (fix code)
# 5. Redeploy with fix
./scripts/deploy.sh prod v1.1.1
```

### Scenario 3: Database Migration
```bash
# Before deploying code that uses new DB schema

# 1. Create database migration (in your app or Flyway/Liquibase)
# 2. Deploy migration job
# 3. Wait for migration to complete
# 4. Deploy application code

# Kubernetes init container handles this automatically
# See deployment-template.yaml → initContainers
```

---

## 🤝 Team Guidelines

### For Developers
- Always create feature branches from `develop`
- Write tests for your changes
- GitHub PR requires 1 approval to merge
- Jenkins must pass before merge

### For QA Team
- Test new features in QA environment
- Approve staging deployments
- Verify production readiness before tag

### For DevOps/Operations
- Monitor production metrics
- Handle production approvals
- Perform routine backups
- Update documentation

### For Security Team
- Review security policies
- Audit access logs
- Approve secret rotations
- Penetration testing schedule

---

## 🐛 Troubleshooting

### Pod Not Starting
```bash
kubectl describe pod POD_NAME -n NAMESPACE
kubectl logs POD_NAME -n NAMESPACE

# Common issues:
# - Image not found: Check GCR registry
# - OOMKilled: Increase memory limits
# - CrashLoopBackOff: Check application logs
```

### Deployment Stuck
```bash
# Check pod status
kubectl get pods -n NAMESPACE

# Check events
kubectl describe deployment sync-service -n NAMESPACE

# Force rollback
./scripts/rollback.sh NAMESPACE
```

### Database Connectivity Issues
```bash
# Check secret is mounted
kubectl get secrets -n NAMESPACE
kubectl describe secret sync-service-secrets -n NAMESPACE

# Test MongoDB connection from pod
kubectl exec -it POD_NAME -n NAMESPACE -- bash
mongo --eval "db.adminCommand('ping')" $MONGO_URI
```

---

## 📞 Support & Contact

For issues or questions:
1. Check documentation in this repository
2. Review logs: `kubectl logs`, Cloud Logging
3. Check dashboards: Cloud Monitoring
4. Review status: `./scripts/health-check.sh`

---

## ✅ Checklist for Production

- [ ] All documentation reviewed
- [ ] GCP project created and configured
- [ ] GKE cluster deployed and tested
- [ ] MongoDB Atlas cluster created
- [ ] Secrets configured in Google Secret Manager
- [ ] Jenkins pipeline set up and tested
- [ ] Monitoring and alerting configured
- [ ] Backup and recovery procedures tested
- [ ] Security policies implemented
- [ ] Cost optimization applied
- [ ] Team trained on procedures
- [ ] Runbooks created for operations
- [ ] Incident response plan documented
- [ ] On-call rotation established
- [ ] First deployment to production completed

---

## 📄 License

This solution is provided as-is for the CloudEagle DevOps Assignment.

---

## 🎓 Learning Resources

- **Kubernetes**: https://kubernetes.io/docs/
- **GKE**: https://cloud.google.com/kubernetes-engine/docs
- **MongoDB Atlas**: https://docs.mongodb.com/manual/
- **Jenkins**: https://www.jenkins.io/doc/book/
- **Docker**: https://docs.docker.com/
- **Git**: https://git-scm.com/doc

---

**Created**: April 2026  
**Version**: 1.0.0  
**Status**: Production Ready ✅
