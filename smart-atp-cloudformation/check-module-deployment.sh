#!/bin/bash

# Smart ATP CloudFormation - Module-by-Module Deployment Checker
# Usage: ./check-module-deployment.sh <client-name>
# This script checks each module individually and shows deployment status

CLIENT_NAME=${1:-ruhof}
REGION="us-east-1"

# Color codes for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo "========================================="
echo "Smart ATP - Module Deployment Checker"
echo "Client: $CLIENT_NAME"
echo "Region: $REGION"
echo "========================================="

# Function to check deployment status
check_status() {
    if [ "$1" != "None" ] && [ -n "$1" ] && [ "$1" != "NOT FOUND" ]; then
        echo -e "${GREEN}✅ DEPLOYED${NC} - $1"
        return 0
    else
        echo -e "${RED}❌ NOT DEPLOYED${NC}"
        return 1
    fi
}

# # ============================================================================
# # Module 1: Networking (VPC, Subnets, Security Groups)
# # ============================================================================
# echo -e "\n${BLUE}[1/14] Module: Networking${NC}"
# echo "Template: 01-networking/vpc.yaml"
# echo -n "Status: "

# VPC_ID=$(aws ec2 describe-vpcs \
#   --filters "Name=tag:Name,Values=ecs-smart-atp-${CLIENT_NAME}-vpc" \
#   --query "Vpcs[0].VpcId" \
#   --output text 2>/dev/null)

# if check_status "$VPC_ID"; then
#     echo "  VPC ID: $VPC_ID"
    
#     # Check subnets
#     SUBNET_COUNT=$(aws ec2 describe-subnets \
#       --filters "Name=tag:Name,Values=ecs-smart-atp-${CLIENT_NAME}-*" \
#       --query "length(Subnets)" \
#       --output text 2>/dev/null)
#     echo "  Subnets: $SUBNET_COUNT/4"
    
#     # Check security groups
#     SG_COUNT=$(aws ec2 describe-security-groups \
#       --filters "Name=tag:Name,Values=ecs-smart-atp-${CLIENT_NAME}-*" \
#       --query "length(SecurityGroups)" \
#       --output text 2>/dev/null)
#     echo "  Security Groups: $SG_COUNT/4"
    
#     # Check NAT Gateway
#     NAT_STATE=$(aws ec2 describe-nat-gateways \
#       --filter "Name=tag:Name,Values=ecs-smart-atp-${CLIENT_NAME}-nat" \
#       --query "NatGateways[0].State" \
#       --output text 2>/dev/null)
#     echo "  NAT Gateway: $NAT_STATE"
# fi

# # ============================================================================
# # Module 2: DNS & ACM (SSL Certificate)
# # ============================================================================
# echo -e "\n${BLUE}[2/14] Module: DNS & ACM${NC}"
# echo "Template: 02-dns-acm/certificate.yaml"
# echo -n "Status: "

# CERT_ARN=$(aws acm list-certificates \
#   --query "CertificateSummaryList[?contains(DomainName,'${CLIENT_NAME}')].CertificateArn" \
#   --output text 2>/dev/null | head -1)

# if check_status "$CERT_ARN"; then
#     CERT_STATUS=$(aws acm describe-certificate \
#       --certificate-arn "$CERT_ARN" \
#       --query "Certificate.Status" \
#       --output text 2>/dev/null)
#     CERT_DOMAIN=$(aws acm describe-certificate \
#       --certificate-arn "$CERT_ARN" \
#       --query "Certificate.DomainName" \
#       --output text 2>/dev/null)
#     echo "  Certificate Status: $CERT_STATUS"
#     echo "  Domain: $CERT_DOMAIN"
# fi



# ============================================================================
# Module 3: ECR (Container Registries)
# ============================================================================
echo -e "\n${BLUE}[3/14] Module: ECR${NC}"
echo "Template: 03-ecr/repositories.yaml"
echo -n "Status: "

ECR_COUNT=$(aws ecr describe-repositories \
  --query "length(repositories[?contains(repositoryName,'ecs-smart-atp-${CLIENT_NAME}')])" \
  --output text 2>/dev/null)

