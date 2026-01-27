# deploy-lb-final.ps1
# Final load balancer deployment with all fixes
# - Correct health check path: /HealthCheck (capital H and C)
# - Shortened resource names to fit 32-character AWS limit

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$AwsProfile = "default"
)

$env:AWS_PROFILE = $AwsProfile

Write-Host "`n=== Load Balancer Deployment ===" -ForegroundColor Cyan

Set-Location "d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation"

# Get parameters
$NetworkingStack = "smart-atp-$ClientName-networking"
$CertStack = "smart-atp-$ClientName-certificate"

Write-Host "[1/3] Getting parameters..." -ForegroundColor Yellow

$vpcId = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='VpcId'].OutputValue" --output text
$publicSubnet1 = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='PublicSubnet1'].OutputValue" --output text
$publicSubnet2 = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='PublicSubnet2'].OutputValue" --output text
$albSg = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='AlbSecurityGroup'].OutputValue" --output text
$certArn = aws cloudformation describe-stacks --stack-name $CertStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='CertificateArn'].OutputValue" --output text

Write-Host "  VPC: $vpcId" -ForegroundColor Gray
Write-Host "  Certificate: $certArn" -ForegroundColor Gray

# Deploy ALB
Write-Host "`n[2/3] Deploying ALB..." -ForegroundColor Yellow
Write-Host "  Health check path: /HealthCheck" -ForegroundColor Cyan

aws cloudformation deploy `
    --stack-name "smart-atp-$ClientName-alb" `
    --template-file "10-load-balancing/alb.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "VpcId=$vpcId" `
        "PublicSubnet1=$publicSubnet1" `
        "PublicSubnet2=$publicSubnet2" `
        "AlbSecurityGroup=$albSg" `
        "CertificateArn=$certArn" `
    --region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] ALB deployment failed" -ForegroundColor Red
    exit 1
}

# Deploy NLB
Write-Host "`n[3/3] Deploying NLB..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name "smart-atp-$ClientName-nlb" `
    --template-file "10-load-balancing/nlb.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "VpcId=$vpcId" `
        "PublicSubnet1=$publicSubnet1" `
        "PublicSubnet2=$publicSubnet2" `
    --region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] NLB deployment failed" -ForegroundColor Red
    exit 1
}

Write-Host "`n=== Deployment Complete ===" -ForegroundColor Green
Write-Host "Next: Deploy services with deploy-services-simple.ps1" -ForegroundColor Cyan
Write-Host ""

# Display deployed resources
$albDns = aws elbv2 describe-load-balancers --region $Region --query "LoadBalancers[?LoadBalancerName=='$ClientName-alb'].DNSName" --output text
Write-Host "ALB DNS: http://$albDns" -ForegroundColor Yellow
Write-Host "Health Check: http://$albDns/HealthCheck" -ForegroundColor Cyan
Write-Host ""
