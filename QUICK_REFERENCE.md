# Quick Reference Guide

## 📌 Commonly Used Commands

### GCP Project Setup
```bash
# Set project
export PROJECT_ID="cloudeagle-xxxxx"
gcloud config set project $PROJECT_ID

# Enable APIs
gcloud services enable container.googleapis.com
gcloud services enable secretmanager.googleapis.com
gcloud services enable monitoring.googleapis.com
gcloud services enable logging.googleapis.com

# Get credentials
gcloud container clusters get-credentials production-gke \
  --zone=us-central1-a \
  --project=$PROJECT_ID
```

### Kubernetes Operations
```bash
# Get resources
kubectl get pods -n prod
kubectl get deployments -n prod
kubectl get services -n prod
kubectl get ingress -n prod

# View details
kubectl describe pod POD_NAME -n prod
kubectl logs POD_NAME -n prod
kubectl exec -it POD_NAME -n prod -- bash

# Create/Update resources
kubectl apply -f deployment.yaml
kubectl delete -f deployment.yaml

# Scaling
kubectl scale deployment sync-service --replicas=5 -n prod

# Port forward (local testing)
kubectl port-forward pod/POD_NAME 8080:8080 -n prod

# Get events
kubectl get events -n prod --sort-by='.lastTimestamp'
```

### Deployment Operations
```bash
# Deploy
./scripts/deploy.sh prod v1.0.0

# Check health
./scripts/health-check.sh prod

# Rollback
./scripts/rollback.sh prod

# View logs
kubectl logs -l app=sync-service -n prod --tail 100 --follow

# Stream multiple pods
kubectl logs -l app=sync-service -n prod --all-containers=true --follow
```

### Secrets Management
```bash
# Create secret
echo -n "value" | gcloud secrets create my-secret --data-file=-

# Update secret
echo -n "new-value" | gcloud secrets versions add my-secret --data-file=-

# Access secret
gcloud secrets versions access latest --secret="my-secret"

# List secrets
gcloud secrets list

# Grant access
gcloud secrets add-iam-policy-binding my-secret \
  --member=serviceAccount:my-sa@project.iam.gserviceaccount.com \
  --role=roles/secretmanager.secretAccessor
```

### Monitoring & Logging
```bash
# View logs
gcloud logging read "resource.type=k8s_container" --limit 50

# Filter logs
gcloud logging read "severity>=ERROR" --limit 50

# Stream logs
gcloud logging read --follow

# List metrics
gcloud monitoring metrics-descriptors list

# Get metric data
gcloud monitoring time-series list --filter='metric.type="kubernetes.io/pod/cpu/core_usage_time"'
```

### Docker Operations
```bash
# Build image
docker build -t sync-service:v1.0.0 .

# Tag for GCR
docker tag sync-service:v1.0.0 gcr.io/PROJECT_ID/sync-service:v1.0.0

# Push to GCR
docker push gcr.io/PROJECT_ID/sync-service:v1.0.0

# List images
gcloud container images list --project=PROJECT_ID

# Delete image
gcloud container images delete gcr.io/PROJECT_ID/sync-service:v1.0.0
```

### Git Operations
```bash
# Create feature branch
git checkout -b feature/description develop

# Commit with message
git commit -m "feat: add new feature"

# Create PR
git push origin feature/description

# Merge PR
git checkout develop
git merge --no-ff feature/description

# Create release
git checkout -b release/v1.1.0 develop
git checkout main
git merge --no-ff release/v1.1.0
git tag -a v1.1.0 -m "Release v1.1.0"

# Push all
git push origin main --tags
```

---

## 🔍 Debugging Checklist

### Pod Not Starting
```bash
☐ kubectl describe pod POD_NAME -n NAMESPACE
☐ kubectl logs POD_NAME -n NAMESPACE
☐ Check resources: kubectl top pod -n NAMESPACE
☐ Check image exists: gcloud container images list
☐ Check secrets: kubectl get secrets -n NAMESPACE
☐ Check configmap: kubectl get configmap -n NAMESPACE
```

