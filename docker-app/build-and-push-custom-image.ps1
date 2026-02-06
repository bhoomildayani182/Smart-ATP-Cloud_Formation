# build-and-push-custom-image.ps1
# Build custom Docker image and push to all three ECR repositories

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$ImageTag = "latest",
    [string]$InfrastructureStackName = ""
)

$ErrorActionPreference = "Stop"

# Determine infrastructure stack name
if (-not $InfrastructureStackName) {
    $InfrastructureStackName = "smart-atp-$ClientName-infrastructure"
}

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Building Custom Docker Image" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Configuration:" -ForegroundColor Yellow
Write-Host "  Client: $ClientName" -ForegroundColor Gray
Write-Host "  Infrastructure Stack: $InfrastructureStackName" -ForegroundColor Gray
Write-Host "  Region: $Region" -ForegroundColor Gray
Write-Host "  Image Tag: $ImageTag" -ForegroundColor Gray

# Get ECR repository URIs from CloudFormation Stack
Write-Host "`n[1/6] Fetching ECR repository URIs from CloudFormation..." -ForegroundColor Yellow

$stackOutputs = aws cloudformation describe-stacks `
    --stack-name $InfrastructureStackName `
    --region $Region `
    --query "Stacks[0].Outputs" 2>&1

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Failed to fetch stack outputs" -ForegroundColor Red
    Write-Host "  Make sure the infrastructure stack is deployed: $InfrastructureStackName" -ForegroundColor Yellow
    exit 1
}

$outputs = $stackOutputs | ConvertFrom-Json

# Extract repository URIs
$apiRepoUri = ($outputs | Where-Object { $_.OutputKey -eq "ApiRepositoryUri" }).OutputValue
$reportRepoUri = ($outputs | Where-Object { $_.OutputKey -eq "ReportRepositoryUri" }).OutputValue
$workerRepoUri = ($outputs | Where-Object { $_.OutputKey -eq "WorkerRepositoryUri" }).OutputValue

if (-not $apiRepoUri -or -not $reportRepoUri -or -not $workerRepoUri) {
    Write-Host "  [ERROR] Could not find all repository URIs in stack outputs" -ForegroundColor Red
    Write-Host "  Found:" -ForegroundColor Yellow
    Write-Host "    API: $apiRepoUri" -ForegroundColor Gray
    Write-Host "    Report: $reportRepoUri" -ForegroundColor Gray
    Write-Host "    Worker: $workerRepoUri" -ForegroundColor Gray
    exit 1
}

Write-Host "  [OK] Found all ECR repositories:" -ForegroundColor Green
Write-Host "    API:    $apiRepoUri" -ForegroundColor Cyan
Write-Host "    Report: $reportRepoUri" -ForegroundColor Cyan
Write-Host "    Worker: $workerRepoUri" -ForegroundColor Cyan

# Login to ECR
Write-Host "`n[2/6] Logging in to ECR..." -ForegroundColor Yellow
$ecrDomain = $apiRepoUri.Split('/')[0]
aws ecr get-login-password --region $Region | docker login --username AWS --password-stdin $ecrDomain

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] ECR login failed!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] ECR login successful" -ForegroundColor Green

# Build image
Write-Host "`n[3/6] Building Docker image..." -ForegroundColor Yellow
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $scriptDir

Write-Host "  Building from: $scriptDir" -ForegroundColor Gray
docker build -t smart-atp-api:$ImageTag .

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Docker build failed!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] Image built successfully" -ForegroundColor Green

# Test image locally
Write-Host "`n[4/6] Testing image locally..." -ForegroundColor Yellow
Write-Host "  Starting container..." -ForegroundColor Gray
$containerId = docker run -d -p 8080:80 smart-atp-api:$ImageTag

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Failed to start container!" -ForegroundColor Red
    exit 1
}

Start-Sleep -Seconds 3

Write-Host "  Testing health check..." -ForegroundColor Gray
try {
    $response = Invoke-WebRequest -Uri "http://localhost:8080/HealthCheck" -TimeoutSec 5
    Write-Host "  [OK] Health check returned: $($response.StatusCode)" -ForegroundColor Green
    Write-Host "  Response: $($response.Content)" -ForegroundColor Gray
} catch {
    Write-Host "  [ERROR] Health check failed: $($_.Exception.Message)" -ForegroundColor Red
    docker stop $containerId | Out-Null
    docker rm $containerId | Out-Null
    exit 1
}

Write-Host "  Stopping test container..." -ForegroundColor Gray
docker stop $containerId | Out-Null
docker rm $containerId | Out-Null
Write-Host "  [OK] Local test passed" -ForegroundColor Green

# Tag images for all three repositories
Write-Host "`n[5/6] Tagging images for all repositories..." -ForegroundColor Yellow

$repositories = @(
    @{ Name = "API"; Uri = $apiRepoUri },
    @{ Name = "Report"; Uri = $reportRepoUri },
    @{ Name = "Worker"; Uri = $workerRepoUri }
)

foreach ($repo in $repositories) {
    $repoName = $repo.Name
    $repoUri = $repo.Uri
    
    Write-Host "  Tagging for $repoName repository..." -ForegroundColor Gray
    docker tag smart-atp-api:$ImageTag "$repoUri`:$ImageTag"
    docker tag smart-atp-api:$ImageTag "$repoUri`:latest"
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [ERROR] Tagging failed for $repoName" -ForegroundColor Red
        exit 1
    }
}
Write-Host "  [OK] All images tagged" -ForegroundColor Green

# Push to all three ECR repositories
Write-Host "`n[6/6] Pushing to all ECR repositories..." -ForegroundColor Yellow

foreach ($repo in $repositories) {
    $repoName = $repo.Name
    $repoUri = $repo.Uri
    
    Write-Host "`n  Pushing to $repoName repository..." -ForegroundColor Cyan
    
    Write-Host "    Pushing $ImageTag tag..." -ForegroundColor Gray
    docker push "$repoUri`:$ImageTag"
    if ($LASTEXITCODE -ne 0) {
        Write-Host "    [ERROR] Push failed for $repoName`:$ImageTag" -ForegroundColor Red
        exit 1
    }
    
    Write-Host "    Pushing latest tag..." -ForegroundColor Gray
    docker push "$repoUri`:latest"
    if ($LASTEXITCODE -ne 0) {
        Write-Host "    [ERROR] Push failed for $repoName`:latest" -ForegroundColor Red
        exit 1
    }
    
    Write-Host "    [OK] $repoName repository updated" -ForegroundColor Green
}

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  ✅ Build & Push Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Images pushed to:" -ForegroundColor Yellow
Write-Host "  ✅ API Repository:    $apiRepoUri`:$ImageTag (latest)" -ForegroundColor Green
Write-Host "  ✅ Report Repository: $reportRepoUri`:$ImageTag (latest)" -ForegroundColor Green
Write-Host "  ✅ Worker Repository: $workerRepoUri`:$ImageTag (latest)" -ForegroundColor Green

Write-Host "`nNext Steps:" -ForegroundColor Yellow
Write-Host "  1. Deploy the application stack:" -ForegroundColor White
Write-Host "     cd ../smart-atp-cloudformation" -ForegroundColor Cyan
Write-Host "     ./deploy-application-stack.ps1 -ClientName $ClientName" -ForegroundColor Cyan
Write-Host "  2. ECS services will automatically pull these images" -ForegroundColor White
Write-Host "  3. Health checks will verify /HealthCheck endpoint" -ForegroundColor White
Write-Host ""
