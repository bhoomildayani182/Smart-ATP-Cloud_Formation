# deploy-websocket-api.ps1
# Deploy WebSocket API Gateway

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$AwsProfile = "default",
    [string]$Domain = ""
)

$ErrorActionPreference = "Stop"

Write-Host "`n=== WebSocket API Gateway Deployment ===" -ForegroundColor Cyan

Set-Location "d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation"

# Get ALB DNS if domain not provided
if (-not $Domain) {
    Write-Host "[1/2] Getting ALB DNS name..." -ForegroundColor Yellow
    $Domain = aws elbv2 describe-load-balancers --region $Region --query "LoadBalancers[?LoadBalancerName=='$ClientName-alb'].DNSName" --output text
    
    if (-not $Domain) {
        Write-Host "  [ERROR] ALB not found! Please provide domain manually." -ForegroundColor Red
        Write-Host "  Usage: .\deploy-websocket-api.ps1 -Domain your-alb-dns.amazonaws.com" -ForegroundColor Yellow
        exit 1
    }
    
    Write-Host "  Using ALB DNS: $Domain" -ForegroundColor Green
}

# Deploy WebSocket API
Write-Host "`n[2/2] Deploying WebSocket API..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name "smart-atp-$ClientName-websocket" `
    --template-file "12-apigateway/websocket.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "Domain=$Domain" `
    --region $Region `
    --profile $AwsProfile

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] WebSocket API deployment failed!" -ForegroundColor Red
    exit 1
}

Write-Host "`n=== Deployment Complete ===" -ForegroundColor Green

# Get WebSocket URL
$wsUrl = aws cloudformation describe-stacks --stack-name "smart-atp-$ClientName-websocket" --region $Region --query "Stacks[0].Outputs[?OutputKey=='WSEndpointURL'].OutputValue" --output text

Write-Host "`nWebSocket URL: $wsUrl" -ForegroundColor Cyan
Write-Host "`nTest connection:" -ForegroundColor Yellow
Write-Host "  wscat -c $wsUrl" -ForegroundColor White
Write-Host ""
