# ============================================================================
# Module 06: IAM Roles and Policies Deployment
# ============================================================================
# Deploys IAM roles required for ECS, CodePipeline, and EventBridge
# Requires: Module 04 (S3) to be deployed first
# ============================================================================

# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

# Disable AWS CLI pager
$env:AWS_PAGER = ""

Write-Host "`n========================================" -ForegroundColor Blue
Write-Host "Module 06: IAM Roles and Policies" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

# ============================================================================
# Step 1: Validate Template
# ============================================================================
Write-Host "`n[1/5] Validating CloudFormation template..." -ForegroundColor Cyan

$TemplateFile = Join-Path $PSScriptRoot "06-iam\roles-policies.yaml"

aws cloudformation validate-template `
    --template-body "file://$TemplateFile" `
    --region $REGION 2>$null

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Template validation failed" -ForegroundColor Red
    exit 1
}

Write-Host "SUCCESS: Template is valid" -ForegroundColor Green

# ============================================================================
# Step 2: Get Required Parameters from Module 04 (S3)
# ============================================================================
Write-Host "`n[2/5] Retrieving parameters from Module 04 (S3)..." -ForegroundColor Cyan

# Get File Storage Bucket ARN
$FILE_STORAGE_BUCKET_ARN = aws cloudformation describe-stacks `
    --stack-name "smart-atp-$CLIENT_NAME-s3" `
    --region $REGION `
    --query "Stacks[0].Outputs[?OutputKey=='FileStorageBucketArn'].OutputValue" `
    --output text 2>$null

if ([string]::IsNullOrEmpty($FILE_STORAGE_BUCKET_ARN)) {
    Write-Host "ERROR: FileStorageBucketArn not found!" -ForegroundColor Red
    Write-Host "Please deploy Module 04 (S3) first" -ForegroundColor Yellow
    exit 1
}

# Get Pipeline Artifacts Bucket Name
$PIPELINE_ARTIFACTS_BUCKET_NAME = aws cloudformation describe-stacks `
    --stack-name "smart-atp-$CLIENT_NAME-s3" `
    --region $REGION `
    --query "Stacks[0].Outputs[?OutputKey=='PipelineArtifactsBucketName'].OutputValue" `
    --output text 2>$null

if ([string]::IsNullOrEmpty($PIPELINE_ARTIFACTS_BUCKET_NAME)) {
    Write-Host "ERROR: PipelineArtifactsBucketName not found!" -ForegroundColor Red
    Write-Host "Please deploy Module 04 (S3) first" -ForegroundColor Yellow
    exit 1
}

Write-Host "SUCCESS: Parameters retrieved" -ForegroundColor Green
Write-Host "  File Storage Bucket ARN: $FILE_STORAGE_BUCKET_ARN" -ForegroundColor White
Write-Host "  Pipeline Artifacts Bucket: $PIPELINE_ARTIFACTS_BUCKET_NAME" -ForegroundColor White

# ============================================================================
# Step 3: Check if Stack Exists
# ============================================================================
Write-Host "`n[3/5] Checking if stack exists..." -ForegroundColor Cyan

$STACK_NAME = "smart-atp-$CLIENT_NAME-iam"
$STACK_EXISTS = $false

$stackStatus = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --region $REGION `
    --query "Stacks[0].StackStatus" `
    --output text 2>$null

if ($LASTEXITCODE -eq 0) {
    $STACK_EXISTS = $true
    Write-Host "  Stack exists with status: $stackStatus" -ForegroundColor Yellow
} else {
    Write-Host "  Stack does not exist. Will create new stack." -ForegroundColor White
}

# ============================================================================
# Step 4: Deploy IAM Stack
# ============================================================================
Write-Host "`n[4/5] Deploying IAM stack..." -ForegroundColor Cyan

