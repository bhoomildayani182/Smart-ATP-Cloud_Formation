# build-and-push-custom-image.ps1
# Build custom Docker image and push to ECR

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$ImageTag = "v1.0"
)

$ErrorActionPreference = "Stop"

Write-Host "`n=== Building Custom Docker Image ===" -ForegroundColor Cyan

# Get ECR repository URI
$ecrStack = "smart-atp-$ClientName-ecr"
$apiRepo = aws cloudformation describe-stacks --stack-name $ecrStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ApiRepositoryUri'].OutputValue" --output text

if (-not $apiRepo) {
    Write-Host "[ERROR] ECR repository not found!" -ForegroundColor Red
    exit 1
}

Write-Host "ECR Repository: $apiRepo" -ForegroundColor Yellow

# Login to ECR
Write-Host "`n[1/4] Logging in to ECR..." -ForegroundColor Yellow
aws ecr get-login-password --region $Region | docker login --username AWS --password-stdin $apiRepo.Split('/')[0]

# Build image
Write-Host "`n[2/4] Building Docker image..." -ForegroundColor Yellow
Set-Location "d:\Bhoomil_PC\smart-atp\docker-app"
docker build -t smart-atp-api:$ImageTag .

if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] Docker build failed!" -ForegroundColor Red
    exit 1
}

# Test image locally
Write-Host "`n[3/4] Testing image locally..." -ForegroundColor Yellow
Write-Host "Starting container..." -ForegroundColor Cyan
$containerId = docker run -d -p 8080:80 smart-atp-api:$ImageTag

Start-Sleep -Seconds 3

Write-Host "Testing health check..." -ForegroundColor Cyan
try {
    $response = Invoke-WebRequest -Uri "http://localhost:8080/HealthCheck" -TimeoutSec 5
    Write-Host "  [OK] Health check returned: $($response.StatusCode)" -ForegroundColor Green
    Write-Host "  Response: $($response.Content)" -ForegroundColor Gray
} catch {
    Write-Host "  [ERROR] Health check failed: $($_.Exception.Message)" -ForegroundColor Red
    docker stop $containerId
    docker rm $containerId
    exit 1
}

Write-Host "Stopping test container..." -ForegroundColor Cyan
docker stop $containerId | Out-Null
docker rm $containerId | Out-Null

# Tag and push to ECR
Write-Host "`n[4/4] Pushing to ECR..." -ForegroundColor Yellow
docker tag smart-atp-api:$ImageTag "$apiRepo`:$ImageTag"
docker tag smart-atp-api:$ImageTag "$apiRepo`:latest"

docker push "$apiRepo`:$ImageTag"
docker push "$apiRepo`:latest"

Write-Host "`n=== Build Complete ===" -ForegroundColor Green
Write-Host "Image pushed to: $apiRepo`:$ImageTag" -ForegroundColor Cyan
Write-Host "Image pushed to: $apiRepo`:latest" -ForegroundColor Cyan
Write-Host "`nNext: Update task definitions and redeploy services" -ForegroundColor Yellow
Write-Host ""
