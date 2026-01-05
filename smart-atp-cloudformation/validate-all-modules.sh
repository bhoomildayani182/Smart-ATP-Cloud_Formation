#!/bin/bash

# Smart ATP CloudFormation - Complete Validation Script
# Usage: ./validate-all-modules.sh <client-name>

CLIENT_NAME=${1:-ruhof}
REGION="us-east-1"

echo "========================================="
echo "Smart ATP CloudFormation Validation"
echo "Client: $CLIENT_NAME"
echo "Region: $REGION"
echo "========================================="

# Module 1: Networking
echo -e "\n[1/14] Validating Networking..."
VPC_STATE=$(aws ec2 describe-vpcs \
  --filters "Name=tag:Name,Values=ecs-smart-atp-${CLIENT_NAME}-vpc" \
  --query "Vpcs[0].State" \
  --output text 2>/dev/null)
echo "VPC State: ${VPC_STATE:-NOT FOUND}"

# Module 2: DNS & ACM
echo -e "\n[2/14] Validating ACM Certificate..."
CERT_STATUS=$(aws acm list-certificates \
  --query "CertificateSummaryList[?contains(DomainName,'${CLIENT_NAME}')].Status" \
  --output text 2>/dev/null)
echo "Certificate Status: ${CERT_STATUS:-NOT FOUND}"

# Module 3: ECR
echo -e "\n[3/14] Validating ECR Repositories..."
ECR_REPOS=$(aws ecr describe-repositories \
  --query "repositories[?contains(repositoryName,'${CLIENT_NAME}')].repositoryName" \
  --output text 2>/dev/null)
echo "ECR Repositories: ${ECR_REPOS:-NOT FOUND}"

# Module 4: S3
echo -e "\n[4/14] Validating S3 Buckets..."
S3_COUNT=$(aws s3 ls 2>/dev/null | grep -c "${CLIENT_NAME}" || echo "0")
echo "S3 Buckets Found: $S3_COUNT"

# Module 5: CloudFront
echo -e "\n[5/14] Validating CloudFront Distribution..."
CF_STATUS=$(aws cloudfront list-distributions \
  --query "DistributionList.Items[?contains(Aliases.Items[0],'${CLIENT_NAME}')].Status" \
  --output text 2>/dev/null)
echo "CloudFront Status: ${CF_STATUS:-NOT FOUND}"

# Module 6: IAM
echo -e "\n[6/14] Validating IAM Roles..."
IAM_ROLES=$(aws iam list-roles \
  --query "Roles[?contains(RoleName,'${CLIENT_NAME}')].RoleName" \
  --output text 2>/dev/null)
echo "IAM Roles: ${IAM_ROLES:-NOT FOUND}"

# Module 7: Secrets
echo -e "\n[7/14] Validating Secrets Manager..."
SECRETS=$(aws secretsmanager list-secrets \
  --query "SecretList[?contains(Name,'${CLIENT_NAME}')].Name" \
  --output text 2>/dev/null)
echo "Secrets: ${SECRETS:-NOT FOUND}"

# Module 8: Database
echo -e "\n[8/14] Validating RDS Instance..."
RDS_STATUS=$(aws rds describe-db-instances \
  --db-instance-identifier "ecssmartatp${CLIENT_NAME}prod" \
  --query "DBInstances[0].DBInstanceStatus" \
  --output text 2>/dev/null)
echo "RDS Status: ${RDS_STATUS:-NOT FOUND}"

# Module 9: ECS
echo -e "\n[9/14] Validating ECS Cluster..."
ECS_STATUS=$(aws ecs describe-clusters \
  --clusters "ecs-smart-atp-${CLIENT_NAME}-cluster" \
  --query "clusters[0].status" \
  --output text 2>/dev/null)
echo "ECS Cluster Status: ${ECS_STATUS:-NOT FOUND}"

# Module 10: Load Balancing
echo -e "\n[10/14] Validating Load Balancers..."
ALB_STATUS=$(aws elbv2 describe-load-balancers \
  --names "ecs-smart-atp-${CLIENT_NAME}-alb" \
  --query "LoadBalancers[0].State.Code" \
  --output text 2>/dev/null)
echo "ALB Status: ${ALB_STATUS:-NOT FOUND}"

# Module 11: Services
echo -e "\n[11/14] Validating ECS Services..."
SERVICE_STATUS=$(aws ecs describe-services \
  --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
  --services "ecs-smart-atp-${CLIENT_NAME}-service" \
  --query "services[0].status" \
  --output text 2>/dev/null)
echo "ECS Service Status: ${SERVICE_STATUS:-NOT FOUND}"

# Module 12: API Gateway
echo -e "\n[12/14] Validating API Gateway..."
API_ID=$(aws apigatewayv2 get-apis \
  --query "Items[?Name=='SmartATP-${CLIENT_NAME}-WS'].ApiId" \
  --output text 2>/dev/null)
echo "API Gateway ID: ${API_ID:-NOT FOUND}"

# Module 13: Pipeline
echo -e "\n[13/14] Validating CodePipeline..."
PIPELINES=$(aws codepipeline list-pipelines \
  --query "pipelines[?contains(name,'${CLIENT_NAME}')].name" \
  --output text 2>/dev/null)
echo "Pipelines: ${PIPELINES:-NOT FOUND}"

# Module 14: EventBridge
echo -e "\n[14/14] Validating EventBridge Rules..."
RULES=$(aws events list-rules \
  --query "Rules[?contains(Name,'${CLIENT_NAME}')].Name" \
  --output text 2>/dev/null)
echo "EventBridge Rules: ${RULES:-NOT FOUND}"

echo -e "\n========================================="
echo "Validation Complete!"
echo "========================================="