if ($STACK_EXISTS) {
    Write-Host "  Updating existing stack..." -ForegroundColor Yellow
    
    aws cloudformation update-stack `
        --stack-name $STACK_NAME `
        --template-body "file://$TemplateFile" `
        --parameters `
            ParameterKey=ClientName,ParameterValue=$CLIENT_NAME `
            ParameterKey=FileStorageBucketArn,ParameterValue=$FILE_STORAGE_BUCKET_ARN `
            ParameterKey=PipelineArtifactsBucketName,ParameterValue=$PIPELINE_ARTIFACTS_BUCKET_NAME `
        --capabilities CAPABILITY_NAMED_IAM `
        --region $REGION
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "ERROR: Failed to update stack" -ForegroundColor Red
        exit 1
    }
    
    Write-Host "  Waiting for stack update to complete..." -ForegroundColor Yellow
    aws cloudformation wait stack-update-complete --stack-name $STACK_NAME --region $REGION
    
} else {
    Write-Host "  Creating new stack..." -ForegroundColor White
    
    aws cloudformation create-stack `
        --stack-name $STACK_NAME `
        --template-body "file://$TemplateFile" `
        --parameters `
            ParameterKey=ClientName,ParameterValue=$CLIENT_NAME `
            ParameterKey=FileStorageBucketArn,ParameterValue=$FILE_STORAGE_BUCKET_ARN `
            ParameterKey=PipelineArtifactsBucketName,ParameterValue=$PIPELINE_ARTIFACTS_BUCKET_NAME `
        --capabilities CAPABILITY_NAMED_IAM `
        --region $REGION
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "ERROR: Failed to create stack" -ForegroundColor Red
        exit 1
    }
    
    Write-Host "  Waiting for stack creation to complete (2-5 minutes)..." -ForegroundColor Yellow
    aws cloudformation wait stack-create-complete --stack-name $STACK_NAME --region $REGION
}

if ($LASTEXITCODE -eq 0) {
    Write-Host "SUCCESS: Stack deployment completed" -ForegroundColor Green
} else {
    Write-Host "ERROR: Stack deployment failed" -ForegroundColor Red
    
    Write-Host "`nRecent stack events:" -ForegroundColor Yellow
    aws cloudformation describe-stack-events `
        --stack-name $STACK_NAME `
        --region $REGION `
        --max-items 10 `
        --query "StackEvents[?ResourceStatus=='CREATE_FAILED' || ResourceStatus=='UPDATE_FAILED'].[Timestamp,ResourceType,ResourceStatus,ResourceStatusReason]" `
        --output table
    
    exit 1
}

# ============================================================================
# Step 5: Display Outputs
# ============================================================================
Write-Host "`n[5/5] Retrieving stack outputs..." -ForegroundColor Cyan

$TASK_EXECUTION_ROLE_ARN = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --region $REGION `
    --query "Stacks[0].Outputs[?OutputKey=='TaskExecutionRoleArn'].OutputValue" `
    --output text

$TASK_ROLE_ARN = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --region $REGION `
    --query "Stacks[0].Outputs[?OutputKey=='TaskRoleArn'].OutputValue" `
    --output text

$CODEPIPELINE_ROLE_ARN = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --region $REGION `
    --query "Stacks[0].Outputs[?OutputKey=='CodePipelineRoleArn'].OutputValue" `
    --output text

$EVENTBRIDGE_ROLE_ARN = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --region $REGION `
    --query "Stacks[0].Outputs[?OutputKey=='EventBridgeRoleArn'].OutputValue" `
    --output text

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "SUCCESS! IAM Roles Deployed!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green

Write-Host "`nIAM Roles Created:" -ForegroundColor Cyan
Write-Host "  Task Execution Role ARN:" -ForegroundColor White
Write-Host "    $TASK_EXECUTION_ROLE_ARN" -ForegroundColor Gray
Write-Host "  Task Role ARN:" -ForegroundColor White
Write-Host "    $TASK_ROLE_ARN" -ForegroundColor Gray
Write-Host "  CodePipeline Role ARN:" -ForegroundColor White
Write-Host "    $CODEPIPELINE_ROLE_ARN" -ForegroundColor Gray
Write-Host "  EventBridge Role ARN:" -ForegroundColor White
Write-Host "    $EVENTBRIDGE_ROLE_ARN" -ForegroundColor Gray

Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Deploy Module 07 (Secrets Manager)" -ForegroundColor White
Write-Host "  2. Deploy Module 08 (RDS Database)" -ForegroundColor White
Write-Host "  3. Deploy Module 09 (ECS Cluster)" -ForegroundColor White
Write-Host ""
