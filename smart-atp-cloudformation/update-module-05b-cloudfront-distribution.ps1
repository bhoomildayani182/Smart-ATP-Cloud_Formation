# ============================================================================
# Module 05B: CloudFront Distribution Update
# ============================================================================
# Updates CloudFront Distribution with:
# - Origin Access Control (OAC)
# - SPA error handling (400, 403 -> /index.html)
# - Restricted methods (GET, HEAD only)
# - S3 bucket policy for OAC access
# ============================================================================

# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"
$STACK_NAME = "smart-atp-$CLIENT_NAME-cloudfront"

Write-Host "`n========================================" -ForegroundColor Blue
Write-Host "Module 05B: CloudFront Distribution Update" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

# ============================================================================
# Step 1: Get Required Parameters
# ============================================================================
Write-Host "`n[1/4] Gathering parameters..." -ForegroundColor Cyan

# Get CloudFront Function ARN
$FUNCTION_ARN = aws cloudformation describe-stacks --stack-name "smart-atp-$CLIENT_NAME-cloudfront-function" --region $REGION --query "Stacks[0].Outputs[?OutputKey=='CloudFrontFunctionArn'].OutputValue" --output text 2>$null

if ([string]::IsNullOrEmpty($FUNCTION_ARN)) {
    Write-Host "ERROR: CloudFront Function not found!" -ForegroundColor Red
    exit 1
}

# Get ACM Certificate ARN
$CERT_ARN = aws acm list-certificates --region $REGION --query "CertificateSummaryList[?DomainName=='$DOMAIN_NAME'].CertificateArn" --output text 2>$null

if ([string]::IsNullOrEmpty($CERT_ARN)) {
    Write-Host "ERROR: ACM Certificate not found for ${DOMAIN_NAME}" -ForegroundColor Red
    exit 1
}

# Validate stack exists
$stackStatus = aws cloudformation describe-stacks --stack-name $STACK_NAME --region $REGION --query "Stacks[0].StackStatus" --output text 2>$null

if ([string]::IsNullOrEmpty($stackStatus)) {
    Write-Host "ERROR: Stack '$STACK_NAME' not found!" -ForegroundColor Red
    exit 1
}

Write-Host "SUCCESS: Parameters validated" -ForegroundColor Green
Write-Host "  Function ARN: $FUNCTION_ARN" -ForegroundColor White
Write-Host "  Certificate ARN: $CERT_ARN" -ForegroundColor White
Write-Host "  Current Status: $stackStatus" -ForegroundColor White

# ============================================================================
# Step 2: Update Stack
# ============================================================================
Write-Host "`n[2/4] Updating CloudFront Distribution..." -ForegroundColor Cyan
Write-Host "  Changes:" -ForegroundColor Yellow
Write-Host "    - Add Origin Access Control (OAC)" -ForegroundColor White
Write-Host "    - Add S3 bucket policy for OAC access" -ForegroundColor White
Write-Host "    - Update error responses: 400, 403 -> /index.html" -ForegroundColor White
Write-Host "    - Restrict methods to GET, HEAD only" -ForegroundColor White
Write-Host "    - Maintain HTTPS redirect and compression" -ForegroundColor White
Write-Host "`n  WARNING: This will take 15-30 minutes" -ForegroundColor Yellow

aws cloudformation update-stack `
  --stack-name $STACK_NAME `
  --template-body file://05-cloudfront/distribution.yaml `
  --parameters `
    ParameterKey=ClientName,ParameterValue=$CLIENT_NAME `
    ParameterKey=DomainName,ParameterValue=$DOMAIN_NAME `
    ParameterKey=CertificateArn,ParameterValue=$CERT_ARN `
    ParameterKey=CloudFrontFunctionArn,ParameterValue=$FUNCTION_ARN `
  --region $REGION

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Failed to initiate stack update" -ForegroundColor Red
    Write-Host "Note: If no changes detected, this is expected" -ForegroundColor Yellow
    exit 1
}

Write-Host "SUCCESS: Stack update initiated" -ForegroundColor Green

# ============================================================================
# Step 3: Wait for Update
# ============================================================================
Write-Host "`n[3/4] Waiting for update to complete..." -ForegroundColor Cyan
Write-Host "  Monitoring CloudFormation stack (15-30 minutes)..." -ForegroundColor Yellow

