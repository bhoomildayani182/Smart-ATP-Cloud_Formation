# =============================================================================
# Phase 1: Core Infrastructure Deployment
# =============================================================================
# Deploys Modules 01, 03, 04, 05 in proper sequence
# Modules: Networking, ECR, S3, CloudFront (Function + Distribution)
# =============================================================================

$ErrorActionPreference = "Stop"

# Import utility functions
. "$PSScriptRoot\deployment-utils.ps1"

# =============================================================================
# Configuration
# =============================================================================

$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

Write-SectionHeader "Phase 1: Core Infrastructure Deployment"
Write-Host "Client: $CLIENT_NAME" -ForegroundColor White
Write-Host "Domain: $DOMAIN_NAME" -ForegroundColor White
Write-Host "Region: $REGION" -ForegroundColor White
Write-Host ""

# Validate parameters
$params = @{
    CLIENT_NAME = $CLIENT_NAME
    DOMAIN_NAME = $DOMAIN_NAME
    REGION = $REGION
}

if (-not (Test-RequiredParameters -Parameters $params)) {
    Write-DeploymentLog "Parameter validation failed" -Level Error
    exit 1
}

# =============================================================================
# Deployment Summary
# =============================================================================

Write-Host "Deployment Plan:" -ForegroundColor Cyan
Write-Host "  1. Module 01 - Networking - 3-5 min" -ForegroundColor White
Write-Host "  2. Module 03 - ECR - 1-2 min" -ForegroundColor White
Write-Host "  3. Module 04 - S3 - 1-2 min" -ForegroundColor White
Write-Host "  4. Module 05A - CloudFront Function - 1 min" -ForegroundColor White
Write-Host "  5. Module 05B - CloudFront Distribution - 15-30 min" -ForegroundColor White
Write-Host ""
Write-Host "Total estimated time: 20-40 minutes" -ForegroundColor Yellow
Write-Host ""

$confirm = Read-Host "Proceed with deployment? (Y/N)"
if ($confirm -notmatch '^[Yy]$') {
    Write-DeploymentLog "Deployment cancelled by user" -Level Warning
    exit 0
}

# =============================================================================
# Module 01: Networking
# =============================================================================

Write-SectionHeader "Module 01: Networking"

$module01StackName = "smart-atp-$CLIENT_NAME-networking"
$module01Template = "01-networking/vpc.yaml"

Write-DeploymentLog "Deploying VPC, Subnets, NAT Gateway, Security Groups..." -Level Info

$module01Params = @{
    ClientName = $CLIENT_NAME
}

$module01Success = Deploy-CloudFormationStack `
    -StackName $module01StackName `
    -TemplatePath $module01Template `
    -Parameters $module01Params `
    -Region $REGION `
    -WaitForCompletion $true `
    -TimeoutMinutes 10

if (-not $module01Success) {
    Write-DeploymentLog "Module 01 deployment failed" -Level Error
    Write-DeploymentLog "Aborting Phase 1 deployment" -Level Error
    exit 1
}

# Validate outputs
Write-DeploymentLog "Validating Module 01 outputs..." -Level Info
$vpcId = Get-StackOutput -StackName $module01StackName -OutputKey "VpcId" -Region $REGION
$publicSubnet1 = Get-StackOutput -StackName $module01StackName -OutputKey "PublicSubnet1" -Region $REGION
$privateSubnet1 = Get-StackOutput -StackName $module01StackName -OutputKey "PrivateSubnet1" -Region $REGION

if ([string]::IsNullOrEmpty($vpcId)) {
    Write-DeploymentLog "Failed to retrieve VPC ID from Module 01" -Level Error
    exit 1
}

Write-DeploymentLog "Module 01 deployed successfully!" -Level Success
Write-Host "  VPC ID: $vpcId" -ForegroundColor Green
Write-Host "  Public Subnet 1: $publicSubnet1" -ForegroundColor Green
Write-Host "  Private Subnet 1: $privateSubnet1" -ForegroundColor Green

# =============================================================================
# Module 03: ECR
# =============================================================================

Write-SectionHeader "Module 03: ECR Repositories"

$module03StackName = "smart-atp-$CLIENT_NAME-ecr"
$module03Template = "03-ecr/repositories.yaml"

Write-DeploymentLog "Deploying ECR repositories for API, Report, Worker..." -Level Info

$module03Params = @{
    ClientName = $CLIENT_NAME
}

$module03Success = Deploy-CloudFormationStack `
    -StackName $module03StackName `
    -TemplatePath $module03Template `
    -Parameters $module03Params `
    -Region $REGION `
    -WaitForCompletion $true `
    -TimeoutMinutes 5

