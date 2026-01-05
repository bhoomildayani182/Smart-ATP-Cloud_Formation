# Smart ATP CloudFormation - Quick Validation Reference

## 🚀 Quick Start

```bash
# 1. Set your client name
export CLIENT_NAME="ruhof"  # or staging, pctest

# 2. Navigate to CloudFormation directory
cd d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation

# 3. Run complete validation
bash validate-all-modules.sh $CLIENT_NAME
```

---

## 📋 Module Validation Sequence

Follow this order when validating or deploying:

| # | Module | Template | What to Check |
|---|--------|----------|---------------|
| 1 | **Networking** | `01-networking/vpc.yaml` | VPC, 4 subnets, NAT Gateway, 4 security groups |
| 2 | **DNS & ACM** | `02-dns-acm/*.yaml` | SSL certificate (ISSUED status) |
| 3 | **ECR** | `03-ecr/repositories.yaml` | 3 repositories created |
| 4 | **S3** | `04-s3/buckets.yaml` | 3 buckets (frontend, file storage, pipeline) |
| 5 | **CloudFront** | `05-cloudfront/*.yaml` | Distribution (Deployed status) |
| 6 | **IAM** | `06-iam/roles-policies.yaml` | 4 roles with policies |
| 7 | **Secrets** | `07-secrets/secrets-manager.yaml` | 3 secrets created |
| 8 | **Database** | `08-database/*.yaml` | RDS (available status), parameter group |
| 9 | **ECS** | `09-ecs/*.yaml` | Cluster (ACTIVE), 3 task definitions |
| 10 | **Load Balancing** | `10-load-balancing/*.yaml` | ALB + NLB (active status) |
| 11 | **Services** | `11-services/*.yaml` | 3 ECS services running |
| 12 | **API Gateway** | `12-apigateway/websocket.yaml` | WebSocket API created |
| 13 | **Pipeline** | `13-pipeline/*.yaml` | 3 CodePipelines created |
| 14 | **EventBridge** | `14-eventbridge/*.yaml` | 8 destinations, 4 rules |

---

## ⚡ Quick Validation Commands

### Template Validation (Before Deployment)

```bash
# Validate single template
aws cloudformation validate-template 
  --template-body file://01-networking/vpc.yaml

# Validate all templates
for file in $(find . -name "*.yaml" -not -path "./parameters/*"); do
  echo "Validating: $file"
  aws cloudformation validate-template --template-body file://$file > /dev/null && echo "✅ Valid" || echo "❌ Invalid"
done
```

### Resource Verification (After Deployment)

```bash
# Quick health check for all resources
CLIENT_NAME="ruhof"

# VPC
aws ec2 describe-vpcs --filters "Name=tag:Name,Values=ecs-smart-atp-${CLIENT_NAME}-vpc" --query "Vpcs[0].State" --output text

# RDS
aws rds describe-db-instances --db-instance-identifier "ecssmartatp${CLIENT_NAME}prod" --query "DBInstances[0].DBInstanceStatus" --output text

# ECS Cluster
aws ecs describe-clusters --clusters "ecs-smart-atp-${CLIENT_NAME}-cluster" --query "clusters[0].status" --output text

# ECS Service
aws ecs describe-services --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" --services "ecs-smart-atp-${CLIENT_NAME}-service" --query "services[0].[status,runningCount,desiredCount]" --output table

# ALB
aws elbv2 describe-load-balancers --names "ecs-smart-atp-${CLIENT_NAME}-alb" --query "LoadBalancers[0].State.Code" --output text
```

---

## 🔍 Common Verification Patterns

### Check if Resource Exists

```bash
# Pattern: Check if resource exists and get status
aws <service> describe-<resource> \
  --<identifier> <name> \
  --query "<path-to-status>" \
  --output text
```

### List Resources by Tag/Filter

```bash
# Pattern: List resources for a client
aws <service> describe-<resources> \
  --filters "Name=tag:Name,Values=*${CLIENT_NAME}*" \
  --query "<path>[*].[<fields>]" \
  --output table
```

### Get Resource Details

```bash
# Pattern: Get detailed information
aws <service> describe-<resource> \
  --<identifier> <name> \
  --query "<path>" \
  --output json | jq .
```

