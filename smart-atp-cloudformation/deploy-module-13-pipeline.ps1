# deploy-module-13-pipeline.ps1
# Deploy CI/CD Pipeline Module

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$AwsProfile = "default"
)

$ErrorActionPreference = "Stop"
$env:AWS_PROFILE = $AwsProfile

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Module 13: CI/CD Pipeline Deployment" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Set-Location "d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation"

# Stack names
$PrereqStack = "smart-atp-$ClientName-pipeline-prerequisites"
$ApiPipelineStack = "smart-atp-$ClientName-api-pipeline"
$ReportPipelineStack = "smart-atp-$ClientName-report-pipeline"
$WorkerPipelineStack = "smart-atp-$ClientName-worker-pipeline"

$ClusterStack = "smart-atp-$ClientName-ecs-cluster"
$ApiServiceStack = "smart-atp-$ClientName-api-service"
$ReportServiceStack = "smart-atp-$ClientName-report-service"
$WorkerServiceStack = "smart-atp-$ClientName-worker-service"

# ============================================================================
# Step 1: Deploy Prerequisites
# ============================================================================
Write-Host "[1/4] Deploying Pipeline Prerequisites (IAM + S3)..." -ForegroundColor Yellow

# Check if stack exists and is in ROLLBACK_COMPLETE state
$stackStatus = aws cloudformation describe-stacks --stack-name $PrereqStack --region $Region --query "Stacks[0].StackStatus" --output text 2>$null

if ($stackStatus -eq "ROLLBACK_COMPLETE") {
    Write-Host "  Stack in ROLLBACK_COMPLETE state, deleting..." -ForegroundColor Yellow
    aws cloudformation delete-stack --stack-name $PrereqStack --region $Region
    
    # Wait for deletion
    Write-Host "  Waiting for stack deletion..." -ForegroundColor Yellow
    aws cloudformation wait stack-delete-complete --stack-name $PrereqStack --region $Region
    Write-Host "  Stack deleted successfully" -ForegroundColor Green
}

aws cloudformation deploy `
    --stack-name $PrereqStack `
    --template-file "13-pipeline/pipeline-prerequisites.yaml" `
    --parameter-overrides "ClientName=$ClientName" `
    --capabilities CAPABILITY_NAMED_IAM `
    --region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Prerequisites deployment failed!" -ForegroundColor Red
    exit 1
}

Write-Host "  [OK] Prerequisites deployed" -ForegroundColor Green

# Get outputs
$bucketName = aws cloudformation describe-stacks --stack-name $PrereqStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='PipelineArtifactsBucketName'].OutputValue" --output text
$roleArn = aws cloudformation describe-stacks --stack-name $PrereqStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='CodePipelineRoleArn'].OutputValue" --output text

Write-Host "  Bucket: $bucketName" -ForegroundColor Gray
Write-Host "  Role: $roleArn" -ForegroundColor Gray

# ============================================================================
# Step 2: Get ECS Service Names
# ============================================================================
Write-Host "`n[2/4] Getting ECS service information..." -ForegroundColor Yellow

$clusterName = aws cloudformation describe-stacks --stack-name $ClusterStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ClusterName'].OutputValue" --output text
$apiServiceName = aws cloudformation describe-stacks --stack-name $ApiServiceStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ApiServiceName'].OutputValue" --output text
$reportServiceName = aws cloudformation describe-stacks --stack-name $ReportServiceStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ReportServiceName'].OutputValue" --output text
$workerServiceName = aws cloudformation describe-stacks --stack-name $WorkerServiceStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='WorkerServiceName'].OutputValue" --output text

if (-not $clusterName) {
    Write-Host "  [ERROR] ECS Cluster not found!" -ForegroundColor Red
    exit 1
}

Write-Host "  Cluster: $clusterName" -ForegroundColor Gray
Write-Host "  API Service: $apiServiceName" -ForegroundColor Gray
Write-Host "  Report Service: $reportServiceName" -ForegroundColor Gray
Write-Host "  Worker Service: $workerServiceName" -ForegroundColor Gray

# ============================================================================
# Step 3: Deploy API Pipeline
# ============================================================================
Write-Host "`n[3/4] Deploying API Pipeline..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name $ApiPipelineStack `
    --template-file "13-pipeline/api-pipeline.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "ClusterName=$clusterName" `
        "ServiceName=$apiServiceName" `
        "PipelineArtifactsBucketName=$bucketName" `
        "CodePipelineRoleArn=$roleArn" `
    --region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] API Pipeline deployment failed!" -ForegroundColor Red
    exit 1
}

Write-Host "  [OK] API Pipeline deployed" -ForegroundColor Green

# ============================================================================
# Step 4: Deploy Report and Worker Pipelines
# ============================================================================
Write-Host "`n[4/4] Deploying Report and Worker Pipelines..." -ForegroundColor Yellow

# Report Pipeline
aws cloudformation deploy `
    --stack-name $ReportPipelineStack `
    --template-file "13-pipeline/report-pipeline.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "ClusterName=$clusterName" `
        "ServiceName=$reportServiceName" `
        "PipelineArtifactsBucketName=$bucketName" `
        "CodePipelineRoleArn=$roleArn" `
    --region $Region `
    --no-fail-on-empty-changeset

# Worker Pipeline
aws cloudformation deploy `
    --stack-name $WorkerPipelineStack `
    --template-file "13-pipeline/worker-pipeline.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "ClusterName=$clusterName" `
        "ServiceName=$workerServiceName" `
        "PipelineArtifactsBucketName=$bucketName" `
        "CodePipelineRoleArn=$roleArn" `
    --region $Region `
    --no-fail-on-empty-changeset

Write-Host "  [OK] All pipelines deployed" -ForegroundColor Green

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n========================================" -ForegroundColor Green
Write-Host "  Pipeline Deployment Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Green

Write-Host "Deployed Resources:" -ForegroundColor Cyan
Write-Host "  S3 Bucket: $bucketName" -ForegroundColor White
Write-Host "  API Pipeline: ecs-smart-atp-$ClientName-pipeline" -ForegroundColor White
Write-Host "  Report Pipeline: ecs-smart-atp-$ClientName-report-pipeline" -ForegroundColor White
Write-Host "  Worker Pipeline: ecs-smart-atp-$ClientName-worker-pipeline" -ForegroundColor White

Write-Host "`nNext Steps:" -ForegroundColor Yellow
Write-Host "  1. View pipelines in AWS Console → CodePipeline" -ForegroundColor White
Write-Host "  2. To trigger deployment, upload imagedefinitions.json to S3:" -ForegroundColor White
Write-Host "     aws s3 cp imagedefinitions.json s3://$bucketName/imagedefinitions.zip" -ForegroundColor Gray
Write-Host ""