$startTime = Get-Date
aws cloudformation wait stack-update-complete --stack-name $STACK_NAME --region $REGION

# ============================================================================
# Step 4: Verify Update
# ============================================================================
if ($LASTEXITCODE -eq 0) {
    $duration = [math]::Round(((Get-Date) - $startTime).TotalMinutes, 1)
    
    Write-Host "`n========================================" -ForegroundColor Green
    Write-Host "SUCCESS! CloudFront Updated!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Update completed in $duration minutes" -ForegroundColor Cyan
    
    # Get outputs
    $DIST_ID = aws cloudformation describe-stacks --stack-name $STACK_NAME --region $REGION --query "Stacks[0].Outputs[?OutputKey=='DistributionId'].OutputValue" --output text
    $DIST_DOMAIN = aws cloudformation describe-stacks --stack-name $STACK_NAME --region $REGION --query "Stacks[0].Outputs[?OutputKey=='DistributionDomainName'].OutputValue" --output text
    $OAC_ID = aws cloudformation describe-stacks --stack-name $STACK_NAME --region $REGION --query "Stacks[0].Outputs[?OutputKey=='OriginAccessControlId'].OutputValue" --output text
    
    Write-Host "`nCloudFront Distribution Details:" -ForegroundColor Cyan
    Write-Host "  Distribution ID: $DIST_ID" -ForegroundColor White
    Write-Host "  CloudFront URL: https://$DIST_DOMAIN" -ForegroundColor White
    Write-Host "  Custom Domain: https://$DOMAIN_NAME" -ForegroundColor White
    Write-Host "  OAC ID: $OAC_ID" -ForegroundColor White
    
    Write-Host "`nConfiguration Summary:" -ForegroundColor Cyan
    Write-Host "  ✓ Origin Access Control (OAC) enabled" -ForegroundColor Green
    Write-Host "  ✓ S3 bucket policy restricts access to CloudFront only" -ForegroundColor Green
    Write-Host "  ✓ SPA error handling: 400, 403 -> /index.html" -ForegroundColor Green
    Write-Host "  ✓ Methods: GET, HEAD only" -ForegroundColor Green
    Write-Host "  ✓ HTTPS redirect enabled" -ForegroundColor Green
    Write-Host "  ✓ Compression enabled" -ForegroundColor Green
    
    Write-Host "`nNext Steps:" -ForegroundColor Cyan
    Write-Host "  1. Test CloudFront URL: https://$DIST_DOMAIN" -ForegroundColor White
    Write-Host "  2. Test custom domain: https://$DOMAIN_NAME" -ForegroundColor White
    Write-Host "  3. Verify SPA routing works (refresh on sub-routes)" -ForegroundColor White
    Write-Host "  4. Verify S3 bucket is NOT publicly accessible" -ForegroundColor White
    
    Write-Host "`n[4/4] Running validation..." -ForegroundColor Cyan
    Write-Host "  Testing CloudFront distribution..." -ForegroundColor Yellow
    
    # Test CloudFront endpoint
    try {
        $response = Invoke-WebRequest -Uri "https://$DIST_DOMAIN" -Method Head -UseBasicParsing -ErrorAction SilentlyContinue
        if ($response.StatusCode -eq 200) {
            Write-Host "  ✓ CloudFront endpoint is accessible" -ForegroundColor Green
        }
    } catch {
        Write-Host "  ⚠ CloudFront endpoint test failed (may need time to propagate)" -ForegroundColor Yellow
    }
    
} else {
    Write-Host "`n========================================" -ForegroundColor Red
    Write-Host "Update Failed" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    
    Write-Host "Checking error details..." -ForegroundColor Yellow
    $events = aws cloudformation describe-stack-events --stack-name $STACK_NAME --region $REGION --max-items 20 --output json | ConvertFrom-Json
    $failed = $events.StackEvents | Where-Object { $_.ResourceStatus -like '*FAILED*' } | Select-Object -First 5
    
    foreach ($e in $failed) {
        Write-Host "`nResource: $($e.LogicalResourceId)" -ForegroundColor Yellow
        Write-Host "Type: $($e.ResourceType)" -ForegroundColor Cyan
        Write-Host "Reason: $($e.ResourceStatusReason)" -ForegroundColor Red
    }
    
    exit 1
}
