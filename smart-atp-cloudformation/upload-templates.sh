#!/bin/bash

# Smart ATP CloudFormation - S3 Upload Script
# This script uploads all CloudFormation templates to S3

set -e

# Configuration
BUCKET_NAME="${1:-smart-atp-cfn-templates}"
REGION="${2:-us-east-1}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

# Add account ID to bucket name if not already present
if [[ ! "$BUCKET_NAME" =~ -[0-9]{12}$ ]]; then
  BUCKET_NAME="${BUCKET_NAME}-${ACCOUNT_ID}"
fi

echo "========================================="
echo "Smart ATP CloudFormation Template Upload"
echo "========================================="
echo "Bucket: $BUCKET_NAME"
echo "Region: $REGION"
echo "========================================="

# Check if bucket exists
if aws s3 ls "s3://$BUCKET_NAME" 2>&1 | grep -q 'NoSuchBucket'; then
  echo "Creating S3 bucket: $BUCKET_NAME"
  
  if [ "$REGION" == "us-east-1" ]; then
    aws s3 mb "s3://$BUCKET_NAME" --region "$REGION"
  else
    aws s3 mb "s3://$BUCKET_NAME" --region "$REGION" --create-bucket-configuration LocationConstraint="$REGION"
  fi
  
  # Enable versioning
  aws s3api put-bucket-versioning \
    --bucket "$BUCKET_NAME" \
    --versioning-configuration Status=Enabled
  
  echo "✓ Bucket created successfully"
else
  echo "✓ Bucket already exists"
fi

# Upload templates
echo ""
echo "Uploading templates to S3..."

# Upload nested templates
aws s3 sync . "s3://$BUCKET_NAME/" \
  --exclude "*.md" \
  --exclude "*.json" \
  --exclude "*.sh" \
  --exclude ".git/*" \
  --exclude "parameters/*" \
  --exclude ".gitignore" \
  --delete

echo "✓ Templates uploaded successfully"

# Upload root template separately (for easy access)
aws s3 cp root.yaml "s3://$BUCKET_NAME/root.yaml"

echo ""
echo "========================================="
echo "Upload Complete!"
echo "========================================="
echo "Bucket URL: https://$BUCKET_NAME.s3.amazonaws.com/"
echo ""
echo "Next steps:"
echo "1. Update parameter files if needed"
echo "2. Validate templates: ./validate-templates.sh"
echo "3. Deploy stack:"
echo "   aws cloudformation create-stack \\"
echo "     --stack-name smart-atp-staging \\"
echo "     --template-body file://root.yaml \\"
echo "     --parameters file://parameters/staging.json \\"
echo "     --capabilities CAPABILITY_NAMED_IAM \\"
echo "     --region $REGION"
echo "========================================="