if [ "$ECR_COUNT" -gt 0 ] 2>/dev/null; then
    echo -e "${GREEN}✅ DEPLOYED${NC} - $ECR_COUNT/3 repositories"
    
    # List repositories
    aws ecr describe-repositories \
      --query "repositories[?contains(repositoryName,'ecs-smart-atp-${CLIENT_NAME}')].repositoryName" \
      --output text 2>/dev/null | tr '\t' '\n' | while read repo; do
        echo "  - $repo"
    done
else
    echo -e "${RED}❌ NOT DEPLOYED${NC}"
fi

# # ============================================================================
# # Module 4: S3 (Storage Buckets)
# # ============================================================================
# echo -e "\n${BLUE}[4/14] Module: S3${NC}"
# echo "Template: 04-s3/buckets.yaml"
# echo -n "Status: "

# S3_BUCKETS=$(aws s3 ls 2>/dev/null | grep -E "(${CLIENT_NAME}|ecs-smart-atp-${CLIENT_NAME}|pipeline-imagedefinitions-${CLIENT_NAME})" | wc -l)

# if [ "$S3_BUCKETS" -gt 0 ] 2>/dev/null; then
#     echo -e "${GREEN}✅ DEPLOYED${NC} - $S3_BUCKETS/3 buckets"
    
#     # List buckets
#     aws s3 ls 2>/dev/null | grep -E "(${CLIENT_NAME}|ecs-smart-atp-${CLIENT_NAME}|pipeline-imagedefinitions-${CLIENT_NAME})" | awk '{print "  - " $3}'
# else
#     echo -e "${RED}❌ NOT DEPLOYED${NC}"
# fi

# # ============================================================================
# # Module 5: CloudFront (CDN Distribution)
# # ============================================================================
# echo -e "\n${BLUE}[5/14] Module: CloudFront${NC}"
# echo "Template: 05-cloudfront/distribution.yaml"
# echo -n "Status: "

# CF_ID=$(aws cloudfront list-distributions \
#   --query "DistributionList.Items[?contains(Aliases.Items[0],'${CLIENT_NAME}')].Id" \
#   --output text 2>/dev/null)

# if check_status "$CF_ID"; then
#     CF_STATUS=$(aws cloudfront list-distributions \
#       --query "DistributionList.Items[?contains(Aliases.Items[0],'${CLIENT_NAME}')].Status" \
#       --output text 2>/dev/null)
#     CF_DOMAIN=$(aws cloudfront list-distributions \
#       --query "DistributionList.Items[?contains(Aliases.Items[0],'${CLIENT_NAME}')].DomainName" \
#       --output text 2>/dev/null)
#     echo "  Distribution ID: $CF_ID"
#     echo "  Status: $CF_STATUS"
#     echo "  Domain: $CF_DOMAIN"
# fi

# # ============================================================================
# # Module 6: IAM (Roles & Policies)
# # ============================================================================
# echo -e "\n${BLUE}[6/14] Module: IAM${NC}"
# echo "Template: 06-iam/roles-policies.yaml"
# echo -n "Status: "

# IAM_COUNT=$(aws iam list-roles \
#   --query "length(Roles[?contains(RoleName,'smart-atp-${CLIENT_NAME}')])" \
#   --output text 2>/dev/null)

# if [ "$IAM_COUNT" -gt 0 ] 2>/dev/null; then
#     echo -e "${GREEN}✅ DEPLOYED${NC} - $IAM_COUNT/4 roles"
    
#     # List roles
#     aws iam list-roles \
#       --query "Roles[?contains(RoleName,'smart-atp-${CLIENT_NAME}')].RoleName" \
#       --output text 2>/dev/null | tr '\t' '\n' | while read role; do
#         echo "  - $role"
#     done
# else
#     echo -e "${RED}❌ NOT DEPLOYED${NC}"
# fi

