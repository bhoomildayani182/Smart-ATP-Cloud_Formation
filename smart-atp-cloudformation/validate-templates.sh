#!/bin/bash

################################################################################
# Smart ATP CloudFormation Template Validation Script
################################################################################

set -e

echo "=================================="
echo "Smart ATP CloudFormation Validation"
echo "=================================="
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Counters
TOTAL=0
PASSED=0
FAILED=0

# Function to validate a template
validate_template() {
    local template=$1
    local name=$(basename "$template")
    
    TOTAL=$((TOTAL + 1))
    
    echo -n "Validating $name... "
    
    if aws cloudformation validate-template --template-body file://"$template" > /dev/null 2>&1; then
        echo -e "${GREEN}✓ PASSED${NC}"
        PASSED=$((PASSED + 1))
        return 0
    else
        echo -e "${RED}✗ FAILED${NC}"
        FAILED=$((FAILED + 1))
        aws cloudformation validate-template --template-body file://"$template" 2>&1 | head -5
        return 1
    fi
}

# Check if AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo -e "${RED}ERROR: AWS CLI is not installed${NC}"
    exit 1
fi

# Check if AWS credentials are configured
if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}ERROR: AWS credentials are not configured${NC}"
    exit 1
fi

echo "AWS Account: $(aws sts get-caller-identity --query Account --output text)"
echo "AWS Region: $(aws configure get region)"
echo ""

# Validate root template
echo "=== Root Template ==="
validate_template "root.yaml"
echo ""

# Validate networking templates
echo "=== Networking Templates ==="
validate_template "01-networking/vpc.yaml"
echo ""

# Validate DNS/ACM templates
echo "=== DNS & ACM Templates ==="
validate_template "02-dns-acm/acm-certificate.yaml"
validate_template "02-dns-acm/dns-records.yaml"
echo ""

# Validate ECR templates
echo "=== ECR Templates ==="
validate_template "03-ecr/repositories.yaml"
echo ""

# Validate S3 templates
echo "=== S3 Templates ==="
validate_template "04-s3/buckets.yaml"
echo ""

# Validate CloudFront templates
echo "=== CloudFront Templates ==="
validate_template "05-cloudfront/function.yaml"
validate_template "05-cloudfront/distribution.yaml"
echo ""

# Validate IAM templates
echo "=== IAM Templates ==="
validate_template "06-iam/roles-policies.yaml"
echo ""

# Validate Secrets templates
echo "=== Secrets Manager Templates ==="
validate_template "07-secrets/secrets-manager.yaml"
echo ""

# Validate Database templates
echo "=== Database Templates ==="
validate_template "08-database/parameter-group.yaml"
validate_template "08-database/rds.yaml"
echo ""

# Validate ECS templates
echo "=== ECS Templates ==="
validate_template "09-ecs/cluster.yaml"
validate_template "09-ecs/task-definitions.yaml"
echo ""

# Validate Load Balancing templates
echo "=== Load Balancing Templates ==="
validate_template "10-load-balancing/alb.yaml"
validate_template "10-load-balancing/nlb.yaml"
echo ""

# Validate Services templates
echo "=== ECS Services Templates ==="
validate_template "11-services/api-service.yaml"
validate_template "11-services/report-service.yaml"
validate_template "11-services/worker-service.yaml"
echo ""

# Validate API Gateway templates
echo "=== API Gateway Templates ==="
validate_template "12-apigateway/websocket.yaml"
echo ""

# Validate Pipeline templates
echo "=== CodePipeline Templates ==="
validate_template "13-pipeline/api-pipeline.yaml"
validate_template "13-pipeline/report-pipeline.yaml"
validate_template "13-pipeline/worker-pipeline.yaml"
echo ""

# Validate EventBridge templates
echo "=== EventBridge Templates ==="
validate_template "14-eventbridge/api-destinations.yaml"
validate_template "14-eventbridge/rules.yaml"
echo ""

# Summary
echo "=================================="
echo "Validation Summary"
echo "=================================="
echo "Total templates: $TOTAL"
echo -e "${GREEN}Passed: $PASSED${NC}"
echo -e "${RED}Failed: $FAILED${NC}"
echo ""

if [ $FAILED -eq 0 ]; then
    echo -e "${GREEN}✓ All templates are valid!${NC}"
    exit 0
else
    echo -e "${RED}✗ Some templates failed validation${NC}"
    exit 1
fi
