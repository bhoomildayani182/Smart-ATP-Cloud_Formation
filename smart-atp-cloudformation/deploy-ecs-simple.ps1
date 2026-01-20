# deploy-ecs-simple.ps1
# Simplified ECS deployment script without complex logging

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",
    
    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",
    
    [Parameter(Mandatory=$false)]
    [string]$Profile = "default"
)

$ErrorActionPreference = "Stop"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  ECS Module Deployment" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# Stack Names
$EcrStackName = "smart-atp-$ClientName-ecr"
$IamStackName = "smart-atp-$ClientName-iam"
$SecretsStackName = "smart-atp-$ClientName-secrets"
$RdsStackName = "smart-atp-$ClientName-rds"
$ClusterStackName = "smart-atp-$ClientName-ecs-cluster"
$TaskDefStackName = "smart-atp-$ClientName-ecs-task-definitions"

# Helper function to get stack output
function Get-StackOutput {
    param($StackName, $OutputKey)
    
    $value = aws cloudformation describe-stacks `
        --stack-name $StackName `
        --region $Region `
        --profile $Profile `
        --query "Stacks[0].Outputs[?OutputKey=='$OutputKey'].OutputValue" `
        --output text 2>$null
    
    return $value
}

# Step 1: Get required outputs from existing stacks
Write-Host "[1/4] Getting outputs from existing stacks..." -ForegroundColor Yellow

Write-Host "  Checking ECR..." -ForegroundColor Cyan
$ApiRepo = Get-StackOutput $EcrStackName "ApiRepositoryUri"
$ReportRepo = Get-StackOutput $EcrStackName "ReportRepositoryUri"
$WorkerRepo = Get-StackOutput $EcrStackName "WorkerRepositoryUri"

if (-not $ApiRepo) {
    Write-Host "  [ERROR] ECR stack not found or missing outputs!" -ForegroundColor Red
    Write-Host "  Please deploy Module 03 (ECR) first." -ForegroundColor Yellow
    exit 1
}
Write-Host "  [OK] ECR repositories found" -ForegroundColor Green

Write-Host "  Checking IAM..." -ForegroundColor Cyan
$TaskExecRole = Get-StackOutput $IamStackName "TaskExecutionRoleArn"
$TaskRole = Get-StackOutput $IamStackName "TaskRoleArn"

if (-not $TaskExecRole) {
    Write-Host "  [ERROR] IAM stack not found or missing outputs!" -ForegroundColor Red
    Write-Host "  Please deploy Module 06 (IAM) first." -ForegroundColor Yellow
    exit 1
}
Write-Host "  [OK] IAM roles found" -ForegroundColor Green

Write-Host "  Checking Secrets Manager..." -ForegroundColor Cyan
$SecretArn = Get-StackOutput $SecretsStackName "SecretArn"
$SecretName = Get-StackOutput $SecretsStackName "SecretName"

if (-not $SecretArn) {
    Write-Host "  [ERROR] Secrets Manager stack not found or missing outputs!" -ForegroundColor Red
    Write-Host "  Please deploy Module 07 (Secrets) first." -ForegroundColor Yellow
    exit 1
}
Write-Host "  [OK] Secrets found" -ForegroundColor Green

Write-Host "  Checking RDS..." -ForegroundColor Cyan
$DbHost = Get-StackOutput $RdsStackName "RdsEndpoint"

if (-not $DbHost) {
    Write-Host "  [ERROR] RDS stack not found or missing outputs!" -ForegroundColor Red
    Write-Host "  Please deploy Module 08 (RDS) first." -ForegroundColor Yellow
    exit 1
}
Write-Host "  [OK] RDS endpoint found" -ForegroundColor Green

# Step 2: Deploy ECS Cluster
Write-Host "`n[2/4] Deploying ECS Cluster..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name $ClusterStackName `
    --template-file "09-ecs/cluster.yaml" `
    --parameter-overrides "ClientName=$ClientName" `
    --region $Region `
    --profile $Profile `
    --no-fail-on-empty-changeset

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] ECS Cluster deployment failed!" -ForegroundColor Red
    exit 1
}

# Check cluster status
$clusterStatus = aws cloudformation describe-stacks `
    --stack-name $ClusterStackName `
    --region $Region `
    --profile $Profile `
    --query "Stacks[0].StackStatus" `
    --output text 2>$null

if ($clusterStatus -match "COMPLETE") {
    Write-Host "  [OK] ECS Cluster deployed successfully" -ForegroundColor Green
} else {
    Write-Host "  [WARNING] Cluster status: $clusterStatus" -ForegroundColor Yellow
}

# Step 3: Deploy Task Definitions
Write-Host "`n[3/4] Deploying ECS Task Definitions..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name $TaskDefStackName `
    --template-file "09-ecs/task-definitions.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "ContainerCPU=512" `
        "ContainerMemory=1024" `
        "ApiRepositoryUri=$ApiRepo" `
        "ReportRepositoryUri=$ReportRepo" `
        "WorkerRepositoryUri=$WorkerRepo" `
        "TaskExecutionRoleArn=$TaskExecRole" `
        "TaskRoleArn=$TaskRole" `
        "SecretArn=$SecretArn" `
        "SecretName=$SecretName" `
        "DbHost=$DbHost" `
    --region $Region `
    --profile $Profile `
    --no-fail-on-empty-changeset

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Task Definitions deployment failed!" -ForegroundColor Red
    exit 1
}

# Check task definitions status
$taskDefStatus = aws cloudformation describe-stacks `
    --stack-name $TaskDefStackName `
    --region $Region `
    --profile $Profile `
    --query "Stacks[0].StackStatus" `
    --output text 2>$null

if ($taskDefStatus -match "COMPLETE") {
    Write-Host "  [OK] Task Definitions deployed successfully" -ForegroundColor Green
} else {
    Write-Host "  [WARNING] Task Definitions status: $taskDefStatus" -ForegroundColor Yellow
}

# Step 4: Verify Deployment
Write-Host "`n[4/4] Verifying deployment..." -ForegroundColor Yellow

# Check cluster
$clusterArn = aws ecs describe-clusters `
    --clusters "smart-atp-$ClientName-ecs-cluster" `
    --region $Region `
    --profile $Profile `
    --query "clusters[0].clusterArn" `
    --output text 2>$null

if ($clusterArn) {
    Write-Host "  [OK] ECS Cluster is active" -ForegroundColor Green
} else {
    Write-Host "  [WARNING] Could not verify cluster" -ForegroundColor Yellow
}

# Check task definitions
$apiTaskDef = aws ecs describe-task-definition `
    --task-definition "ecs-smart-atp-$ClientName-task-definition" `
    --region $Region `
    --profile $Profile `
    --query "taskDefinition.taskDefinitionArn" `
    --output text 2>$null

$reportTaskDef = aws ecs describe-task-definition `
    --task-definition "ecs-smart-atp-$ClientName-report-task-definition" `
    --region $Region `
    --profile $Profile `
    --query "taskDefinition.taskDefinitionArn" `
    --output text 2>$null

$workerTaskDef = aws ecs describe-task-definition `
    --task-definition "ecs-smart-atp-$ClientName-worker-task-definition" `
    --region $Region `
    --profile $Profile `
    --query "taskDefinition.taskDefinitionArn" `
    --output text 2>$null

if ($apiTaskDef) { Write-Host "  [OK] API Task Definition created" -ForegroundColor Green } else { Write-Host "  [WARNING] API Task Definition not found" -ForegroundColor Yellow }
if ($reportTaskDef) { Write-Host "  [OK] Report Task Definition created" -ForegroundColor Green } else { Write-Host "  [WARNING] Report Task Definition not found" -ForegroundColor Yellow }
if ($workerTaskDef) { Write-Host "  [OK] Worker Task Definition created" -ForegroundColor Green } else { Write-Host "  [WARNING] Worker Task Definition not found" -ForegroundColor Yellow }

# Summary
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Deployment Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Deployed Resources:" -ForegroundColor Yellow
Write-Host "  - ECS Cluster: smart-atp-$ClientName-ecs-cluster" -ForegroundColor White
Write-Host "  - API Task Definition: ecs-smart-atp-$ClientName-task-definition" -ForegroundColor White
Write-Host "  - Report Task Definition: ecs-smart-atp-$ClientName-report-task-definition" -ForegroundColor White
Write-Host "  - Worker Task Definition: ecs-smart-atp-$ClientName-worker-task-definition" -ForegroundColor White

Write-Host "`nNext Steps:" -ForegroundColor Yellow
Write-Host "  1. Push Docker images to ECR:" -ForegroundColor White
Write-Host "     cd .." -ForegroundColor Gray
Write-Host "     .\build-and-push-images.ps1" -ForegroundColor Gray
Write-Host "`n  2. Deploy Load Balancers (if not already deployed):" -ForegroundColor White
Write-Host "     .\deploy-module-10-loadbalancing.ps1" -ForegroundColor Gray
Write-Host "`n  3. Deploy ECS Services:" -ForegroundColor White
Write-Host "     .\deploy-module-11-ecs-services.ps1" -ForegroundColor Gray
Write-Host ""
