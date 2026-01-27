# Complete ECS Deployment - README

## Deployment Scripts

### 1. Deploy Load Balancers
**File:** `deploy-lb-final.ps1`

**What it does:**
- Deploys ALB (Application Load Balancer)
- Deploys NLB (Network Load Balancer)
- Configures health check path: `/HealthCheck` (case-sensitive!)
- Uses shortened resource names (32-char AWS limit)

**Usage:**
```powershell
cd smart-atp-cloudformation
.\deploy-lb-final.ps1
```

**Resource Names:**
- ALB: `adaptscaletechnologies-alb` (27 chars)
- NLB: `adaptscaletechnologies-nlb` (27 chars)
- ALB Target Group: `adaptscaletechnologies-api-tg` (29 chars)
- NLB Target Group: `adaptscaletechnologies-rpt-tg` (29 chars)

---

### 2. Deploy ECS Services
**File:** `deploy-services-simple.ps1`

**What it does:**
- Deploys API Service (2 tasks) → ALB
- Deploys Report Service (1 task) → NLB
- Deploys Worker Service (1 task) → No LB
- Automatically finds security group from networking stack

**Usage:**
```powershell
cd smart-atp-cloudformation
.\deploy-services-simple.ps1
```

**Or with explicit security group:**
```powershell
$sg = aws cloudformation describe-stacks --stack-name smart-atp-adaptscaletechnologies-networking --region us-east-1 --query "Stacks[0].Outputs[?OutputKey=='EcsSecurityGroup'].OutputValue" --output text
.\deploy-services-simple.ps1 -EcsSecurityGroup $sg
```

---

## Important Fixes Applied

### 1. Health Check Path (CRITICAL!)
- ✅ **Correct:** `/HealthCheck` (capital H and C)
- ❌ **Wrong:** `/healthcheck` (lowercase)
- .NET applications are case-sensitive for routes

### 2. Resource Name Length (AWS Limit: 32 chars)
All resource names shortened to fit AWS 32-character limit:
- Removed `ecs-smart-atp-` prefix
- Used abbreviations where needed (`rpt` for report)

### 3. Security Group Discovery
Service deployment script tries multiple sources:
1. Provided parameter
2. Security groups stack
3. Networking stack
4. Search by name

---

## Deployment Order

1. **ECS Cluster & Task Definitions** (already deployed)
2. **Load Balancers** ← Run `deploy-lb-final.ps1`
3. **ECS Services** ← Run `deploy-services-simple.ps1`

---

## Troubleshooting

### Circuit Breaker Triggered
**Cause:** Health check failures
**Fix:** Verify health check path is `/HealthCheck` (case-sensitive)

### Name Too Long Error
**Cause:** Resource name exceeds 32 characters
**Fix:** All names already shortened in templates

### Security Group Not Found
**Cause:** Script can't find ECS security group
**Fix:** Pass security group explicitly:
```powershell
$sg = aws cloudformation describe-stacks --stack-name smart-atp-adaptscaletechnologies-networking --region us-east-1 --query "Stacks[0].Outputs[?OutputKey=='EcsSecurityGroup'].OutputValue" --output text
.\deploy-services-simple.ps1 -EcsSecurityGroup $sg
```

---

## Verification

After deployment, verify:
```powershell
# Check service status
aws ecs describe-services --cluster ecs-smart-atp-adaptscaletechnologies-cluster --services ecs-smart-atp-adaptscaletechnologies-service --region us-east-1 --query "services[0].{Status:status,Running:runningCount,Desired:desiredCount}"

# Check target health
$tgArn = aws cloudformation describe-stacks --stack-name smart-atp-adaptscaletechnologies-alb --region us-east-1 --query "Stacks[0].Outputs[?OutputKey=='TargetGroupArn'].OutputValue" --output text
aws elbv2 describe-target-health --target-group-arn $tgArn --region us-east-1

# Test health check
$albDns = aws elbv2 describe-load-balancers --region us-east-1 --query "LoadBalancers[?LoadBalancerName=='adaptscaletechnologies-alb'].DNSName" --output text
curl "http://$albDns/HealthCheck"
```