# # ============================================================================
# # Module 7: Secrets Manager
# # ============================================================================
# echo -e "\n${BLUE}[7/14] Module: Secrets Manager${NC}"
# echo "Template: 07-secrets/secrets-manager.yaml"
# echo -n "Status: "

# SECRET_COUNT=$(aws secretsmanager list-secrets \
#   --query "length(SecretList[?contains(Name,'SmartATP/${CLIENT_NAME}')])" \
#   --output text 2>/dev/null)

# if [ "$SECRET_COUNT" -gt 0 ] 2>/dev/null; then
#     echo -e "${GREEN}✅ DEPLOYED${NC} - $SECRET_COUNT/3 secrets"
    
#     # List secrets
#     aws secretsmanager list-secrets \
#       --query "SecretList[?contains(Name,'SmartATP/${CLIENT_NAME}')].Name" \
#       --output text 2>/dev/null | tr '\t' '\n' | while read secret; do
#         echo "  - $secret"
#     done
# else
#     echo -e "${RED}❌ NOT DEPLOYED${NC}"
# fi

# # ============================================================================
# # Module 8: Database (RDS MySQL)
# # ============================================================================
# echo -e "\n${BLUE}[8/14] Module: Database${NC}"
# echo "Template: 08-database/rds.yaml"
# echo -n "Status: "

# RDS_ID=$(aws rds describe-db-instances \
#   --db-instance-identifier "ecssmartatp${CLIENT_NAME}prod" \
#   --query "DBInstances[0].DBInstanceIdentifier" \
#   --output text 2>/dev/null)

# if check_status "$RDS_ID"; then
#     RDS_STATUS=$(aws rds describe-db-instances \
#       --db-instance-identifier "ecssmartatp${CLIENT_NAME}prod" \
#       --query "DBInstances[0].DBInstanceStatus" \
#       --output text 2>/dev/null)
#     RDS_ENDPOINT=$(aws rds describe-db-instances \
#       --db-instance-identifier "ecssmartatp${CLIENT_NAME}prod" \
#       --query "DBInstances[0].Endpoint.Address" \
#       --output text 2>/dev/null)
#     echo "  DB Instance: $RDS_ID"
#     echo "  Status: $RDS_STATUS"
#     echo "  Endpoint: $RDS_ENDPOINT"
# fi

# # ============================================================================
# # Module 9: ECS (Cluster & Task Definitions)
# # ============================================================================
# echo -e "\n${BLUE}[9/14] Module: ECS${NC}"
# echo "Template: 09-ecs/cluster.yaml, task-definitions.yaml"
# echo -n "Status: "

# ECS_CLUSTER=$(aws ecs describe-clusters \
#   --clusters "ecs-smart-atp-${CLIENT_NAME}-cluster" \
#   --query "clusters[0].clusterName" \
#   --output text 2>/dev/null)

# if check_status "$ECS_CLUSTER"; then
#     ECS_STATUS=$(aws ecs describe-clusters \
#       --clusters "ecs-smart-atp-${CLIENT_NAME}-cluster" \
#       --query "clusters[0].status" \
#       --output text 2>/dev/null)
    
#     TASK_DEF_COUNT=$(aws ecs list-task-definitions \
#       --family-prefix "ecs-smart-atp-${CLIENT_NAME}" \
#       --query "length(taskDefinitionArns)" \
#       --output text 2>/dev/null)
    
#     echo "  Cluster: $ECS_CLUSTER"
#     echo "  Status: $ECS_STATUS"
#     echo "  Task Definitions: $TASK_DEF_COUNT/3"
# fi

# # ============================================================================
# # Module 10: Load Balancing (ALB & NLB)
# # ============================================================================
# echo -e "\n${BLUE}[10/14] Module: Load Balancing${NC}"
# echo "Template: 10-load-balancing/alb.yaml, nlb.yaml"
# echo -n "Status: "

# ALB_ARN=$(aws elbv2 describe-load-balancers \
#   --names "ecs-smart-atp-${CLIENT_NAME}-alb" \
#   --query "LoadBalancers[0].LoadBalancerArn" \
#   --output text 2>/dev/null)

