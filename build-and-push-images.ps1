# build-and-push-images.ps1
# Build and push Docker images to ECR with /HealthCheck endpoint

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
Write-Host "  Smart ATP - Build & Push Docker Images" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# Get AWS Account ID
Write-Host "[1/8] Getting AWS Account ID..." -ForegroundColor Yellow
$accountId = aws sts get-caller-identity --query Account --output text --profile $Profile --region $Region
Write-Host "  Account ID: $accountId" -ForegroundColor Green

# ECR Login
Write-Host "`n[2/8] Logging into ECR..." -ForegroundColor Yellow
aws ecr get-login-password --region $Region --profile $Profile | docker login --username AWS --password-stdin "$accountId.dkr.ecr.$Region.amazonaws.com"
if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] ECR login failed!" -ForegroundColor Red
    exit 1
}
Write-Host "  [OK] ECR login successful" -ForegroundColor Green

# Define repositories
$repositories = @(
    @{
        Name = "ecs-smart-atp-$ClientName"
        Service = "api"
        DockerfilePath = ".\docker\api\Dockerfile"
    },
    @{
        Name = "ecs-smart-atp-$ClientName-report"
        Service = "report"
        DockerfilePath = ".\docker\report\Dockerfile"
    },
    @{
        Name = "ecs-smart-atp-$ClientName-worker"
        Service = "worker"
        DockerfilePath = ".\docker\worker\Dockerfile"
    }
)

$step = 3
foreach ($repo in $repositories) {
    $repoName = $repo.Name
    $service = $repo.Service
    $dockerfilePath = $repo.DockerfilePath
    $imageUri = "$accountId.dkr.ecr.$Region.amazonaws.com/$repoName"
    
    Write-Host "`n[$step/8] Building $service image..." -ForegroundColor Yellow
    
    # Build image
    docker build -t "$repoName`:latest" -f $dockerfilePath .
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [ERROR] Failed to build $service image!" -ForegroundColor Red
        exit 1
    }
    Write-Host "  [OK] Built $service image" -ForegroundColor Green
    
    $step++
    Write-Host "`n[$step/8] Tagging $service image..." -ForegroundColor Yellow
    
    # Tag image
    docker tag "$repoName`:latest" "$imageUri`:latest"
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [ERROR] Failed to tag $service image!" -ForegroundColor Red
        exit 1
    }
    Write-Host "  [OK] Tagged $service image" -ForegroundColor Green
    
    $step++
    Write-Host "`n[$step/8] Pushing $service image to ECR..." -ForegroundColor Yellow
    
    # Push image
    docker push "$imageUri`:latest"
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [ERROR] Failed to push $service image!" -ForegroundColor Red
        exit 1
    }
    Write-Host "  [OK] Pushed $service image to ECR" -ForegroundColor Green
    Write-Host "  URI: $imageUri`:latest" -ForegroundColor Cyan
    
    $step++
}

# Verify images in ECR
Write-Host "`n[VERIFICATION] Checking images in ECR..." -ForegroundColor Yellow
foreach ($repo in $repositories) {
    $repoName = $repo.Name
    $service = $repo.Service
    
    Write-Host "`n  Checking $service repository..." -ForegroundColor Cyan
    $images = aws ecr describe-images `
        --repository-name $repoName `
        --region $Region `
        --profile $Profile `
        --query "imageDetails[*].[imageTags[0],imagePushedAt]" `
        --output text 2>$null
    
    if ($images) {
        Write-Host "    [OK] Images found in $repoName" -ForegroundColor Green
        Write-Host "    $images" -ForegroundColor Gray
    } else {
        Write-Host "    [WARNING] No images found in $repoName" -ForegroundColor Yellow
    }
}

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Build & Push Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Next Steps:" -ForegroundColor Yellow
Write-Host "  1. Deploy ECS Services (Module 11/12)" -ForegroundColor White
Write-Host "  2. Services will use these images with /HealthCheck endpoint" -ForegroundColor White
Write-Host "  3. ALB/NLB will perform health checks on /HealthCheck" -ForegroundColor White
Write-Host ""