### Deployment Issues
```bash
☐ kubectl describe deployment DEPLOYMENT -n NAMESPACE
☐ kubectl get events -n NAMESPACE
☐ Check replicas: kubectl get rs -n NAMESPACE
☐ Check HPA: kubectl describe hpa -n NAMESPACE
☐ Check disk space: kubectl top nodes
```

### Network Issues
```bash
☐ Test connectivity: kubectl exec POD -- curl SERVICE
☐ Check DNS: kubectl exec POD -- nslookup SERVICE
☐ Check network policy: kubectl get networkpolicies -n NAMESPACE
☐ Check ingress: kubectl describe ingress -n NAMESPACE
☐ Check firewall: gcloud compute firewall-rules list
```

### Database Issues
```bash
☐ Check connection string in secrets
☐ Verify MongoDB Atlas IP whitelist
☐ Test connection from pod
☐ Check MongoDB status
☐ Verify VPC peering (if applicable)
☐ Check backup status
```

---

## 📊 Common Queries

### Get Pod Information
```bash
# Pod with most restarts
kubectl get pods -n prod --sort-by=.status.containerStatuses[0].restartCount

# Pod with highest CPU
kubectl top pod -n prod --sort-by=cpu

# Pod with highest memory
kubectl top pod -n prod --sort-by=memory

# Pods by age
kubectl get pods -n prod --sort-by=.metadata.creationTimestamp

# Failed pods
kubectl get pods -n prod --field-selector=status.phase=Failed

# Pending pods
kubectl get pods -n prod --field-selector=status.phase=Pending
```

### Get Deployment Information
```bash
# All deployments with replicas
kubectl get deployments -n prod -o wide

# Deployment status
kubectl rollout status deployment/sync-service -n prod

# Deployment history
kubectl rollout history deployment/sync-service -n prod

# Specific revision details
kubectl rollout history deployment/sync-service -n prod --revision=3
```

### Resource Quotas and Limits
```bash
# Current usage
kubectl describe resourcequota -n prod

# Pod resource usage
kubectl describe pod POD_NAME -n prod | grep -A5 Limits

# Node capacity
kubectl describe nodes | grep -E "Name:|Capacity:|Allocatable"
```

---

## ⏰ Scheduled Tasks

### Daily
- [ ] Check deployment health: `./scripts/health-check.sh prod`
- [ ] Review error logs
- [ ] Monitor CPU and memory usage
- [ ] Check backup status

### Weekly
- [ ] Review deployment history
- [ ] Clean up old images in GCR
- [ ] Verify security policies
- [ ] Update documentation

### Monthly
- [ ] Update dependencies
- [ ] Analyze cost and optimize
- [ ] Rotate secrets
- [ ] Test disaster recovery

### Quarterly
- [ ] Security audit
- [ ] Performance tuning
- [ ] Capacity planning
- [ ] Update runbooks

---

## 🚨 Emergency Procedures

### Service Down - Immediate Actions
```bash
# 1. Check pod status
kubectl get pods -n prod

# 2. Check logs
kubectl logs -n prod deployment/sync-service --tail 100

# 3. Check resource usage
kubectl top pods -n prod
kubectl top nodes

# 4. Immediate health check
./scripts/health-check.sh prod

# 5. Trigger rollback if needed
./scripts/rollback.sh prod

# 6. Notify team
# Send to Slack #incident-response
```

### High Resource Usage
```bash
# 1. Check which pods
kubectl top pods -n prod --sort-by=cpu

# 2. Check limits
kubectl describe pod POD_NAME -n prod

# 3. Scale up if needed
kubectl scale deployment sync-service --replicas=10 -n prod

# 4. Check logs for errors
kubectl logs POD_NAME -n prod

# 5. Consider restarting
kubectl rollout restart deployment/sync-service -n prod
```

