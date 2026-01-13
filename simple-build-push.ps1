# simple-build-push.ps1
# Simple script to build ONE image and push to all three ECR repositories

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "default"
)

$ErrorActionPreference = "Stop"

# AWS Configuration
if ($Profile) { $env:AWS_PROFILE = $Profile }

# Get AWS Account ID
Write-Host "Getting AWS Account ID..." -ForegroundColor Cyan
$AccountId = aws sts get-caller-identity --query Account --output text

if (-not $AccountId -or $AccountId -eq "") {
    Write-Host "Failed to get AWS Account ID. Please check your AWS credentials." -ForegroundColor Red
    Write-Host "Run: aws configure" -ForegroundColor Yellow
    exit 1
}

Write-Host "AWS Account ID: $AccountId" -ForegroundColor Green

Write-Host "Building simple test image..." -ForegroundColor Cyan
docker build -t smart-atp-test:latest .

if ($LASTEXITCODE -ne 0) {
    Write-Host "Build failed" -ForegroundColor Red
    exit 1
}

Write-Host "Image built successfully" -ForegroundColor Green

# Login to ECR
Write-Host ""
Write-Host "Logging in to ECR..." -ForegroundColor Yellow
aws ecr get-login-password --region $Region | docker login --username AWS --password-stdin "$AccountId.dkr.ecr.$Region.amazonaws.com"

# ECR Repository URIs
$repos = @(
    "$AccountId.dkr.ecr.$Region.amazonaws.com/ecs-smart-atp-$ClientName",
    "$AccountId.dkr.ecr.$Region.amazonaws.com/ecs-smart-atp-$ClientName-report",
    "$AccountId.dkr.ecr.$Region.amazonaws.com/ecs-smart-atp-$ClientName-worker"
)

# Push same image to all three repos
foreach ($repo in $repos) {
    Write-Host ""
    Write-Host "Pushing to $repo..." -ForegroundColor Cyan
    
    docker tag smart-atp-test:latest "${repo}:latest"
    docker push "${repo}:latest"
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Pushed successfully" -ForegroundColor Green
    } else {
        Write-Host "Push failed" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "Done! Same test image pushed to all three ECR repositories." -ForegroundColor Green
