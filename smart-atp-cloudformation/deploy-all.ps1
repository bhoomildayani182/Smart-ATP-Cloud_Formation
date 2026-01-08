# Smart ATP - Deploy DNS & Certificate (Modules 1-4)
# Proper deployment sequence for adaptscaletechnologies.com

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",
    
    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1"
)

$ErrorActionPreference = "Stop"
$env:AWS_PAGER = ""

Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "Smart ATP - Modules 1-4 Deployment" -ForegroundColor Cyan
Write-Host "Client: $ClientName" -ForegroundColor Cyan
Write-Host "Domain: ${ClientName}.com" -ForegroundColor Cyan
Write-Host "Region: $Region" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan

# ============================================================================
# Step 1: Deploy DNS Hosted Zone
# ============================================================================
Write-Host "`n[Step 1/5] Deploying DNS Hosted Zone..." -ForegroundColor Blue

$dnsStackName = "smart-atp-$ClientName-dns"

try {
    $stackCheck = aws cloudformation describe-stacks --stack-name $dnsStackName --region $Region 2>&1
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "DNS stack already exists. Skipping..." -ForegroundColor Yellow
    } else {
        Write-Host "Creating DNS hosted zone..." -ForegroundColor Yellow
        aws cloudformation create-stack `
            --stack-name $dnsStackName `
            --template-body file://02-dns-acm/dns-zone.yaml `
            --parameters ParameterKey=DomainName,ParameterValue=${ClientName}.com `
            --region $Region
        
        Write-Host "Waiting for DNS stack creation..." -ForegroundColor Yellow
        aws cloudformation wait stack-create-complete --stack-name $dnsStackName --region $Region
        Write-Host "✅ DNS Hosted Zone created!" -ForegroundColor Green
        
        # Get nameservers
        Write-Host "`n⚠️  IMPORTANT: Update nameservers at your domain registrar" -ForegroundColor Yellow
        $nameservers = aws cloudformation describe-stacks `
            --stack-name $dnsStackName `
            --query "Stacks[0].Outputs[?OutputKey=='HostedZoneNameServers'].OutputValue" `
            --output text `
            --region $Region
        
        if ($nameservers) {
            Write-Host "Nameservers:" -ForegroundColor Cyan
            $nameservers -split ', ' | ForEach-Object { Write-Host "  - $_" -ForegroundColor Cyan }
        }
    }
} catch {
    Write-Host "❌ DNS deployment failed: $_" -ForegroundColor Red
    exit 1
}

# ============================================================================
# Step 2: Deploy ACM Certificate
# ============================================================================
Write-Host "`n[Step 2/5] Deploying ACM Certificate..." -ForegroundColor Blue

$certStackName = "smart-atp-$ClientName-acm"

try {
    $stackCheck = aws cloudformation describe-stacks --stack-name $certStackName --region $Region 2>&1
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Certificate stack already exists. Skipping..." -ForegroundColor Yellow
    } else {
        Write-Host "Creating ACM certificate..." -ForegroundColor Yellow
        aws cloudformation create-stack `
            --stack-name $certStackName `
            --template-body file://02-dns-acm/acm-certificate.yaml `
            --parameters ParameterKey=DomainName,ParameterValue=${ClientName}.com ParameterKey=DnsStackName,ParameterValue=$dnsStackName `
            --region $Region
        
        Write-Host "Waiting for certificate stack creation..." -ForegroundColor Yellow
        aws cloudformation wait stack-create-complete --stack-name $certStackName --region $Region
        Write-Host "✅ ACM Certificate created!" -ForegroundColor Green
        
        # Show certificate domains
        $domains = aws cloudformation describe-stacks `
            --stack-name $certStackName `
            --query "Stacks[0].Outputs[?OutputKey=='CertificateDomains'].OutputValue" `
            --output text `
            --region $Region
        
        if ($domains) {
            Write-Host "`nCertificate covers:" -ForegroundColor Cyan
            $domains -split ', ' | ForEach-Object { Write-Host "  - $_" -ForegroundColor Cyan }
        }
    }
} catch {
    Write-Host "❌ Certificate deployment failed: $_" -ForegroundColor Red
    exit 1
}

# # ============================================================================
# # Step 3: Deploy ECR Repositories
# # ============================================================================
# Write-Host "`n[Step 3/5] Deploying ECR Repositories..." -ForegroundColor Blue

# $ecrStackName = "smart-atp-$ClientName-ecr"

