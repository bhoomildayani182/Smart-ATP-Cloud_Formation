# ECS Module Testing Guide

## Overview
This guide will help you test the ECS module deployment according to the Smart ATP setup documentation.

---

## Prerequisites (Must be deployed first)

Before testing the ECS module, ensure these modules are already deployed:

- ✅ **Module 01**: Networking (VPC, Subnets)
- ✅ **Module 02**: ACM Certificate & Route53
- ✅ **Module 03**: ECR Repositories (with Docker images pushed)
- ✅ **Module 04**: S3 Buckets
- ✅ **Module 06**: IAM Roles & Policies
- ✅ **Module 07**: Secrets Manager
- ✅ **Module 08**: RDS Database

---

## Step 1: Push Docker Images to ECR

**IMPORTANT**: This step is SEPARATE from CloudFormation and must be done manually first.

```powershell
# Build and push test images to all three ECR repositories
.\simple-build-push.ps1
```

**What this does:**
- Builds a simple Node.js test image
- Pushes to: `ecs-smart-atp-adaptscaletechnologies`
- Pushes to: `ecs-smart-atp-adaptscaletechnologies-report`
- Pushes to: `ecs-smart-atp-adaptscaletechnologies-worker`

**Verify:**
```powershell
# Check images exist in ECR
aws ecr list-images --repository-name ecs-smart-atp-adaptscaletechnologies --region us-east-1
aws ecr list-images --repository-name ecs-smart-atp-adaptscaletechnologies-report --region us-east-1
aws ecr list-images --repository-name ecs-smart-atp-adaptscaletechnologies-worker --region us-east-1
```

---

## Step 2: Deploy ECS Module (CloudFormation)

Now deploy the ECS cluster and task definitions using CloudFormation:

```powershell
# Deploy ECS module
pwsh .\smart-atp-cloudformation\deploy-module-09-ecs.ps1 `
  -ClientName adaptscaletechnologies `
  -Region us-east-1 `
  -Profile default
```

**What this deploys:**
- ECS Cluster: `ecs-smart-atp-adaptscaletechnologies-cluster`
- Task Definition: `ecs-smart-atp-adaptscaletechnologies-task-definition` (API)
- Task Definition: `ecs-smart-atp-adaptscaletechnologies-report-task-definition`
- Task Definition: `ecs-smart-atp-adaptscaletechnologies-worker-task-definition`
- CloudWatch Log Groups for all services

---

## Step 3: Verify ECS Deployment

### Check ECS Cluster
```powershell
# List clusters
aws ecs list-clusters --region us-east-1

# Describe cluster
aws ecs describe-clusters `
  --clusters smart-atp-adaptscaletechnologies-ecs-cluster `
  --region us-east-1
```

### Check Task Definitions
```powershell
# List task definitions
aws ecs list-task-definitions --region us-east-1

# Describe API task definition
aws ecs describe-task-definition `
  --task-definition ecs-smart-atp-adaptscaletechnologies-task-definition `
  --region us-east-1
```

### Check CloudWatch Log Groups
```powershell
# List log groups
aws logs describe-log-groups `
  --log-group-name-prefix /ecs/smart-atp-adaptscaletechnologies `
  --region us-east-1
```

---

## Step 4: What's Next?

After ECS module is deployed, you still need to deploy:

### Module 10: Security Groups
- Create security group for ECS tasks
- Allow ports: 80, 443, MySQL (3306)

### Module 11: Load Balancers
- **Application Load Balancer** for API service
- **Network Load Balancer** for Report service
- Target groups for health checks

### Module 12: ECS Services
- Create ECS Service for API (uses ALB)
- Create ECS Service for Report (uses NLB)
- Create ECS Service for Worker (no load balancer)

### Module 13: Route53 Records
- `api.adaptscaletechnologies.com` → ALB
- `admin.adaptscaletechnologies.com` → ALB
- `report.adaptscaletechnologies.com` → NLB

---

## Troubleshooting

### Issue: Task Definition Creation Failed
**Check:**
- ECR images exist with `:latest` tag
- IAM roles have correct permissions
- Secrets Manager secret exists

### Issue: CloudWatch Logs Not Created
**Check:**
- Log group names match task definition
- IAM execution role has CloudWatch Logs permissions

### Issue: Cannot Pull ECR Image
**Check:**
- Images were pushed successfully
- Task execution role has ECR pull permissions
- Repository URIs match in task definitions

---

## Clean Up (Optional)

To delete the ECS module:

```powershell
# Delete task definitions stack
aws cloudformation delete-stack `
  --stack-name smart-atp-adaptscaletechnologies-ecs-task-definitions `
  --region us-east-1

# Delete cluster stack
aws cloudformation delete-stack `
  --stack-name smart-atp-adaptscaletechnologies-ecs-cluster `
  --region us-east-1
```

---

## Summary

✅ **Completed:**
- Docker images built and pushed to ECR (manual step)
- ECS Cluster created
- Task Definitions created for API, Report, Worker
- CloudWatch Log Groups created

⏭️ **Next Steps:**
- Deploy Security Groups
- Deploy Load Balancers (ALB + NLB)
- Deploy ECS Services
- Configure Route53 DNS records
