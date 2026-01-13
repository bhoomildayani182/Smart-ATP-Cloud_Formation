# verify-ecs-deployment.ps1
# Quick script to verify ECS module deployment status

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",
    
    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1"
)

Write-Host "`n=== ECS Module Deployment Status ===" -ForegroundColor Cyan

# Check ECS Cluster
Write-Host "`n1. Checking ECS Cluster..." -ForegroundColor Yellow
$clusterStatus = aws ecs describe-clusters --clusters "smart-atp-$ClientName-ecs-cluster" --region $Region --query "clusters[0].status" --output text 2>$null

if ($clusterStatus -eq "ACTIVE") {
    Write-Host "   [OK] ECS Cluster is ACTIVE" -ForegroundColor Green
} else {
    Write-Host "   [X] ECS Cluster not found or not active" -ForegroundColor Red
}

# Check CloudFormation Stacks
Write-Host "`n2. Checking CloudFormation Stacks..." -ForegroundColor Yellow

$clusterStack = aws cloudformation describe-stacks --stack-name "smart-atp-$ClientName-ecs-cluster" --region $Region --query "Stacks[0].StackStatus" --output text 2>$null
if ($clusterStack) {
    Write-Host "   [OK] Cluster Stack: $clusterStack" -ForegroundColor Green
} else {
    Write-Host "   [X] Cluster Stack not found" -ForegroundColor Red
}

$taskDefStack = aws cloudformation describe-stacks --stack-name "smart-atp-$ClientName-ecs-task-definitions" --region $Region --query "Stacks[0].StackStatus" --output text 2>$null
if ($taskDefStack) {
    Write-Host "   [OK] Task Definitions Stack: $taskDefStack" -ForegroundColor Green
} else {
    Write-Host "   [X] Task Definitions Stack not found" -ForegroundColor Red
}

# Check Task Definitions
Write-Host "`n3. Checking Task Definitions..." -ForegroundColor Yellow

$apiTaskDef = aws ecs describe-task-definition --task-definition "ecs-smart-atp-$ClientName-task-definition" --region $Region --query "taskDefinition.taskDefinitionArn" --output text 2>$null
if ($apiTaskDef) {
    Write-Host "   [OK] API Task Definition exists" -ForegroundColor Green
} else {
    Write-Host "   [X] API Task Definition not found" -ForegroundColor Red
}

$reportTaskDef = aws ecs describe-task-definition --task-definition "ecs-smart-atp-$ClientName-report-task-definition" --region $Region --query "taskDefinition.taskDefinitionArn" --output text 2>$null
if ($reportTaskDef) {
    Write-Host "   [OK] Report Task Definition exists" -ForegroundColor Green
} else {
    Write-Host "   [X] Report Task Definition not found" -ForegroundColor Red
}

$workerTaskDef = aws ecs describe-task-definition --task-definition "ecs-smart-atp-$ClientName-worker-task-definition" --region $Region --query "taskDefinition.taskDefinitionArn" --output text 2>$null
if ($workerTaskDef) {
    Write-Host "   [OK] Worker Task Definition exists" -ForegroundColor Green
} else {
    Write-Host "   [X] Worker Task Definition not found" -ForegroundColor Red
}

# Check CloudWatch Log Groups
Write-Host "`n4. Checking CloudWatch Log Groups..." -ForegroundColor Yellow

$apiLogs = aws logs describe-log-groups --log-group-name-prefix "/ecs/smart-atp-$ClientName-api" --region $Region --query "logGroups[0].logGroupName" --output text 2>$null
if ($apiLogs -and $apiLogs -ne "None") {
    Write-Host "   [OK] API Log Group exists" -ForegroundColor Green
} else {
    Write-Host "   [X] API Log Group not found" -ForegroundColor Red
}

$reportLogs = aws logs describe-log-groups --log-group-name-prefix "/ecs/smart-atp-$ClientName-report" --region $Region --query "logGroups[0].logGroupName" --output text 2>$null
if ($reportLogs -and $reportLogs -ne "None") {
    Write-Host "   [OK] Report Log Group exists" -ForegroundColor Green
} else {
    Write-Host "   [X] Report Log Group not found" -ForegroundColor Red
}

$workerLogs = aws logs describe-log-groups --log-group-name-prefix "/ecs/smart-atp-$ClientName-worker" --region $Region --query "logGroups[0].logGroupName" --output text 2>$null
if ($workerLogs -and $workerLogs -ne "None") {
    Write-Host "   [OK] Worker Log Group exists" -ForegroundColor Green
} else {
    Write-Host "   [X] Worker Log Group not found" -ForegroundColor Red
}

Write-Host "`n=== Summary ===" -ForegroundColor Cyan
Write-Host "Run this script to check deployment status anytime." -ForegroundColor White
Write-Host ""
