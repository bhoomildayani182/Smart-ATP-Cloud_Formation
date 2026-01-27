# redeploy-lb-and-services.ps1
# Complete redeployment: Load Balancers + ECS Services

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$EcsSecurityGroup = "sg-0deb116f503ccfbed"
)

$ErrorActionPreference = "Continue"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Redeploy Load Balancers & ECS Services" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# STEP 1: Delete old load balancer stacks
Write-Host "[STEP 1/4] Deleting old load balancer stacks..." -ForegroundColor Yellow

$albStack = "smart-atp-$ClientName-alb"
$nlbStack = "smart-atp-$ClientName-nlb"

foreach ($stack in @($albStack, $nlbStack)) {
    $status = aws cloudformation describe-stacks --stack-name $stack --region $Region --query "Stacks[0].StackStatus" --output text 2>$null
    if ($status) {
        Write-Host "  Deleting $stack..." -ForegroundColor Yellow
        aws cloudformation delete-stack --stack-name $stack --region $Region
    }
}

Write-Host "  Waiting 60 seconds for deletions..." -ForegroundColor Cyan
Start-Sleep -Seconds 60

# STEP 2: Deploy load balancers
Write-Host "`n[STEP 2/4] Deploying load balancers..." -ForegroundColor Yellow

Set-Location "d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation"

Write-Host "  Deploying ALB..." -ForegroundColor Cyan
.\deploy-module-10-load-balancing.ps1 -ClientName $ClientName -Region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Load balancer deployment failed!" -ForegroundColor Red
    exit 1
}

Write-Host "  [OK] Load balancers deployed" -ForegroundColor Green

# STEP 3: Get parameters for service creation
Write-Host "`n[STEP 3/4] Getting parameters..." -ForegroundColor Yellow

$NetworkingStack = "smart-atp-$ClientName-networking"

$subnet1 = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='PrivateSubnet1'].OutputValue" --output text
$subnet2 = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='PrivateSubnet2'].OutputValue" --output text
$albTg = aws cloudformation describe-stacks --stack-name $albStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='TargetGroupArn'].OutputValue" --output text
$nlbTg = aws cloudformation describe-stacks --stack-name $nlbStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ReportTargetGroupArn'].OutputValue" --output text

Write-Host "  Subnets: $subnet1, $subnet2" -ForegroundColor Cyan
Write-Host "  ALB TG: $albTg" -ForegroundColor Cyan
Write-Host "  NLB TG: $nlbTg" -ForegroundColor Cyan

# STEP 4: Create ECS services
Write-Host "`n[STEP 4/4] Creating ECS services..." -ForegroundColor Yellow

$clusterName = "ecs-smart-atp-$ClientName-cluster"

# Helper function to create service
function Create-EcsService {
    param($ServiceName, $TaskDef, $TargetGroup, $ContainerName)
    
    Write-Host "  Creating $ServiceName..." -ForegroundColor Cyan
    
    # Create service definition JSON
    $serviceDef = @{
        cluster = $clusterName
        serviceName = $ServiceName
        taskDefinition = $TaskDef
        desiredCount = if ($ServiceName -like "*-service") { 2 } else { 1 }
        launchType = "FARGATE"
        platformVersion = "LATEST"
        networkConfiguration = @{
            awsvpcConfiguration = @{
                subnets = @($subnet1, $subnet2)
                securityGroups = @($EcsSecurityGroup)
                assignPublicIp = "DISABLED"
            }
        }
    }
    
    # Add load balancer if target group provided
    if ($TargetGroup) {
        $serviceDef.loadBalancers = @(
            @{
                targetGroupArn = $TargetGroup
                containerName = $ContainerName
                containerPort = 80
            }
        )
        $serviceDef.healthCheckGracePeriodSeconds = 300
    }
    
    $serviceDef | ConvertTo-Json -Depth 10 | Set-Content -Path "service-def-temp.json" -Encoding ASCII
    
    aws ecs create-service --cli-input-json file://service-def-temp.json --region $Region 2>&1 | Out-Null
    
    Remove-Item -Path "service-def-temp.json" -ErrorAction SilentlyContinue
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  [OK] $ServiceName created" -ForegroundColor Green
        return $true
    } else {
        Write-Host "  [ERROR] $ServiceName creation failed" -ForegroundColor Red
        return $false
    }
}

# Create API Service
$apiCreated = Create-EcsService `
    -ServiceName "ecs-smart-atp-$ClientName-service" `
    -TaskDef "ecs-smart-atp-$ClientName-task-definition" `
    -TargetGroup $albTg `
    -ContainerName "ecs-smart-atp-$ClientName-container"

# Create Report Service
$reportCreated = Create-EcsService `
    -ServiceName "ecs-smart-atp-$ClientName-report-service" `
    -TaskDef "ecs-smart-atp-$ClientName-report-task-definition" `
    -TargetGroup $nlbTg `
    -ContainerName "ecs-smart-atp-$ClientName-report-container"

# Create Worker Service
$workerCreated = Create-EcsService `
    -ServiceName "ecs-smart-atp-$ClientName-worker-service" `
    -TaskDef "ecs-smart-atp-$ClientName-worker-task-definition" `
    -TargetGroup $null `
    -ContainerName $null

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "  Deployment Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Green

Write-Host "Services Created:" -ForegroundColor Yellow
Write-Host "  API Service: $(if ($apiCreated) { 'OK' } else { 'FAILED' })" -ForegroundColor $(if ($apiCreated) { "Green" } else { "Red" })
Write-Host "  Report Service: $(if ($reportCreated) { 'OK' } else { 'FAILED' })" -ForegroundColor $(if ($reportCreated) { "Green" } else { "Red" })
Write-Host "  Worker Service: $(if ($workerCreated) { 'OK' } else { 'FAILED' })" -ForegroundColor $(if ($workerCreated) { "Green" } else { "Red" })

Write-Host "`nNext steps:" -ForegroundColor Yellow
Write-Host "  1. Wait 3-5 minutes for tasks to start" -ForegroundColor White
Write-Host "  2. Check service status" -ForegroundColor White
Write-Host "  3. Test application via ALB" -ForegroundColor White
Write-Host ""
