# CloudEagle - DevOps Assignment Solution

This repository contains a complete CI/CD and Infrastructure solution for a Spring Boot backend service (sync-service) deployed on GCP.

## Project Structure

```
├── README.md
├── PART_1_CI_CD_DESIGN.md
├── PART_2_INFRASTRUCTURE_DESIGN.md
├── Jenkinsfile
├── architecture-diagram.md
├── config/
│   ├── qa.env
│   ├── staging.env
│   ├── prod.env
│   └── secrets-template.md
├── scripts/
│   ├── deploy.sh
│   ├── rollback.sh
│   └── health-check.sh
└── kubernetes/
    ├── deployment-template.yaml
    ├── service.yaml
    └── ingress.yaml
```

## Quick Start

1. **Review CI/CD Design**: See [PART_1_CI_CD_DESIGN.md](PART_1_CI_CD_DESIGN.md)
2. **Review Infrastructure Design**: See [PART_2_INFRASTRUCTURE_DESIGN.md](PART_2_INFRASTRUCTURE_DESIGN.md)
3. **Jenkins Setup**: Configure using the provided [Jenkinsfile](Jenkinsfile)
4. **Deployment**: Use scripts in `scripts/` directory

## Key Features

✅ Multi-environment CI/CD pipeline (QA, Staging, Prod)  
✅ Blue/Green deployment strategy  
✅ Automated rollback capability  
✅ Secure secrets management  
✅ GCP-optimized infrastructure (GKE)  
✅ Auto-scaling configuration  
✅ Monitoring & logging integration  

---

## Assignment Overview

### Part 1: Deployment & CI/CD Design
- Branching strategy for safe deployments
- Jenkins pipeline with PR and merge workflows
- Configuration and secrets management
- Blue/Green deployment strategy

### Part 2: Infrastructure Design
- GKE-based deployment (Kubernetes on GCP)
- MongoDB Atlas hosting
- VPC networking and security
- IAM and secrets management
- Monitoring with Cloud Logging & Cloud Monitoring