if (-not $module03Success) {
    Write-DeploymentLog "Module 03 deployment failed" -Level Error
    Write-DeploymentLog "Aborting Phase 1 deployment" -Level Error
    exit 1
}

# Validate outputs
Write-DeploymentLog "Validating Module 03 outputs..." -Level Info
$apiRepoUri = Get-StackOutput -StackName $module03StackName -OutputKey "ApiRepositoryUri" -Region $REGION
$reportRepoUri = Get-StackOutput -StackName $module03StackName -OutputKey "ReportRepositoryUri" -Region $REGION
$workerRepoUri = Get-StackOutput -StackName $module03StackName -OutputKey "WorkerRepositoryUri" -Region $REGION

Write-DeploymentLog "Module 03 deployed successfully!" -Level Success
Write-Host "  API Repository: $apiRepoUri" -ForegroundColor Green
Write-Host "  Report Repository: $reportRepoUri" -ForegroundColor Green
Write-Host "  Worker Repository: $workerRepoUri" -ForegroundColor Green

# =============================================================================
# Module 04: S3 Buckets
# =============================================================================

Write-SectionHeader "Module 04: S3 Buckets"

$module04StackName = "smart-atp-$CLIENT_NAME-s3"
$module04Template = "04-s3/buckets.yaml"

Write-DeploymentLog "Deploying S3 buckets for Frontend, File Storage, Pipeline..." -Level Info

$module04Params = @{
    ClientName = $CLIENT_NAME
    DomainName = $DOMAIN_NAME
}

$module04Success = Deploy-CloudFormationStack `
    -StackName $module04StackName `
    -TemplatePath $module04Template `
    -Parameters $module04Params `
    -Region $REGION `
    -WaitForCompletion $true `
    -TimeoutMinutes 5

if (-not $module04Success) {
    Write-DeploymentLog "Module 04 deployment failed" -Level Error
    Write-DeploymentLog "Aborting Phase 1 deployment" -Level Error
    exit 1
}

# Validate outputs
Write-DeploymentLog "Validating Module 04 outputs..." -Level Info
$frontendBucket = Get-StackOutput -StackName $module04StackName -OutputKey "FrontendBucketName" -Region $REGION
$fileStorageBucket = Get-StackOutput -StackName $module04StackName -OutputKey "FileStorageBucketName" -Region $REGION

Write-DeploymentLog "Module 04 deployed successfully!" -Level Success
Write-Host "  Frontend Bucket: $frontendBucket" -ForegroundColor Green
Write-Host "  File Storage Bucket: $fileStorageBucket" -ForegroundColor Green

# =============================================================================
# Module 05A: CloudFront Function
# =============================================================================

Write-SectionHeader "Module 05A: CloudFront Function"

$module05aStackName = "smart-atp-$CLIENT_NAME-cloudfront-function"
$module05aTemplate = "05-cloudfront/function.yaml"

Write-DeploymentLog "Deploying CloudFront path rewrite function..." -Level Info

# No parameters needed for CloudFront Function
$module05aParams = @{}

$module05aSuccess = Deploy-CloudFormationStack `
    -StackName $module05aStackName `
    -TemplatePath $module05aTemplate `
    -Parameters $module05aParams `
    -Region $REGION `
    -WaitForCompletion $true `
    -TimeoutMinutes 5

if (-not $module05aSuccess) {
    Write-DeploymentLog "Module 05A deployment failed" -Level Error
    Write-DeploymentLog "Aborting Phase 1 deployment" -Level Error
    exit 1
}

# Validate outputs
Write-DeploymentLog "Validating Module 05A outputs..." -Level Info
$functionArn = Get-StackOutput -StackName $module05aStackName -OutputKey "CloudFrontFunctionArn" -Region $REGION

if ([string]::IsNullOrEmpty($functionArn)) {
    Write-DeploymentLog "Failed to retrieve CloudFront Function ARN" -Level Error
    exit 1
}

Write-DeploymentLog "Module 05A deployed successfully!" -Level Success
Write-Host "  Function ARN: $functionArn" -ForegroundColor Green

# =============================================================================
# Module 05B: CloudFront Distribution
# =============================================================================

Write-SectionHeader "Module 05B: CloudFront Distribution"

$module05bStackName = "smart-atp-$CLIENT_NAME-cloudfront"
$module05bTemplate = "05-cloudfront/distribution.yaml"

Write-DeploymentLog "Gathering required parameters..." -Level Info

