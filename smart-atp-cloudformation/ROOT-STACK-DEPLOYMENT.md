# Smart ATP CloudFormation - Root Stack Deployment Guide

## Overview

This guide explains how to deploy the entire Smart ATP infrastructure using a **single command** via the root stack approach.

## Quick Start

### 1. Upload Templates to S3
```powershell
.\upload-templates-to-s3.ps1
```

### 2. Deploy Root Stack
```powershell
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

That's it! The entire infrastructure (all 14 modules) will be deployed automatically.

---

## Prerequisites

- ✅ AWS CLI configured with credentials
- ✅ PowerShell 5.1 or later
- ✅ Admin access to AWS account
- ✅ Domain registered in Route53 (for DNS/ACM modules)
- ✅ Parameter file exists in `parameters/` directory

---

## Available Scripts

### 📤 upload-templates-to-s3.ps1
Uploads all CloudFormation templates to S3 bucket for nested stack deployment.

**Usage:**
```powershell
.\upload-templates-to-s3.ps1 -Region "us-east-1" -Profile "smart"
```

**What it does:**
- Creates S3 bucket if needed
- Enables versioning
- Validates all templates
- Uploads templates maintaining directory structure

---

### 🚀 deploy-root-stack.ps1
Main deployment script - deploys entire infrastructure.

**Usage:**
```powershell
# Basic deployment
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"

# With custom parameters
.\deploy-root-stack.ps1 `
    -ClientName "ruhof" `
    -Region "us-east-1" `
    -Profile "smart" `
    -ParameterFile "parameters\ruhof.json"

# Skip template upload (if already uploaded)
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies" -SkipTemplateUpload

# Create change set for review (doesn't deploy)
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies" -CreateChangeSet
```

**What it does:**
1. Validates prerequisites
2. Uploads templates to S3 (unless skipped)
3. Validates root template
4. Checks if stack exists (create vs update)
5. Deploys root stack
6. Monitors deployment progress
7. Displays outputs

**Deployment time:** 30-45 minutes

---

### 📊 monitor-root-stack.ps1
Monitor ongoing deployment status.

**Usage:**
```powershell
.\monitor-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

**What it shows:**
- Current stack status
- All nested stack statuses
- Recent events

---

### 🗑️ cleanup-root-stack.ps1
Safely delete entire stack and all resources.

**Usage:**
```powershell
.\cleanup-root-stack.ps1 -ClientName "adaptscaletechnologies"

# Force deletion without confirmation
.\cleanup-root-stack.ps1 -ClientName "adaptscaletechnologies" -Force
```

**⚠️ WARNING:** This deletes ALL resources including databases!

---

## Deployment Workflow

### For New Client

```powershell
# 1. Create parameter file
Copy-Item parameters\adaptscaletechnologies.json parameters\newclient.json
# Edit parameters\newclient.json with client-specific values

# 2. Upload templates
.\upload-templates-to-s3.ps1

# 3. Deploy stack
.\deploy-root-stack.ps1 -ClientName "newclient"

# 4. Wait for completion (30-45 minutes)
# Script will monitor automatically

# 5. Post-deployment tasks
# - Push Docker images to ECR
# - Update Secrets Manager
# - Upload frontend to S3
# - Configure EventBridge API key
```

---

## What Gets Deployed

The root stack deploys all 14 modules in proper order:

1. **Networking** - VPC, Subnets, Security Groups
2. **DNS & ACM** - SSL Certificate, DNS Records
3. **ECR** - Container Repositories
4. **S3** - Storage Buckets
5. **CloudFront** - CDN Distribution
6. **IAM** - Roles & Policies
7. **Secrets** - Secrets Manager
8. **Database** - RDS MySQL
9. **ECS** - Cluster & Task Definitions
10. **Load Balancing** - ALB & NLB
11. **Services** - API, Report, Worker
12. **API Gateway** - WebSocket API
13. **Pipeline** - CI/CD Pipelines
14. **EventBridge** - Event Rules

---

## Stack Outputs

After deployment, you'll get:

- `FrontendUrl` - https://adaptscaletechnologies.com
- `AdminUrl` - https://admin.adaptscaletechnologies.com
- `ApiUrl` - https://api.adaptscaletechnologies.com
- `ReportUrl` - https://report.adaptscaletechnologies.com
- `WebSocketUrl` - wss://ws.adaptscaletechnologies.com
- `DatabaseEndpoint` - RDS endpoint
- `SecretName` - Secrets Manager secret name
- `ClusterName` - ECS cluster name
- `FrontendBucket` - S3 bucket name
- `PipelineArtifactsBucket` - Pipeline artifacts bucket

