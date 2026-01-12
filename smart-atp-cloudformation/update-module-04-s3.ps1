# ============================================================================
# Module 04: S3 Buckets Update
# ============================================================================
# Updates S3 stack to block public access and remove legacy bucket policy
# ============================================================================

# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"
$STACK_NAME = "smart-atp-$CLIENT_NAME-s3"

Write-Host "`n========================================" -ForegroundColor Blue
Write-Host "Module 04: S3 Buckets Update" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

# ============================================================================
# Step 1: Validate Stack Exists
# ============================================================================
Write-Host "`n[1/3] Validating existing stack..." -ForegroundColor Cyan

$stackStatus = aws cloudformation describe-stacks --stack-name $STACK_NAME --region $REGION --query "Stacks[0].StackStatus" --output text 2>$null

if ([string]::IsNullOrEmpty($stackStatus)) {
    Write-Host "ERROR: Stack '$STACK_NAME' not found!" -ForegroundColor Red
    exit 1
}

Write-Host "SUCCESS: Stack found with status: $stackStatus" -ForegroundColor Green

# ============================================================================
# Step 2: Update Stack
# ============================================================================
Write-Host "`n[2/3] Updating S3 stack..." -ForegroundColor Cyan
Write-Host "  Changes:" -ForegroundColor Yellow
Write-Host "    - Enable Block Public Access on frontend bucket" -ForegroundColor White
Write-Host "    - Remove legacy public bucket policy" -ForegroundColor White
Write-Host "    - Prepare for CloudFront OAC access" -ForegroundColor White

aws cloudformation update-stack `
  --stack-name $STACK_NAME `
  --template-body file://04-s3/buckets.yaml `
  --parameters `
    ParameterKey=ClientName,ParameterValue=$CLIENT_NAME `
    ParameterKey=DomainName,ParameterValue=$DOMAIN_NAME `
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
Write-Host "`n[3/3] Waiting for update to complete..." -ForegroundColor Cyan

aws cloudformation wait stack-update-complete --stack-name $STACK_NAME --region $REGION

if ($LASTEXITCODE -eq 0) {
    Write-Host "`n========================================" -ForegroundColor Green
    Write-Host "SUCCESS! S3 Stack Updated!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    
    Write-Host "`nNext Steps:" -ForegroundColor Cyan
    Write-Host "  1. Update CloudFront Function (run update-module-05a-cloudfront-function.ps1)" -ForegroundColor White
    Write-Host "  2. Update CloudFront Distribution (run update-module-05b-cloudfront-distribution.ps1)" -ForegroundColor White
    
} else {
    Write-Host "`n========================================" -ForegroundColor Red
    Write-Host "Update Failed" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    
    Write-Host "Checking error details..." -ForegroundColor Yellow
    $events = aws cloudformation describe-stack-events --stack-name $STACK_NAME --region $REGION --max-items 10 --output json | ConvertFrom-Json
    $failed = $events.StackEvents | Where-Object { $_.ResourceStatus -like '*FAILED*' } | Select-Object -First 3
    
    foreach ($e in $failed) {
        Write-Host "`nResource: $($e.LogicalResourceId)" -ForegroundColor Yellow
        Write-Host "Reason: $($e.ResourceStatusReason)" -ForegroundColor Red
    }
    
    exit 1
}