### Database Connectivity Issues
```bash
# 1. Check secret
kubectl get secret sync-service-secrets -n prod -o yaml

# 2. Test connection
kubectl exec -it POD_NAME -n prod -- bash
echo $MONGO_URI
mongo --eval "db.adminCommand('ping')" $MONGO_URI

# 3. Check Atlas status
# Go to: mongodb.com/cloud/atlas

# 4. Verify IP whitelist
# Atlas → Security → Network Access

# 5. Check VPC peering
# Atlas → Peering

# 6. Restart pods if needed
kubectl rollout restart deployment/sync-service -n prod
```

---

## 📈 Performance Tuning

### Identify Bottlenecks
```bash
# CPU usage
kubectl top pods -n prod --sort-by=cpu | head -5

# Memory usage
kubectl top pods -n prod --sort-by=memory | head -5

# Network metrics
gcloud monitoring time-series list \
  --filter='metric.type="kubernetes.io/pod/network/sent_bytes_count"'

# Database query performance
# Check MongoDB Atlas metrics
```

### Optimization Actions
```bash
# Increase pod resources
kubectl set resources deployment sync-service \
  -c=sync-service \
  --limits=cpu=2,memory=2Gi \
  -n prod

# Adjust HPA thresholds
kubectl patch hpa sync-service-hpa -n prod -p '{"spec":{"targetCPUUtilizationPercentage":60}}'

# Add caching
# Edit deployment and update cache settings

# Database optimization
# Create indexes in MongoDB
# Optimize queries
```

---

## 🔐 Security Checklist

- [ ] All secrets stored in Secret Manager
- [ ] No secrets in code or git history
- [ ] Network policies enforced
- [ ] RBAC configured correctly
- [ ] Pod security policies applied
- [ ] TLS/HTTPS enabled
- [ ] IAM roles follow least privilege
- [ ] Audit logging enabled
- [ ] Encryption at rest and in transit
- [ ] Regular security scans
- [ ] Secrets rotated regularly
- [ ] SSH access disabled on pods

---

## 💡 Tips & Tricks

### Quick Debugging
```bash
# Jump into pod
kubectl exec -it POD_NAME -n NAMESPACE -- bash

# Check environment variables
kubectl exec POD_NAME -n NAMESPACE -- env | grep MONGO

# Check mounted volumes
kubectl exec POD_NAME -n NAMESPACE -- ls -la /

# Get pod configuration
kubectl get pod POD_NAME -n NAMESPACE -o yaml

# Get deployment configuration
kubectl get deployment DEPLOYMENT -n NAMESPACE -o yaml
```

### Useful Aliases
```bash
# Add to ~/.bashrc or ~/.zshrc
alias kgp='kubectl get pods'
alias kgd='kubectl get deployments'
alias kgs='kubectl get services'
alias kl='kubectl logs'
alias ke='kubectl exec -it'
alias kdesc='kubectl describe'

# Usage
kgp -n prod
kl POD_NAME -n prod
```

### Watch for Changes
```bash
# Watch pod creation
kubectl get pods -w -n prod

# Watch deployment status
kubectl get deployment -w -n prod

# Watch HPA scaling
kubectl get hpa -w -n prod
```

---

## 📞 Important Contacts

- **GCP Support**: https://cloud.google.com/support
- **MongoDB Support**: https://www.mongodb.com/support
- **Jenkins Support**: https://www.jenkins.io/support/
- **Kubernetes Community**: https://kubernetes.io/community/

---

## 🔗 Useful Links

- **GCP Console**: https://console.cloud.google.com
- **MongoDB Atlas**: https://cloud.mongodb.com
- **Jenkins**: http://jenkins.YOUR_DOMAIN.com
- **Kubernetes Docs**: https://kubernetes.io/docs/
- **GKE Docs**: https://cloud.google.com/kubernetes-engine/docs

---

**Last Updated**: April 2026  
**Version**: 1.0.0
