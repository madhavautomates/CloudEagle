# Getting Started Guide

This guide will walk you through setting up the complete CloudEagle DevOps solution.

## Prerequisites

- GCP Account with active project
- `gcloud` CLI installed and configured
- `kubectl` installed (v1.20+)
- `git` installed
- Docker installed (for local testing)
- Maven 3.8.1+ (for building)
- Bash shell (Linux/macOS or WSL on Windows)

### Installation Steps

#### 1. Install Google Cloud SDK
```bash
# macOS
brew install --cask google-cloud-sdk

# Linux
curl https://sdk.cloud.google.com | bash
exec -l $SHELL
gcloud init
```

#### 2. Install kubectl
```bash
gcloud components install kubectl
```

#### 3. Install Helm (Optional, for future use)
```bash
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

---

## GCP Project Setup

### 1. Create GCP Project
```bash
# Set project ID
PROJECT_ID="cloudeagle-$(date +%s)"
gcloud projects create $PROJECT_ID --name="CloudEagle DevOps"
gcloud config set project $PROJECT_ID

# Enable required APIs
gcloud services enable container.googleapis.com
gcloud services enable cloudlogging.googleapis.com
gcloud services enable monitoring.googleapis.com
gcloud services enable secretmanager.googleapis.com
gcloud services enable compute.googleapis.com
gcloud services enable containerregistry.googleapis.com
```

### 2. Create GKE Cluster
```bash
CLUSTER_NAME="production-gke"
ZONE="us-central1-a"
REGION="us-central1"

gcloud container clusters create $CLUSTER_NAME \
  --zone=$ZONE \
  --num-nodes=1 \
  --enable-stackdriver-kubernetes \
  --enable-ip-alias \
  --network="default" \
  --machine-type=n1-standard-2 \
  --disk-size=50 \
  --enable-autoscaling \
  --min-nodes=1 \
  --max-nodes=10 \
  --enable-autorepair \
  --enable-autoupgrade \
  --logging=SYSTEM_COMPONENTS,WORKLOADS \
  --monitoring=SYSTEM_COMPONENTS \
  --addons=HorizontalPodAutoscaling,HttpLoadBalancing,GcePersistentDiskCsiDriver
```

### 3. Get Cluster Credentials
```bash
gcloud container clusters get-credentials $CLUSTER_NAME --zone=$ZONE
```

### 4. Create Node Pool for Preemptible Instances (Cost Saving)
```bash
gcloud container node-pools create preemptible-pool \
  --cluster=$CLUSTER_NAME \
  --zone=$ZONE \
  --min-nodes=0 \
  --max-nodes=5 \
  --preemptible \
  --machine-type=n1-standard-2
```

---

## MongoDB Atlas Setup

### 1. Create MongoDB Atlas Account
1. Go to https://www.mongodb.com/cloud/atlas
2. Create account and organization
3. Create project for sync-service

### 2. Create Cluster
1. Click "Build a Cluster"
2. Choose GCP, Region: Iowa (us-central1)
3. Cluster tier: M10 (2GB RAM, 10GB storage)
4. Enable backups
5. Create cluster

### 3. Create Database User
```bash
# In Atlas UI: Security → Database Access
# Create user: sync-service-user
# Password: [Generate strong password]
# Built-in role: Atlas admin (for production, use custom role)
```

### 4. Whitelist GKE VPC
```bash
# Get GKE VPC IP range
CLUSTER_IP_RANGE=$(gcloud container clusters describe $CLUSTER_NAME --zone=$ZONE --format="value(clusterIpv4Cidr)")

# In Atlas UI: Security → Network Access
# Add IP Address: [GKE IP Range]
# OR use VPC Peering for more security
```

---

## Google Secret Manager Setup

### Create Secrets
```bash
PROJECT_ID=$(gcloud config get-value project)

# MongoDB URI
echo -n "mongodb+srv://sync-service-user:PASSWORD@sync-service-cluster.mongodb.net/sync-db-prod?retryWrites=true&w=majority" | \
  gcloud secrets create sync-service-mongo-uri --data-file=-

# API Key
echo -n "your-api-key-here" | \
  gcloud secrets create sync-service-api-key --data-file=-

# JWT Secret
echo -n "your-jwt-secret-here" | \
  gcloud secrets create sync-service-jwt-secret --data-file=-

# Verify secrets created
gcloud secrets list
```

### Grant GKE Access to Secrets
```bash
# Get GKE default service account
GKE_SA="default@${PROJECT_ID}.iam.gserviceaccount.com"

# Grant Secret Manager access
for secret in sync-service-mongo-uri sync-service-api-key sync-service-jwt-secret; do
  gcloud secrets add-iam-policy-binding $secret \
    --member=serviceAccount:$GKE_SA \
    --role=roles/secretmanager.secretAccessor
