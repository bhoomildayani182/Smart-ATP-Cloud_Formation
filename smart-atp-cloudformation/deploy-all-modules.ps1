# deploy-all-modules.ps1
# Master deployment script for all Smart ATP modules

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$AwsProfile = "default"
)

$ErrorActionPreference = "Stop"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Smart ATP - Complete Deployment" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Configuration:" -ForegroundColor Yellow
Write-Host "  Client: $ClientName" -ForegroundColor Gray
Write-Host "  Region: $Region" -ForegroundColor Gray
Write-Host "  Profile: $AwsProfile" -ForegroundColor Gray

# Confirm deployment
$confirm = Read-Host "`nProceed with deployment? (y/n)"
if ($confirm -ne "y") {
    Write-Host "Deployment cancelled" -ForegroundColor Yellow
    exit 0
}

# 1. Load Balancers
Write-Host "`n[1/5] Deploying Load Balancers..." -ForegroundColor Cyan
.\deploy-lb-final.ps1 -ClientName $ClientName -Region $Region -AwsProfile $AwsProfile

if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] Load Balancers deployment failed!" -ForegroundColor Red
    exit 1
}

# 2. ECS Services
Write-Host "`n[2/5] Deploying ECS Services..." -ForegroundColor Cyan
.\deploy-services-simple.ps1 -ClientName $ClientName -Region $Region -Profile $AwsProfile

if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] ECS Services deployment failed!" -ForegroundColor Red
    exit 1
}

# 3. WebSocket API
Write-Host "`n[3/5] Deploying WebSocket API..." -ForegroundColor Cyan
.\deploy-websocket-api.ps1 -ClientName $ClientName -Region $Region -AwsProfile $AwsProfile

if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] WebSocket API deployment failed!" -ForegroundColor Red
    exit 1
}

# 4. CI/CD Pipelines
Write-Host "`n[4/5] Deploying CI/CD Pipelines..." -ForegroundColor Cyan
.\deploy-module-13-pipeline.ps1 -ClientName $ClientName -Region $Region -AwsProfile $AwsProfile

if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] CI/CD Pipelines deployment failed!" -ForegroundColor Red
    exit 1
}

# 5. EventBridge
Write-Host "`n[5/5] Deploying EventBridge..." -ForegroundColor Cyan
.\deploy-module-14-eventbridge.ps1 -ClientName $ClientName -Region $Region -AwsProfile $AwsProfile

if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] EventBridge deployment failed!" -ForegroundColor Red
    exit 1
}

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "  Complete Deployment Finished!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Green

Write-Host "Deployed Modules:" -ForegroundColor Cyan
Write-Host "  ✅ Load Balancers (ALB + NLB)" -ForegroundColor White
Write-Host "  ✅ ECS Services (API, Report, Worker)" -ForegroundColor White
Write-Host "  ✅ WebSocket API Gateway" -ForegroundColor White
Write-Host "  ✅ CI/CD Pipelines" -ForegroundColor White
Write-Host "  ✅ EventBridge Automation" -ForegroundColor White

Write-Host "`nNext Steps:" -ForegroundColor Yellow
Write-Host "  1. Deploy application code to ECS" -ForegroundColor White
Write-Host "  2. Configure monitoring and alarms" -ForegroundColor White
Write-Host "  3. Set up API key for EventBridge:" -ForegroundColor White
Write-Host "     cd 14-eventbridge" -ForegroundColor Gray
Write-Host "     .\setup-api-key.ps1" -ForegroundColor Gray
Write-Host ""