# if check_status "$ALB_ARN"; then
#     ALB_STATE=$(aws elbv2 describe-load-balancers \
#       --names "ecs-smart-atp-${CLIENT_NAME}-alb" \
#       --query "LoadBalancers[0].State.Code" \
#       --output text 2>/dev/null)
    
#     NLB_STATE=$(aws elbv2 describe-load-balancers \
#       --names "ecs-smart-atp-${CLIENT_NAME}-report-nlb" \
#       --query "LoadBalancers[0].State.Code" \
#       --output text 2>/dev/null)
    
#     echo "  ALB: $ALB_STATE"
#     echo "  NLB: $NLB_STATE"
# fi

# # ============================================================================
# # Module 11: Services (ECS Services)
# # ============================================================================
# echo -e "\n${BLUE}[11/14] Module: ECS Services${NC}"
# echo "Template: 11-services/*.yaml"
# echo -n "Status: "

# SERVICE_COUNT=$(aws ecs list-services \
#   --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
#   --query "length(serviceArns)" \
#   --output text 2>/dev/null)

# if [ "$SERVICE_COUNT" -gt 0 ] 2>/dev/null; then
#     echo -e "${GREEN}✅ DEPLOYED${NC} - $SERVICE_COUNT/3 services"
    
#     # Check each service
#     for service in "ecs-smart-atp-${CLIENT_NAME}-service" "ecs-smart-atp-${CLIENT_NAME}-report-service" "ecs-smart-atp-${CLIENT_NAME}-worker-service"; do
#         SERVICE_STATUS=$(aws ecs describe-services \
#           --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
#           --services "$service" \
#           --query "services[0].status" \
#           --output text 2>/dev/null)
        
#         if [ "$SERVICE_STATUS" != "None" ] && [ -n "$SERVICE_STATUS" ]; then
#             RUNNING=$(aws ecs describe-services \
#               --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
#               --services "$service" \
#               --query "services[0].runningCount" \
#               --output text 2>/dev/null)
#             DESIRED=$(aws ecs describe-services \
#               --cluster "ecs-smart-atp-${CLIENT_NAME}-cluster" \
#               --services "$service" \
#               --query "services[0].desiredCount" \
#               --output text 2>/dev/null)
#             echo "  - $service: $SERVICE_STATUS ($RUNNING/$DESIRED tasks)"
#         fi
#     done
# else
#     echo -e "${RED}❌ NOT DEPLOYED${NC}"
# fi

# # ============================================================================
# # Module 12: API Gateway (WebSocket)
# # ============================================================================
# echo -e "\n${BLUE}[12/14] Module: API Gateway${NC}"
# echo "Template: 12-apigateway/websocket.yaml"
# echo -n "Status: "

# API_ID=$(aws apigatewayv2 get-apis \
#   --query "Items[?Name=='SmartATP-${CLIENT_NAME}-WS'].ApiId" \
#   --output text 2>/dev/null)

# if check_status "$API_ID"; then
#     API_ENDPOINT=$(aws apigatewayv2 get-api \
#       --api-id "$API_ID" \
#       --query "ApiEndpoint" \
#       --output text 2>/dev/null)
#     echo "  API ID: $API_ID"
#     echo "  Endpoint: $API_ENDPOINT"
# fi

# # ============================================================================
# # Module 13: Pipeline (CI/CD)
# # ============================================================================
# echo -e "\n${BLUE}[13/14] Module: CodePipeline${NC}"
# echo "Template: 13-pipeline/*.yaml"
# echo -n "Status: "

# PIPELINE_COUNT=$(aws codepipeline list-pipelines \
#   --query "length(pipelines[?contains(name,'smart-atp-${CLIENT_NAME}')])" \
#   --output text 2>/dev/null)

# if [ "$PIPELINE_COUNT" -gt 0 ] 2>/dev/null; then
#     echo -e "${GREEN}✅ DEPLOYED${NC} - $PIPELINE_COUNT/3 pipelines"
    