done
```

---

## Git Repository Setup

### 1. Initialize Git Repository
```bash
cd cloudeagle
git init
git config user.name "Your Name"
git config user.email "your.email@company.com"
```

### 2. Create GitHub Repository
1. Go to https://github.com/new
2. Create repository: `cloudeagle`
3. Add .gitignore and README

### 3. Push Code
```bash
git add .
git commit -m "Initial commit: CloudEagle DevOps solution"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/cloudeagle.git
git push -u origin main
```

### 4. Create Branches
```bash
git checkout -b develop
git push -u origin develop

git checkout -b release/v1.0.0
git push -u origin release/v1.0.0
```

---

## Jenkins Setup

### 1. Install Jenkins (Option A: On VM)
```bash
# On Ubuntu 20.04
sudo apt-get update
sudo apt-get install -y openjdk-11-jdk
wget -q -O - https://pkg.jenkins.io/debian-stable/jenkins.io.key | sudo apt-key add -
sudo sh -c 'echo deb https://pkg.jenkins.io/debian-stable binary/ > /etc/apt/sources.list.d/jenkins.list'
sudo apt-get update
sudo apt-get install -y jenkins
sudo systemctl start jenkins
sudo systemctl enable jenkins
```

### 2. Install Jenkins on GKE (Option B: Kubernetes)
```bash
# Add Jenkins Helm repository
helm repo add jenkins https://charts.jenkins.io
helm repo update

# Create jenkins namespace
kubectl create namespace jenkins

# Install Jenkins
helm install jenkins jenkins/jenkins \
  --namespace jenkins \
  --values jenkins-values.yaml
```

### 3. Initial Jenkins Setup
1. Access Jenkins: http://JENKINS_URL:8080
2. Get initial admin password:
   ```bash
   # If on VM
   sudo cat /var/lib/jenkins/secrets/initialAdminPassword
   
   # If on Kubernetes
   kubectl exec -it -n jenkins jenkins-0 -- cat /run/secrets/chart-admin-passwd
   ```
3. Install suggested plugins
4. Create admin user

### 4. Configure Jenkins for GCP
```bash
# Install plugins:
# - Google Kubernetes Engine
# - Google Container Registry
# - Pipeline
# - GitHub Pipeline
```

### 5. Add Credentials
```bash
# Manage Jenkins → Manage Credentials
# Add GCP Service Account key JSON
# Add GitHub Personal Access Token
# Add Docker credentials
```

### 6. Create Pipeline Job
```bash
# New Item → Pipeline → OK
# Name: sync-service-deployment
# Pipeline → Pipeline script from SCM
# SCM: Git
# Repository URL: https://github.com/YOUR_USERNAME/cloudeagle.git
# Branch: */main
# Script Path: Jenkinsfile
```

---

## Kubernetes Namespace Setup

### Create Namespaces
```bash
kubectl create namespace qa
kubectl create namespace staging
kubectl create namespace prod
kubectl create namespace monitoring

# Label namespaces
kubectl label namespace qa env=dev
kubectl label namespace staging env=staging
kubectl label namespace prod env=prod
```

### Create ConfigMaps and Secrets
```bash
# QA
kubectl create configmap sync-service-config \
  --from-env-file=config/qa.env \
  -n qa

# Staging
kubectl create configmap sync-service-config \
  --from-env-file=config/staging.env \
  -n staging

# Production
kubectl create configmap sync-service-config \
  --from-env-file=config/prod.env \
  -n prod

# Create secrets from Secret Manager
# (This is automated in deploy.sh script)
```

---

## Deployment

### 1. Build Docker Image Locally (Testing)
```bash
# Build
docker build -t sync-service:v1.0.0 .

# Run locally
docker run -e MONGO_URI="mongodb://localhost:27017" \
  -p 8080:8080 \
  sync-service:v1.0.0
```

### 2. Push to Google Container Registry
```bash
# Configure Docker auth
gcloud auth configure-docker

# Tag image
docker tag sync-service:v1.0.0 gcr.io/$PROJECT_ID/sync-service:v1.0.0

# Push
docker push gcr.io/$PROJECT_ID/sync-service:v1.0.0
```

### 3. Deploy to QA
```bash
cd scripts
chmod +x deploy.sh
./deploy.sh qa v1.0.0
```

### 4. Deploy to Staging
```bash
./deploy.sh staging v1.0.0
```

### 5. Deploy to Production
```bash
./deploy.sh prod v1.0.0
# (Requires manual confirmation)
```

### 6. Verify Deployment
```bash
chmod +x health-check.sh
./health-check.sh qa
```

---

## Monitoring & Logging Setup

### 1. Enable Cloud Logging
```bash
# Already enabled if you created GKE cluster with logging
# View logs
gcloud logging read "resource.type=k8s_container" --limit 50 --format json
```

### 2. Create Log Sink to Cloud Storage (Optional)
```bash
gsutil mb gs://${PROJECT_ID}-logs/

