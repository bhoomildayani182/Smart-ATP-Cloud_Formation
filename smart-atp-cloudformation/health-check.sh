#!/bin/bash
# Smart ATP - Quick Health Check Script
# Usage: ./health-check.sh <client-name>

CLIENT_NAME=${1:-ruhof}

echo "========================================="
echo "Smart ATP Health Check"
echo "Client: $CLIENT_NAME"
echo "========================================="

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

if [ "$RUNNING" == "$DESIRED" ] && [ "$RUNNING" != "None" ]; then
  echo "✅ Healthy ($RUNNING/$DESIRED tasks running)"
else
  echo "⚠️  Unhealthy ($RUNNING/$DESIRED tasks)"
fi

# Report Service Health
echo -n "Report Service: "
REPORT_RUNNING=$(aws ecs describe-services \
  --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
  --services "ecs-smart-atp-${CLIENT_NAME}-report-service" \
  --query "services[0].runningCount" \
  --output text 2>/dev/null)
REPORT_DESIRED=$(aws ecs describe-services \
  --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
  --services "ecs-smart-atp-${CLIENT_NAME}-report-service" \
  --query "services[0].desiredCount" \
  --output text 2>/dev/null)

if [ "$REPORT_RUNNING" == "$REPORT_DESIRED" ] && [ "$REPORT_RUNNING" != "None" ]; then
  echo "✅ Healthy ($REPORT_RUNNING/$REPORT_DESIRED tasks running)"
else
  echo "⚠️  Unhealthy ($REPORT_RUNNING/$REPORT_DESIRED tasks)"
fi

# Worker Service Health
echo -n "Worker Service: "
WORKER_RUNNING=$(aws ecs describe-services \
  --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
  --services "ecs-smart-atp-${CLIENT_NAME}-worker-service" \
  --query "services[0].runningCount" \
  --output text 2>/dev/null)
WORKER_DESIRED=$(aws ecs describe-services \
  --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
  --services "ecs-smart-atp-${CLIENT_NAME}-worker-service" \
  --query "services[0].desiredCount" \
  --output text 2>/dev/null)

if [ "$WORKER_RUNNING" == "$WORKER_DESIRED" ] && [ "$WORKER_RUNNING" != "None" ]; then
  echo "✅ Healthy ($WORKER_RUNNING/$WORKER_DESIRED tasks running)"
else
  echo "⚠️  Unhealthy ($WORKER_RUNNING/$WORKER_DESIRED tasks)"
fi

# RDS Health
echo -n "RDS Database: "
RDS_STATUS=$(aws rds describe-db-instances \
  --db-instance-identifier "ecssmartatp${CLIENT_NAME}prod" \
  --query "DBInstances[0].DBInstanceStatus" \
  --output text 2>/dev/null)

if [ "$RDS_STATUS" == "available" ]; then
  echo "✅ Available"
elif [ "$RDS_STATUS" == "None" ]; then
  echo "❌ Not Found"
else
  echo "⚠️  Status: $RDS_STATUS"
fi

# ALB Health
echo -n "Application Load Balancer: "
ALB_STATUS=$(aws elbv2 describe-load-balancers \
  --names "ecs-smart-atp-${CLIENT_NAME}-alb" \
  --query "LoadBalancers[0].State.Code" \
  --output text 2>/dev/null)

if [ "$ALB_STATUS" == "active" ]; then
  echo "✅ Active"
elif [ "$ALB_STATUS" == "None" ]; then
  echo "❌ Not Found"
else
  echo "⚠️  Status: $ALB_STATUS"
fi

# NLB Health
echo -n "Network Load Balancer: "
NLB_STATUS=$(aws elbv2 describe-load-balancers \
  --names "ecs-smart-atp-${CLIENT_NAME}-report-nlb" \
  --query "LoadBalancers[0].State.Code" \
  --output text 2>/dev/null)

if [ "$NLB_STATUS" == "active" ]; then
  echo "✅ Active"
elif [ "$NLB_STATUS" == "None" ]; then
  echo "❌ Not Found"
else
  echo "⚠️  Status: $NLB_STATUS"
fi

# Target Health (ALB)
echo -n "ALB Target Health: "
ALB_TG_ARN=$(aws elbv2 describe-target-groups \
  --names "ecs-smart-atp-${CLIENT_NAME}-tg" \
  --query "TargetGroups[0].TargetGroupArn" \
  --output text 2>/dev/null)

if [ "$ALB_TG_ARN" != "None" ]; then
  HEALTHY_COUNT=$(aws elbv2 describe-target-health \
    --target-group-arn $ALB_TG_ARN \
    --query "TargetHealthDescriptions[?TargetHealth.State=='healthy'] | length(@)" \
    --output text 2>/dev/null)
  TOTAL_COUNT=$(aws elbv2 describe-target-health \
    --target-group-arn $ALB_TG_ARN \
    --query "length(TargetHealthDescriptions)" \
    --output text 2>/dev/null)
  
  if [ "$HEALTHY_COUNT" == "$TOTAL_COUNT" ] && [ "$HEALTHY_COUNT" != "0" ]; then
    echo "✅ All targets healthy ($HEALTHY_COUNT/$TOTAL_COUNT)"
  else
    echo "⚠️  Some targets unhealthy ($HEALTHY_COUNT/$TOTAL_COUNT)"
  fi
else
  echo "❌ Target group not found"
fi

# CloudFront Distribution
echo -n "CloudFront Distribution: "
CF_STATUS=$(aws cloudfront list-distributions \
  --query "DistributionList.Items[?contains(Aliases.Items[0],'${CLIENT_NAME}')].Status" \
  --output text 2>/dev/null)

if [ "$CF_STATUS" == "Deployed" ]; then
  echo "✅ Deployed"
elif [ -z "$CF_STATUS" ]; then
  echo "❌ Not Found"
else
  echo "⚠️  Status: $CF_STATUS"
fi

# Certificate Status
echo -n "SSL Certificate: "
CERT_STATUS=$(aws acm list-certificates \
  --query "CertificateSummaryList[?contains(DomainName,'${CLIENT_NAME}')].Status" \
  --output text 2>/dev/null)

if [ "$CERT_STATUS" == "ISSUED" ]; then
  echo "✅ Issued"
elif [ -z "$CERT_STATUS" ]; then
  echo "❌ Not Found"
else
  echo "⚠️  Status: $CERT_STATUS"
fi

echo "========================================="
echo "Health Check Complete"
echo "========================================="