# Get Certificate ARN
Write-DeploymentLog "Fetching ACM Certificate ARN..." -Level Info
$certArn = aws acm list-certificates `
    --region $REGION `
    --query "CertificateSummaryList[?DomainName=='$DOMAIN_NAME'].CertificateArn" `
    --output text 2>$null

if ([string]::IsNullOrEmpty($certArn)) {
    Write-DeploymentLog "ACM Certificate not found for domain: $DOMAIN_NAME" -Level Error
    Write-DeploymentLog "Please deploy Module 02 first" -Level Error
    exit 1
}

Write-DeploymentLog "Certificate ARN: $certArn" -Level Success

# Get Hosted Zone ID
Write-DeploymentLog "Fetching Route53 Hosted Zone ID..." -Level Info
$hostedZoneId = aws route53 list-hosted-zones `
    --query "HostedZones[?Name=='$DOMAIN_NAME.'].Id" `
    --output text 2>$null

if ([string]::IsNullOrEmpty($hostedZoneId)) {
    Write-DeploymentLog "Hosted Zone not found for domain: $DOMAIN_NAME" -Level Error
    Write-DeploymentLog "Please deploy Module 02 first" -Level Error
    exit 1
}

# Remove /hostedzone/ prefix
$hostedZoneId = $hostedZoneId.Replace('/hostedzone/', '')
Write-DeploymentLog "Hosted Zone ID: $hostedZoneId" -Level Success

Write-DeploymentLog "Deploying CloudFront Distribution (15-30 minutes)..." -Level Info
Write-Host ""
Write-Host "NOTE: DNS A record will be created automatically!" -ForegroundColor Cyan
Write-Host ""

$module05bParams = @{
    ClientName = $CLIENT_NAME
    DomainName = $DOMAIN_NAME
    CertificateArn = $certArn
    CloudFrontFunctionArn = $functionArn
    HostedZoneId = $hostedZoneId
}

$module05bSuccess = Deploy-CloudFormationStack `
    -StackName $module05bStackName `
    -TemplatePath $module05bTemplate `
    -Parameters $module05bParams `
    -Region $REGION `
    -WaitForCompletion $true `
    -TimeoutMinutes 35

if (-not $module05bSuccess) {
    Write-DeploymentLog "Module 05B deployment failed" -Level Error
    Write-DeploymentLog "Phase 1 deployment completed with errors" -Level Error
    exit 1
}

# Validate outputs
Write-DeploymentLog "Validating Module 05B outputs..." -Level Info
$distributionId = Get-StackOutput -StackName $module05bStackName -OutputKey "DistributionId" -Region $REGION
$distributionDomain = Get-StackOutput -StackName $module05bStackName -OutputKey "DistributionDomainName" -Region $REGION
$dnsRecord = Get-StackOutput -StackName $module05bStackName -OutputKey "DnsRecordName" -Region $REGION

Write-DeploymentLog "Module 05B deployed successfully!" -Level Success
Write-Host "  Distribution ID: $distributionId" -ForegroundColor Green
Write-Host "  CloudFront Domain: $distributionDomain" -ForegroundColor Green
Write-Host "  DNS A Record: $dnsRecord" -ForegroundColor Green

# =============================================================================
# Deployment Summary
# =============================================================================

Write-Host ""
Write-Host "========================================" -ForegroundColor Green
Write-Host " Phase 1 Deployment Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host ""

Write-Host "Deployed Stacks:" -ForegroundColor Cyan
Write-Host "  * $module01StackName (Networking)" -ForegroundColor Green
Write-Host "  * $module03StackName (ECR)" -ForegroundColor Green
Write-Host "  * $module04StackName (S3)" -ForegroundColor Green
Write-Host "  * $module05aStackName (CloudFront Function)" -ForegroundColor Green
Write-Host "  * $module05bStackName (CloudFront Distribution)" -ForegroundColor Green
Write-Host ""

Write-Host "Key Resources:" -ForegroundColor Cyan
Write-Host "  VPC ID: $vpcId" -ForegroundColor White
Write-Host "  API ECR: $apiRepoUri" -ForegroundColor White
Write-Host "  Frontend Bucket: $frontendBucket" -ForegroundColor White
Write-Host "  CloudFront URL: https://$distributionDomain" -ForegroundColor White
Write-Host "  Custom Domain: https://$DOMAIN_NAME" -ForegroundColor White
Write-Host ""

Write-Host "Next Steps:" -ForegroundColor Cyan
Write-Host "  1. Upload frontend files to S3 bucket: $frontendBucket" -ForegroundColor White
Write-Host "  2. Push Docker images to ECR repositories" -ForegroundColor White
Write-Host "  3. Wait 1-2 minutes for DNS propagation" -ForegroundColor White
Write-Host "  4. Test your site: https://$DOMAIN_NAME" -ForegroundColor White
Write-Host "  5. Proceed with Phase 2 deployment" -ForegroundColor White
Write-Host ""

Write-DeploymentLog "Phase 1 deployment completed successfully!" -Level Success