gcloud logging sinks create archive-logs \
  gs://${PROJECT_ID}-logs/ \
  --log-filter='resource.type="k8s_container" AND resource.labels.namespace_name=("prod" OR "staging")'
```

### 3. Enable Cloud Monitoring
```bash
gcloud services enable monitoring.googleapis.com

# Create alert policy
gcloud alpha monitoring policies create \
  --notification-channels=YOUR_CHANNEL_ID \
  --display-name="High Pod CPU" \
  --condition-display-name="CPU > 80%" \
  --condition-threshold-value=0.8
```

---

## Network & Security Setup

### 1. Create Cloud Armor Policy
```bash
gcloud compute security-policies create sync-service-policy \
  --description="DDoS protection for sync-service"

# Add rate limiting rule
gcloud compute security-policies rules create 100 \
  --security-policy=sync-service-policy \
  --action=rate-based-ban \
  --rate-limit-options=max-rate-limit=1000,max-ban-duration-sec=3600
```

### 2. Configure SSL Certificate
```bash
# Create managed certificate
kubectl create -f - <<EOF
apiVersion: networking.gke.io/v1
kind: ManagedCertificate
metadata:
  name: sync-service-cert
  namespace: prod
spec:
  domains:
  - api.sync-service.com
EOF
```

---

## Backup & Disaster Recovery

### 1. Set Up Cluster Backup
```bash
# Enable GKE backup
gcloud container backup-restore backup-plans create sync-service-backup \
  --location=us-central1 \
  --cluster=projects/$PROJECT_ID/locations/us-central1-a/clusters/$CLUSTER_NAME \
  --all-namespaces \
  --include-volume-data \
  --include-secrets
```

### 2. MongoDB Atlas Backups
- Already enabled by default
- Retention: 35 days
- Point-in-time recovery: 7 days

### 3. Regular Backups Script
```bash
# Create backup of all K8s resources
kubectl get all -n prod -o yaml > backup-prod-$(date +%Y%m%d).yaml

# Store in Cloud Storage
gsutil cp backup-prod-*.yaml gs://${PROJECT_ID}-backups/
```

---

## Testing Deployment

### 1. Test Health Endpoints
```bash
POD_NAME=$(kubectl get pods -n qa -l app=sync-service -o jsonpath='{.items[0].metadata.name}')
kubectl port-forward -n qa pod/$POD_NAME 8080:8080

# In another terminal
curl http://localhost:8080/actuator/health
curl http://localhost:8080/actuator/metrics
```

### 2. Load Testing
```bash
# Install hey tool
go install github.com/rakyll/hey@latest

# Run load test
hey -n 1000 -c 10 http://sync-service-lb/api/sync
```

### 3. Verify Blue/Green Deployment
```bash
# Check deployments
kubectl get deployments -n prod

# Verify traffic routing
kubectl get service sync-service-lb -n prod -o yaml
```

---

## Troubleshooting

### 1. Pod not starting
```bash
kubectl describe pod POD_NAME -n NAMESPACE
kubectl logs POD_NAME -n NAMESPACE
```

### 2. Secret access issues
```bash
kubectl get secrets -n NAMESPACE
kubectl describe secret sync-service-secrets -n NAMESPACE
```

### 3. Database connectivity
```bash
# From pod
kubectl exec -it POD_NAME -n NAMESPACE -- sh
telnet sync-service-cluster.mongodb.net 27017
```

### 4. Network issues
```bash
# Test network policies
kubectl get networkpolicies -n NAMESPACE
kubectl describe networkpolicy POD_NAME -n NAMESPACE
```

---

## Next Steps

1. ✅ Review all documentation in this repository
2. ✅ Set up GCP project and resources
3. ✅ Configure MongoDB Atlas
4. ✅ Set up Jenkins pipeline
5. ✅ Deploy to QA environment
6. ✅ Configure monitoring and alerting
7. ✅ Test Blue/Green deployment
8. ✅ Document runbooks for your team
9. ✅ Set up on-call rotation
10. ✅ Plan for disaster recovery drills

---

## Support & Documentation

- **GKE Docs**: https://cloud.google.com/kubernetes-engine/docs
- **MongoDB Atlas**: https://docs.mongodb.com/manual/
- **Kubernetes**: https://kubernetes.io/docs/
- **Jenkins**: https://www.jenkins.io/doc/

For issues, check the troubleshooting section or consult team documentation.