---

## ⏱️ Expected Deployment Times

| Module | Deployment Time | Notes |
|--------|----------------|-------|
| Networking | 3-5 min | NAT Gateway takes longest |
| DNS & ACM | 5-30 min | Certificate validation can take time |
| ECR | 1-2 min | Fast |
| S3 | 1-2 min | Fast |
| CloudFront | 15-30 min | Distribution deployment is slow |
| IAM | 1-2 min | Fast |
| Secrets | 1-2 min | Fast |
| Database | 10-20 min | RDS creation is slow |
| ECS | 2-3 min | Fast |
| Load Balancing | 3-5 min | Moderate |
| Services | 5-10 min | Depends on task startup |
| API Gateway | 2-3 min | Fast |
| Pipeline | 1-2 min | Fast |
| EventBridge | 1-2 min | Fast |

**Total Estimated Time**: 50-90 minutes for complete stack

---

## 🚨 Critical Checks

### Before Deployment

- [ ] Route53 hosted zone exists
- [ ] AWS credentials configured
- [ ] Correct region selected
- [ ] Parameter files updated
- [ ] S3 bucket for templates created
- [ ] Templates uploaded to S3

### After Each Module

- [ ] CloudFormation stack status: `CREATE_COMPLETE`
- [ ] No error events in stack events
- [ ] All resources created successfully
- [ ] Outputs available

### After Complete Deployment

- [ ] All 14 modules deployed
- [ ] ECS services running (desired count = running count)
- [ ] Load balancers healthy
- [ ] Database accessible
- [ ] Secrets populated
- [ ] DNS records resolving

---

## 🛠️ Troubleshooting Quick Reference

| Issue | Quick Fix |
|-------|-----------|
| Template validation failed | Check YAML syntax, parameter types |
| Stack creation failed | Check CloudFormation events for error |
| Resource already exists | Delete old resource or use different client name |
| IAM permission denied | Verify user has admin access |
| VPC CIDR conflict | Use different CIDR block |
| Certificate not issued | Verify domain ownership and DNS |
| RDS connection failed | Check security group rules |
| ECS tasks not starting | Check CloudWatch logs |
| Load balancer unhealthy | Verify health check path and port |

---

## 📊 Health Check Script

```bash
#!/bin/bash
# Quick health check for deployed resources

CLIENT_NAME=${1:-ruhof}

echo "Health Check for: $CLIENT_NAME"
echo "================================"

# ECS Service Health
echo -n "ECS Service: "
RUNNING=$(aws ecs describe-services \
  --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
  --services "ecs-smart-atp-${CLIENT_NAME}-service" \
  --query "services[0].runningCount" \
  --output text 2>/dev/null)
DESIRED=$(aws ecs describe-services \
  --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
  --services "ecs-smart-atp-${CLIENT_NAME}-service" \
  --query "services[0].desiredCount" \
  --output text 2>/dev/null)

if [ "$RUNNING" == "$DESIRED" ]; then
  echo "✅ Healthy ($RUNNING/$DESIRED)"
else
  echo "⚠️  Unhealthy ($RUNNING/$DESIRED)"
fi

# RDS Health
echo -n "RDS Database: "
RDS_STATUS=$(aws rds describe-db-instances \
  --db-instance-identifier "ecssmartatp${CLIENT_NAME}prod" \
  --query "DBInstances[0].DBInstanceStatus" \
  --output text 2>/dev/null)

if [ "$RDS_STATUS" == "available" ]; then
  echo "✅ Available"
else
  echo "⚠️  $RDS_STATUS"
fi

# ALB Health
echo -n "Load Balancer: "
ALB_STATUS=$(aws elbv2 describe-load-balancers \
  --names "ecs-smart-atp-${CLIENT_NAME}-alb" \
  --query "LoadBalancers[0].State.Code" \
  --output text 2>/dev/null)

if [ "$ALB_STATUS" == "active" ]; then
  echo "✅ Active"
else
  echo "⚠️  $ALB_STATUS"
fi

echo "================================"
```

Save as `health-check.sh` and run: `bash health-check.sh ruhof`

---

## 📞 Support

For detailed validation steps, see: `implementation_plan.md`

For deployment guide, see: `README.md`
