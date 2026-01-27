# Smart ATP - ECS Deployment Scripts

## Useful Scripts

### Deployment

**[build-and-push-images.ps1](file:///d:/Bhoomil_PC/smart-atp/build-and-push-images.ps1)**
- Builds Docker images and pushes to ECR
- Use when you update application code

**[redeploy-lb-and-services.ps1](file:///d:/Bhoomil_PC/smart-atp/redeploy-lb-and-services.ps1)**
- Complete redeployment of load balancers and ECS services
- Deletes old stacks and creates fresh deployment

### Verification

**[final-status-check.ps1](file:///d:/Bhoomil_PC/smart-atp/final-status-check.ps1)**
- Quick status check of all services
- Shows service status, running tasks, and ALB DNS

**[verify-complete-deployment.ps1](file:///d:/Bhoomil_PC/smart-atp/verify-complete-deployment.ps1)**
- Comprehensive verification
- Checks services, tasks, target health, and tests endpoint

## Quick Commands

### Check Status
```powershell
.\final-status-check.ps1
```

### Full Verification
```powershell
.\verify-complete-deployment.ps1
```

### Rebuild and Push Images
```powershell
.\build-and-push-images.ps1
```

### Redeploy Everything
```powershell
.\redeploy-lb-and-services.ps1
```

## Current Deployment

- **Cluster**: `ecs-smart-atp-adaptscaletechnologies-cluster`
- **Services**: API (2 tasks), Report (1 task), Worker (1 task)
- **Load Balancer**: `smart-atp-adaptscaletechnologies-alb`
- **Health Check**: `/HealthCheck`

## Notes

- Services are deployed using AWS CLI (not CloudFormation) to avoid timeout issues
- Load balancer stacks may show DELETE_FAILED when in use - this is normal
- Wait 2-3 minutes after deployment for health checks to pass