# try {
#     $stackCheck = aws cloudformation describe-stacks --stack-name $ecrStackName --region $Region 2>&1
    
#     if ($LASTEXITCODE -eq 0) {
#         Write-Host "ECR stack already exists. Skipping..." -ForegroundColor Yellow
#     } else {
#         Write-Host "Creating ECR repositories..." -ForegroundColor Yellow
#         aws cloudformation create-stack `
#             --stack-name $ecrStackName `
#             --template-body file://03-ecr/repositories.yaml `
#             --parameters ParameterKey=ClientName,ParameterValue=$ClientName `
#             --region $Region
        
#         Write-Host "Waiting for ECR stack creation..." -ForegroundColor Yellow
#         aws cloudformation wait stack-create-complete --stack-name $ecrStackName --region $Region
#         Write-Host "✅ ECR Repositories created!" -ForegroundColor Green
#     }
# } catch {
#     Write-Host "❌ ECR deployment failed: $_" -ForegroundColor Red
#     exit 1
# }

# # ============================================================================
# # Step 4: Deploy S3 Buckets
# # ============================================================================
# Write-Host "`n[Step 4/5] Deploying S3 Buckets..." -ForegroundColor Blue

# $s3StackName = "smart-atp-$ClientName-s3"

# try {
#     $stackCheck = aws cloudformation describe-stacks --stack-name $s3StackName --region $Region 2>&1
    
#     if ($LASTEXITCODE -eq 0) {
#         Write-Host "S3 stack already exists. Skipping..." -ForegroundColor Yellow
#     } else {
#         Write-Host "Creating S3 buckets..." -ForegroundColor Yellow
#         aws cloudformation create-stack `
#             --stack-name $s3StackName `
#             --template-body file://04-s3/buckets.yaml `
#             --parameters ParameterKey=ClientName,ParameterValue=$ClientName ParameterKey=DomainName,ParameterValue=${ClientName}.com `
#             --region $Region
        
#         Write-Host "Waiting for S3 stack creation..." -ForegroundColor Yellow
#         aws cloudformation wait stack-create-complete --stack-name $s3StackName --region $Region
#         Write-Host "✅ S3 Buckets created!" -ForegroundColor Green
#     }
# } catch {
#     Write-Host "❌ S3 deployment failed: $_" -ForegroundColor Red
#     exit 1
# }

# # ============================================================================
# # Step 5: Deploy Networking
# # ============================================================================
# Write-Host "`n[Step 5/5] Deploying Networking..." -ForegroundColor Blue

# $netStackName = "smart-atp-$ClientName-networking"

# try {
#     $stackCheck = aws cloudformation describe-stacks --stack-name $netStackName --region $Region 2>&1
    
#     if ($LASTEXITCODE -eq 0) {
#         Write-Host "Networking stack already exists. Skipping..." -ForegroundColor Yellow
#     } else {
#         Write-Host "Creating VPC and networking resources..." -ForegroundColor Yellow
#         aws cloudformation create-stack `
#             --stack-name $netStackName `
#             --template-body file://01-networking/vpc.yaml `
#             --parameters ParameterKey=ClientName,ParameterValue=$ClientName `
#             --capabilities CAPABILITY_IAM `
#             --region $Region
        
#         Write-Host "Waiting for networking stack creation (this may take 3-5 minutes)..." -ForegroundColor Yellow
#         aws cloudformation wait stack-create-complete --stack-name $netStackName --region $Region
#         Write-Host "✅ Networking created!" -ForegroundColor Green
#     }
# } catch {
#     Write-Host "❌ Networking deployment failed: $_" -ForegroundColor Red
#     exit 1
# }

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n=========================================" -ForegroundColor Cyan
Write-Host "Deployment Complete!" -ForegroundColor Green
Write-Host "=========================================" -ForegroundColor Cyan

Write-Host "`nDeployed Stacks:" -ForegroundColor Yellow
Write-Host "  1. DNS Hosted Zone: $dnsStackName" -ForegroundColor White
Write-Host "  2. ACM Certificate: $certStackName" -ForegroundColor White
Write-Host "  3. ECR Repositories: $ecrStackName" -ForegroundColor White
Write-Host "  4. S3 Buckets: $s3StackName" -ForegroundColor White
Write-Host "  5. Networking: $netStackName" -ForegroundColor White

Write-Host "`n=========================================" -ForegroundColor Cyan