---

## Post-Deployment Steps

### 1. Push Docker Images
```powershell
# Login to ECR
aws ecr get-login-password --region us-east-1 | `
    docker login --username AWS --password-stdin <account-id>.dkr.ecr.us-east-1.amazonaws.com

# Tag and push images
docker tag smart-atp-api:latest <account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-adaptscaletechnologies:latest
docker push <account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-adaptscaletechnologies:latest

# Repeat for report and worker images
```

### 2. Update Secrets Manager
```powershell
aws secretsmanager update-secret `
    --secret-id prod/SmartATP/adaptscaletechnologies `
    --secret-string '{
        "DB_HOST": "your-rds-endpoint",
        "DB_USER": "admin",
        "DB_PASSWORD": "auto-generated",
        "DB_NAME": "smartatp",
        "JWT_SECRET": "your-jwt-secret",
        "API_KEY": "your-api-key"
    }'
```

### 3. Upload Frontend
```powershell
# Build frontend
cd frontend
npm run build

# Upload to S3
aws s3 sync dist/ s3://adaptscaletechnologies.com/ --delete

# Invalidate CloudFront
aws cloudfront create-invalidation `
    --distribution-id <distribution-id> `
    --paths "/*"
```

### 4. Configure EventBridge
```powershell
cd 14-eventbridge
.\setup-api-key.ps1
```

---

## Updating Existing Stack

```powershell
# Deploy updates
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"

# CloudFormation will:
# - Detect changes
# - Update only modified resources
# - Maintain existing resources
```

---

## Troubleshooting

### Stack Creation Failed

**Check events:**
```powershell
.\monitor-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

**View detailed errors:**
```powershell
aws cloudformation describe-stack-events `
    --stack-name smart-atp-adaptscaletechnologies `
    --region us-east-1 `
    --max-items 50
```

### Template Upload Failed

**Verify S3 bucket:**
```powershell
aws s3 ls s3://smart-atp-cfn-templates/ --recursive
```

**Re-upload templates:**
```powershell
.\upload-templates-to-s3.ps1
```

### Rollback Occurred

CloudFormation automatically rolls back on failure. Check events to identify the issue, fix it, then redeploy.

---

## Multi-Client Deployment

Deploy for multiple clients using different parameter files:

```powershell
# Client 1
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"

# Client 2
.\deploy-root-stack.ps1 -ClientName "ruhof"

# Client 3
.\deploy-root-stack.ps1 -ClientName "staging"
```

Each deployment is completely isolated.

---

## Cost Optimization

### Development/Staging
Edit parameter file:
```json
{
  "DBInstanceClass": "db.t3.micro",
  "EnableMultiAZ": "false",
  "DesiredTaskCount": "1",
  "ContainerCPU": "256",
  "ContainerMemory": "512"
}
```

### Production
```json
{
  "DBInstanceClass": "db.t3.medium",
  "EnableMultiAZ": "true",
  "DesiredTaskCount": "2",
  "ContainerCPU": "512",
  "ContainerMemory": "1024"
}
```

---

## Best Practices

1. **Always upload templates first** - Ensures nested stacks use latest versions
2. **Use change sets for production** - Review changes before applying
3. **Tag resources properly** - Already handled by templates
4. **Enable versioning** - Automatically enabled for S3 templates bucket
5. **Backup before updates** - Take RDS snapshots before major changes
6. **Test in staging first** - Deploy to staging before production

---

## Comparison: Old vs New Approach

### Old Approach (Module-by-Module)
```powershell
.\deploy-module-05-cloudfront.ps1
.\deploy-module-06-iam.ps1
.\deploy-module-08-rds.ps1
.\deploy-module-09-ecs.ps1
.\deploy-module-10-loadbalancing.ps1
.\deploy-module-11-services.ps1
.\deploy-module-13-pipeline.ps1
.\deploy-module-14-eventbridge.ps1
# ... 14 separate commands
```

### New Approach (Root Stack)
```powershell
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"
# One command deploys everything!
```

---

## Support

For issues or questions:
1. Check CloudFormation events
2. Review stack outputs
3. Verify prerequisites
4. Check AWS service limits

---

## Summary

**Single Command Deployment:**
```powershell
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

**Deployment Time:** 30-45 minutes

**Resources Created:** 100+ AWS resources across 14 modules

**Benefits:**
- ✅ One command deployment
- ✅ Automatic dependency management
- ✅ Atomic deployments (all-or-nothing)
- ✅ Automatic rollback on failure
- ✅ Multi-client support
- ✅ Version controlled templates