#     # List pipelines
#     aws codepipeline list-pipelines \
#       --query "pipelines[?contains(name,'smart-atp-${CLIENT_NAME}')].name" \
#       --output text 2>/dev/null | tr '\t' '\n' | while read pipeline; do
#         echo "  - $pipeline"
#     done
# else
#     echo -e "${RED}❌ NOT DEPLOYED${NC}"
# fi

# # ============================================================================
# # Module 14: EventBridge (Event-Driven Jobs)
# # ============================================================================
# echo -e "\n${BLUE}[14/14] Module: EventBridge${NC}"
# echo "Template: 14-eventbridge/*.yaml"
# echo -n "Status: "

# RULE_COUNT=$(aws events list-rules \
#   --query "length(Rules[?contains(Name,'smart-atp-${CLIENT_NAME}')])" \
#   --output text 2>/dev/null)

# if [ "$RULE_COUNT" -gt 0 ] 2>/dev/null; then
#     echo -e "${GREEN}✅ DEPLOYED${NC} - $RULE_COUNT/4 rules"
    
#     # List rules
#     aws events list-rules \
#       --query "Rules[?contains(Name,'smart-atp-${CLIENT_NAME}')].Name" \
#       --output text 2>/dev/null | tr '\t' '\n' | while read rule; do
#         STATE=$(aws events describe-rule \
#           --name "$rule" \
#           --query "State" \
#           --output text 2>/dev/null)
#         echo "  - $rule: $STATE"
#     done
# else
#     echo -e "${RED}❌ NOT DEPLOYED${NC}"
# fi

# ============================================================================
# Summary
# ============================================================================
echo -e "\n========================================="
echo "Deployment Summary"
echo "========================================="

# Count deployed modules
DEPLOYED=0
TOTAL=14

# Check each module again for summary
[ "$VPC_ID" != "None" ] && [ -n "$VPC_ID" ] && ((DEPLOYED++))
[ "$CERT_ARN" != "None" ] && [ -n "$CERT_ARN" ] && ((DEPLOYED++))
[ "$ECR_COUNT" -gt 0 ] 2>/dev/null && ((DEPLOYED++))
[ "$S3_BUCKETS" -gt 0 ] 2>/dev/null && ((DEPLOYED++))
[ "$CF_ID" != "None" ] && [ -n "$CF_ID" ] && ((DEPLOYED++))
[ "$IAM_COUNT" -gt 0 ] 2>/dev/null && ((DEPLOYED++))
[ "$SECRET_COUNT" -gt 0 ] 2>/dev/null && ((DEPLOYED++))
[ "$RDS_ID" != "None" ] && [ -n "$RDS_ID" ] && ((DEPLOYED++))
[ "$ECS_CLUSTER" != "None" ] && [ -n "$ECS_CLUSTER" ] && ((DEPLOYED++))
[ "$ALB_ARN" != "None" ] && [ -n "$ALB_ARN" ] && ((DEPLOYED++))
[ "$SERVICE_COUNT" -gt 0 ] 2>/dev/null && ((DEPLOYED++))
[ "$API_ID" != "None" ] && [ -n "$API_ID" ] && ((DEPLOYED++))
[ "$PIPELINE_COUNT" -gt 0 ] 2>/dev/null && ((DEPLOYED++))
[ "$RULE_COUNT" -gt 0 ] 2>/dev/null && ((DEPLOYED++))

PERCENTAGE=$((DEPLOYED * 100 / TOTAL))

echo "Modules Deployed: $DEPLOYED/$TOTAL ($PERCENTAGE%)"

if [ $DEPLOYED -eq $TOTAL ]; then
    echo -e "${GREEN}✅ All modules deployed successfully!${NC}"
elif [ $DEPLOYED -eq 0 ]; then
    echo -e "${RED}❌ No modules deployed yet${NC}"
    echo -e "${YELLOW}💡 Run deployment commands to get started${NC}"
else
    echo -e "${YELLOW}⚠️  Partial deployment - $((TOTAL - DEPLOYED)) modules remaining${NC}"
fi

echo "========================================="
