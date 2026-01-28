# Smart ATP - Quick Deployment Reference

## 🚀 Single Command Deployment

```powershell
# Step 1: Upload templates (first time only)
.\upload-templates-to-s3.ps1

# Step 2: Deploy everything
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

**That's it!** Wait 30-45 minutes for deployment to complete.

---

## 📋 Available Commands

### Deploy Stack
```powershell
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

### Monitor Deployment
```powershell
.\monitor-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

### Upload Templates
```powershell
.\upload-templates-to-s3.ps1
```

### Delete Stack
```powershell
.\cleanup-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

---

## 🎯 Different Clients

```powershell
# Adapt Scale Technologies
.\deploy-root-stack.ps1 -ClientName "adaptscaletechnologies"

# Ruhof
.\deploy-root-stack.ps1 -ClientName "ruhof"

# Staging
.\deploy-root-stack.ps1 -ClientName "staging"

# PC Test
.\deploy-root-stack.ps1 -ClientName "pctest"
```

---

## 📦 What Gets Deployed

✅ 14 Modules (100+ AWS Resources):
1. Networking (VPC, Subnets, Security Groups)
2. DNS & ACM (SSL Certificate)
3. ECR (Container Repositories)
4. S3 (Storage Buckets)
5. CloudFront (CDN)
6. IAM (Roles & Policies)
7. Secrets Manager
8. RDS Database
9. ECS Cluster & Tasks
10. Load Balancers (ALB & NLB)
11. ECS Services (API, Report, Worker)
12. API Gateway (WebSocket)
13. CI/CD Pipelines
14. EventBridge Rules

---

## ⏱️ Deployment Time

- **Full deployment**: 30-45 minutes
- **Updates**: 10-20 minutes

---

## 📊 Post-Deployment

After deployment completes:

```powershell
# 1. Push Docker images
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <account>.dkr.ecr.us-east-1.amazonaws.com
docker tag smart-atp-api:latest <account>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-adaptscaletechnologies:latest
docker push <account>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-adaptscaletechnologies:latest

# 2. Update secrets
aws secretsmanager update-secret --secret-id prod/SmartATP/adaptscaletechnologies --secret-string '{...}'

# 3. Upload frontend
aws s3 sync dist/ s3://adaptscaletechnologies.com/ --delete

# 4. Configure EventBridge
cd 14-eventbridge
.\setup-api-key.ps1
```

---

## 🔍 Troubleshooting

### Check deployment status
```powershell
.\monitor-root-stack.ps1 -ClientName "adaptscaletechnologies"
```

### View events
```powershell
aws cloudformation describe-stack-events --stack-name smart-atp-adaptscaletechnologies --region us-east-1
```

### Check outputs
```powershell
aws cloudformation describe-stacks --stack-name smart-atp-adaptscaletechnologies --query 'Stacks[0].Outputs'
```

---

## 💡 Tips

- **First deployment?** Run `upload-templates-to-s3.ps1` first
- **Updating?** Just run `deploy-root-stack.ps1` again
- **Testing changes?** Use `-CreateChangeSet` flag to preview
- **Multiple clients?** Use different `-ClientName` values

---

## 📖 Full Documentation

See `ROOT-STACK-DEPLOYMENT.md` for complete guide.
