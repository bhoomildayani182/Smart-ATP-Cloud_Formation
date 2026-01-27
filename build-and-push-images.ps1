# push-existing-image.ps1
# Tag and push existing Docker image to multiple ECR repositories

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "default",

    [Parameter(Mandatory=$false)]
    [string]$SourceImage = "smart-atp-api:v1.0"
)

$ErrorActionPreference = "Stop"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Smart ATP - Tag & Push Existing Image" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# 1. Get AWS Account ID
Write-Host "[1/5] Getting AWS Account ID..." -ForegroundColor Yellow
$accountId = aws sts get-caller-identity --query Account --output text --profile $Profile --region $Region
Write-Host "  Account ID: $accountId" -ForegroundColor Green

# 2. Login to ECR
Write-Host "`n[2/5] Logging into ECR..." -ForegroundColor Yellow
aws ecr get-login-password --region $Region --profile $Profile |
docker login --username AWS --password-stdin "$accountId.dkr.ecr.$Region.amazonaws.com"

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] ECR login failed!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] ECR login successful" -ForegroundColor Green

# 4. Define ECR repositories
$repositories = @(
    "ecs-smart-atp-$ClientName",
    "ecs-smart-atp-$ClientName-report",
    "ecs-smart-atp-$ClientName-worker"
)

# 5. Tag & Push to all repos
$step = 4
foreach ($repoName in $repositories) {

    $imageUri = "$accountId.dkr.ecr.$Region.amazonaws.com/$repoName`:latest"

    Write-Host "`n[$step/5] Tagging image for $repoName..." -ForegroundColor Yellow
    docker tag $SourceImage $imageUri
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [ERROR] Tagging failed for $repoName" -ForegroundColor Red
        exit 1
    }
    Write-Host "  [OK] Tagged: $imageUri" -ForegroundColor Green

    Write-Host "  Pushing image to ECR..." -ForegroundColor Yellow
    docker push $imageUri
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [ERROR] Push failed for $repoName" -ForegroundColor Red
        exit 1
    }

    Write-Host "  [OK] Pushed successfully" -ForegroundColor Green
    Write-Host "  URI: $imageUri" -ForegroundColor Cyan
}

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Tag & Push Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Next Steps:" -ForegroundColor Yellow
Write-Host "  1. Update ECS Task Definitions to use these images" -ForegroundColor White
Write-Host "  2. ALB/NLB health checks will hit /HealthCheck" -ForegroundColor White
Write-Host ""
