# deploy-services-simple.ps1
# Deploy ECS Services (API, Report, Worker)
#
# Usage:
#   .\deploy-services-simple.ps1
#   OR with explicit security group:
#   $sg = aws cloudformation describe-stacks --stack-name smart-atp-adaptscaletechnologies-networking --region us-east-1 --query "Stacks[0].Outputs[?OutputKey=='EcsSecurityGroup'].OutputValue" --output text
#   .\deploy-services-simple.ps1 -EcsSecurityGroup $sg
#
# Note: Script will automatically try to find security group from networking stack

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",
    
    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",
    
    [Parameter(Mandatory=$false)]
    [string]$Profile = "default",
    
    [Parameter(Mandatory=$false)]
    [string]$EcsSecurityGroup = ""
)

$ErrorActionPreference = "Stop"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  ECS Services Deployment" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# Stack Names
$NetworkingStack = "smart-atp-$ClientName-networking"
$EcsClusterStack = "smart-atp-$ClientName-ecs-cluster"
$TaskDefStack = "smart-atp-$ClientName-ecs-task-definitions"
$AlbStack = "smart-atp-$ClientName-alb"
$NlbStack = "smart-atp-$ClientName-nlb"
$SecurityGroupStack = "smart-atp-$ClientName-security-groups"

$ApiServiceStack = "smart-atp-$ClientName-api-service"
$ReportServiceStack = "smart-atp-$ClientName-report-service"
$WorkerServiceStack = "smart-atp-$ClientName-worker-service"

