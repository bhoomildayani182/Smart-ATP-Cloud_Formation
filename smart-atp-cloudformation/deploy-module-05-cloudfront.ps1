# ============================================================================
# Module 05B: CloudFront Distribution Deployment
# ============================================================================
# Deploys CloudFront Distribution with dynamic client parameters
# Requires: Module 05A (CloudFront Function) to be deployed first
# ============================================================================

# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

Write-Host "`n========================================" -ForegroundColor Blue
Write-Host "Module 05B: CloudFront Distribution" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

# ============================================================================
# Step 1: Get Required Parameters
# ============================================================================
Write-Host "`n[1/4] Gathering parameters..." -ForegroundColor Cyan

# Get CloudFront Function ARN
$FUNCTION_ARN = aws cloudformation describe-stacks --stack-name "smart-atp-$CLIENT_NAME-cloudfront-function" --region $REGION --query "Stacks[0].Outputs[?OutputKey=='CloudFrontFunctionArn'].OutputValue" --output text 2>$null

if ([string]::IsNullOrEmpty($FUNCTION_ARN)) {
    Write-Host "ERROR: CloudFront Function not found!" -ForegroundColor Red
    Write-Host "Please deploy Module 05A first:" -ForegroundColor Yellow
    Write-Host "  aws cloudformation create-stack --stack-name `"smart-atp-$CLIENT_NAME-cloudfront-function`" --template-body file://05-cloudfront/function.yaml --region $REGION" -ForegroundColor White
    exit 1
}

# Get ACM Certificate ARN
$CERT_ARN = aws acm list-certificates --region $REGION --query "CertificateSummaryList[?DomainName=='$DOMAIN_NAME'].CertificateArn" --output text 2>$null

if ([string]::IsNullOrEmpty($CERT_ARN)) {
    Write-Host "ERROR: ACM Certificate not found for ${DOMAIN_NAME}" -ForegroundColor Red
    Write-Host "Please deploy Module 02 first" -ForegroundColor Yellow
    exit 1
}

Write-Host "SUCCESS: Parameters validated" -ForegroundColor Green
Write-Host "  Function ARN: $FUNCTION_ARN" -ForegroundColor White
Write-Host "  Certificate ARN: $CERT_ARN" -ForegroundColor White

# ============================================================================
# Step 2: Clean up failed stacks
# ============================================================================
Write-Host "`n[2/4] Cleaning up failed stacks..." -ForegroundColor Cyan

$failedStacks = @(
    "smart-atp-$CLIENT_NAME-cloudfront-distribution",
    "smart-atp-$CLIENT_NAME-cloudfront-final",
    "smart-atp-$CLIENT_NAME-cloudfront-v2",
    "smart-atp-$CLIENT_NAME-cloudfront-dist"
)

foreach ($stackName in $failedStacks) {
    $stackExists = aws cloudformation describe-stacks --stack-name $stackName --region $REGION 2>$null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  Deleting failed stack: $stackName" -ForegroundColor Yellow
        aws cloudformation delete-stack --stack-name $stackName --region $REGION
    }
}

Write-Host "  Waiting for cleanup..." -ForegroundColor Yellow
Start-Sleep -Seconds 20


# ============================================================================
# Step 3: Get Route53 Hosted Zone ID
# ============================================================================
Write-Host "`n[3/5] Getting Route53 Hosted Zone ID..." -ForegroundColor Cyan

$HOSTED_ZONE_ID = aws route53 list-hosted-zones `
  --query "HostedZones[?Name=='$DOMAIN_NAME.'].Id" `
  --output text 2>$null

if ([string]::IsNullOrEmpty($HOSTED_ZONE_ID)) {
    Write-Host "ERROR: Hosted zone not found for ${DOMAIN_NAME}" -ForegroundColor Red
    Write-Host "Please deploy Module 02 first" -ForegroundColor Yellow
    exit 1
}

# Remove /hostedzone/ prefix
$HOSTED_ZONE_ID = $HOSTED_ZONE_ID.Replace('/hostedzone/', '')

Write-Host "SUCCESS: Hosted Zone ID found" -ForegroundColor Green
Write-Host "  Hosted Zone ID: $HOSTED_ZONE_ID" -ForegroundColor White

# ============================================================================
# Step 4: Deploy CloudFront Distribution
# ============================================================================
Write-Host "`n[4/5] Deploying CloudFront Distribution..." -ForegroundColor Cyan

$stackName = "smart-atp-$CLIENT_NAME-cloudfront"

Write-Host "  Stack Name: $stackName" -ForegroundColor White
Write-Host "  WARNING: This will take 15-30 minutes" -ForegroundColor Yellow
Write-Host "  NOTE: DNS A record will be created automatically!" -ForegroundColor Cyan

aws cloudformation create-stack `
  --stack-name $stackName `
  --template-body file://05-cloudfront/distribution.yaml `
  --parameters `
    ParameterKey=ClientName,ParameterValue=$CLIENT_NAME `
    ParameterKey=DomainName,ParameterValue=$DOMAIN_NAME `
    ParameterKey=CertificateArn,ParameterValue=$CERT_ARN `
    ParameterKey=CloudFrontFunctionArn,ParameterValue=$FUNCTION_ARN `
    ParameterKey=HostedZoneId,ParameterValue=$HOSTED_ZONE_ID `
  --region $REGION

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Failed to create stack" -ForegroundColor Red
    exit 1
}

Write-Host "SUCCESS: Stack creation initiated" -ForegroundColor Green


# ============================================================================
# Step 5: Wait for Deployment
# ============================================================================
Write-Host "`n[5/5] Waiting for deployment..." -ForegroundColor Cyan
Write-Host "  Monitoring CloudFormation stack (15-30 minutes)..." -ForegroundColor Yellow

$startTime = Get-Date
aws cloudformation wait stack-create-complete --stack-name $stackName --region $REGION

if ($LASTEXITCODE -eq 0) {
    $duration = [math]::Round(((Get-Date) - $startTime).TotalMinutes, 1)
    
    Write-Host "`n========================================" -ForegroundColor Green
    Write-Host "SUCCESS! CloudFront Deployed!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Deployment completed in $duration minutes" -ForegroundColor Cyan
    
    # Get outputs
    $DIST_ID = aws cloudformation describe-stacks --stack-name $stackName --region $REGION --query "Stacks[0].Outputs[?OutputKey=='DistributionId'].OutputValue" --output text
    $DIST_DOMAIN = aws cloudformation describe-stacks --stack-name $stackName --region $REGION --query "Stacks[0].Outputs[?OutputKey=='DistributionDomainName'].OutputValue" --output text
    $OAC_ID = aws cloudformation describe-stacks --stack-name $stackName --region $REGION --query "Stacks[0].Outputs[?OutputKey=='OriginAccessControlId'].OutputValue" --output text
    $DNS_RECORD = aws cloudformation describe-stacks --stack-name $stackName --region $REGION --query "Stacks[0].Outputs[?OutputKey=='DnsRecordName'].OutputValue" --output text
    
    Write-Host "`nCloudFront Distribution Details:" -ForegroundColor Cyan
    Write-Host "  Distribution ID: $DIST_ID" -ForegroundColor White
    Write-Host "  CloudFront URL: https://$DIST_DOMAIN" -ForegroundColor White
    Write-Host "  Custom Domain: https://$DOMAIN_NAME" -ForegroundColor White
    Write-Host "  OAC ID: $OAC_ID" -ForegroundColor White
    
    Write-Host "`nDNS Configuration:" -ForegroundColor Cyan
    Write-Host "  DNS A Record: $DNS_RECORD (created automatically)" -ForegroundColor Green
    Write-Host "  Points to: $DIST_DOMAIN" -ForegroundColor White
    Write-Host "  Hosted Zone ID: $HOSTED_ZONE_ID" -ForegroundColor White
    
    Write-Host "`nNext Steps:" -ForegroundColor Cyan
    Write-Host "  1. Upload frontend files to S3 bucket: $DOMAIN_NAME" -ForegroundColor White
    Write-Host "  2. Wait 1-2 minutes for DNS propagation" -ForegroundColor White
    Write-Host "  3. Test your site: https://$DOMAIN_NAME" -ForegroundColor White
    
} else {
    Write-Host "`n========================================" -ForegroundColor Red
    Write-Host "Deployment Failed" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    
    Write-Host "Checking error details..." -ForegroundColor Yellow
    $events = aws cloudformation describe-stack-events --stack-name $stackName --region $REGION --max-items 20 --output json | ConvertFrom-Json
    $failed = $events.StackEvents | Where-Object { $_.ResourceStatus -like '*FAILED*' } | Select-Object -First 5
    
    foreach ($e in $failed) {
        Write-Host "`nResource: $($e.LogicalResourceId)" -ForegroundColor Yellow
        Write-Host "Type: $($e.ResourceType)" -ForegroundColor Cyan
        Write-Host "Reason: $($e.ResourceStatusReason)" -ForegroundColor Red
    }
    
    exit 1
}