# Helper function
function Get-StackOutput {
    param(
        [string]$StackName,
        [string]$OutputKey
    )

    try {
        $result = aws cloudformation describe-stacks `
            --stack-name $StackName `
            --region $Region `
            --profile $Profile `
            --query "Stacks[0].Outputs[?OutputKey=='$OutputKey'].OutputValue" `
            --output text

        if ($LASTEXITCODE -ne 0 -or $result -eq "None" -or -not $result) {
            return $null
        }

        return $result
    } catch {
        return $null
    }
}


# Step 1: Get required outputs
Write-Host "[1/4] Getting outputs from existing stacks..." -ForegroundColor Yellow

Write-Host "  Checking Networking..." -ForegroundColor Cyan
$PrivateSubnet1 = Get-StackOutput $NetworkingStack "PrivateSubnet1"
$PrivateSubnet2 = Get-StackOutput $NetworkingStack "PrivateSubnet2"

if (-not $PrivateSubnet1) {
    Write-Host "  [ERROR] Networking stack outputs not found!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] Subnets found" -ForegroundColor Green

Write-Host "  Checking ECS Cluster..." -ForegroundColor Cyan
$ClusterArn = Get-StackOutput $EcsClusterStack "ClusterArn"

if (-not $ClusterArn) {
    Write-Host "  [ERROR] ECS Cluster not found!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] Cluster ARN: $ClusterArn" -ForegroundColor Green

Write-Host "  Checking Task Definitions..." -ForegroundColor Cyan
$ApiTaskDefArn = Get-StackOutput $TaskDefStack "ApiTaskDefinitionArn"
$ReportTaskDefArn = Get-StackOutput $TaskDefStack "ReportTaskDefinitionArn"
$WorkerTaskDefArn = Get-StackOutput $TaskDefStack "WorkerTaskDefinitionArn"

if (-not $ApiTaskDefArn) {
    Write-Host "  [ERROR] Task Definitions not found!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] Task Definitions found" -ForegroundColor Green

Write-Host "  Checking Load Balancers..." -ForegroundColor Cyan
$AlbTargetGroupArn = Get-StackOutput $AlbStack "TargetGroupArn"
$NlbTargetGroupArn = Get-StackOutput $NlbStack "ReportTargetGroupArn"

if (-not $AlbTargetGroupArn) {
    Write-Host "  [ERROR] ALB Target Group not found!" -ForegroundColor Red
    Write-Host "  Please deploy Module 10 (Load Balancers) first." -ForegroundColor Yellow
    exit 1
}
Write-Host "  [OK] Target Groups found" -ForegroundColor Green

Write-Host "  Checking Security Groups..." -ForegroundColor Cyan

if (-not $EcsSecurityGroup) {

    # 1️⃣ Try Security Group stack
    $EcsSecurityGroup = Get-StackOutput $SecurityGroupStack "EcsSecurityGroupId"

    # 2️⃣ Try Networking stack
    if (-not $EcsSecurityGroup) {
        $EcsSecurityGroup = Get-StackOutput $NetworkingStack "EcsSecurityGroupId"
    }

    # 3️⃣ Find SG by name (ecs)
    if (-not $EcsSecurityGroup) {
        Write-Host "  Searching SG by name..." -ForegroundColor Yellow
        $EcsSecurityGroup = aws ec2 describe-security-groups `
            --region $Region `
            --profile $Profile `
            --filters "Name=group-name,Values=*ecs*" `
            --query "SecurityGroups[0].GroupId" `
            --output text
    }

    # 4️⃣ Fallback: default SG from VPC
    if (-not $EcsSecurityGroup -or $EcsSecurityGroup -eq "None") {
        $VpcId = Get-StackOutput $NetworkingStack "VpcId"

        if ($VpcId) {
            Write-Host "  Using default VPC security group" -ForegroundColor Yellow
            $EcsSecurityGroup = aws ec2 describe-security-groups `
                --region $Region `
                --profile $Profile `
                --filters "Name=vpc-id,Values=$VpcId" "Name=group-name,Values=default" `
                --query "SecurityGroups[0].GroupId" `
                --output text
        }
    }
}

if (-not $EcsSecurityGroup -or $EcsSecurityGroup -eq "None") {
    Write-Host "`n[ERROR] ECS Security Group not found!" -ForegroundColor Red
    Write-Host "Run with:" -ForegroundColor Yellow
    Write-Host ".\deploy-services-simple.ps1 -EcsSecurityGroup sg-xxxxxxxx" -ForegroundColor White
    exit 1
}

Write-Host "  [OK] Using Security Group: $EcsSecurityGroup" -ForegroundColor Green


# Step 2: Deploy API Service
Write-Host "`n[2/4] Deploying API Service..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name $ApiServiceStack `
    --template-file "11-services/api-service.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "ClusterArn=$ClusterArn" `
        "TaskDefinitionArn=$ApiTaskDefArn" `
        "PrivateSubnet1=$PrivateSubnet1" `
        "PrivateSubnet2=$PrivateSubnet2" `
        "EcsSecurityGroup=$EcsSecurityGroup" `
        "TargetGroupArn=$AlbTargetGroupArn" `
    --region $Region `
    --profile $Profile `
    --no-fail-on-empty-changeset

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] API Service deployment failed!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] API Service deployed" -ForegroundColor Green

# Step 3: Deploy Report Service
Write-Host "`n[3/4] Deploying Report Service..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name $ReportServiceStack `
    --template-file "11-services/report-service.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "ClusterArn=$ClusterArn" `
        "TaskDefinitionArn=$ReportTaskDefArn" `
        "PrivateSubnet1=$PrivateSubnet1" `
        "PrivateSubnet2=$PrivateSubnet2" `
        "EcsSecurityGroup=$EcsSecurityGroup" `
        "TargetGroupArn=$NlbTargetGroupArn" `
    --region $Region `
    --profile $Profile `
    --no-fail-on-empty-changeset

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Report Service deployment failed!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] Report Service deployed" -ForegroundColor Green

# Step 4: Deploy Worker Service
Write-Host "`n[4/4] Deploying Worker Service..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name $WorkerServiceStack `
    --template-file "11-services/worker-service.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "ClusterArn=$ClusterArn" `
        "TaskDefinitionArn=$WorkerTaskDefArn" `
        "PrivateSubnet1=$PrivateSubnet1" `
        "PrivateSubnet2=$PrivateSubnet2" `
        "EcsSecurityGroup=$EcsSecurityGroup" `
    --region $Region `
    --profile $Profile `
    --no-fail-on-empty-changeset

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Worker Service deployment failed!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] Worker Service deployed" -ForegroundColor Green

# Verification
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Verifying Services..." -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Start-Sleep -Seconds 5

# List services
$services = aws ecs list-services `
    --cluster $ClusterArn `
    --region $Region `
    --profile $Profile `
    --query "serviceArns" `
    --output text 2>$null

if ($services) {
    $serviceCount = ($services -split "`t").Count
    Write-Host "[OK] Found $serviceCount service(s) in cluster" -ForegroundColor Green
} else {
    Write-Host "[WARNING] No services found" -ForegroundColor Yellow
}

# Summary
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Deployment Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Next Steps:" -ForegroundColor Yellow
Write-Host "  1. Wait for tasks to start (2-3 minutes)" -ForegroundColor White
Write-Host "  2. Check service status:" -ForegroundColor White
Write-Host "     aws ecs describe-services --cluster $ClusterArn --services <service-name> --region $Region" -ForegroundColor Gray
Write-Host "`n  3. Check target health:" -ForegroundColor White
Write-Host "     aws elbv2 describe-target-health --target-group-arn $AlbTargetGroupArn --region $Region" -ForegroundColor Gray
Write-Host "`n  4. Test via Load Balancer:" -ForegroundColor White
Write-Host "     cd .." -ForegroundColor Gray
Write-Host "     .\quick-test-ecs.ps1" -ForegroundColor Gray
Write-Host ""
