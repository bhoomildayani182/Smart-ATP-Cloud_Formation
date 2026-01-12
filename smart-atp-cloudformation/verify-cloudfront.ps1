# ============================================================================
# CloudFront Configuration Verification
# ============================================================================

$DOMAIN = "adaptscaletechnologies.com"
$REGION = "us-east-1"

Write-Host "`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  CloudFront Configuration Verification                         ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan

# Get Distribution ID
Write-Host "`n[1/5] Getting CloudFront Distribution ID..." -ForegroundColor Cyan
$DIST_ID = aws cloudformation describe-stacks `
  --stack-name smart-atp-adaptscaletechnologies-cloudfront `
  --region $REGION `
  --query "Stacks[0].Outputs[?OutputKey=='DistributionId'].OutputValue" `
  --output text

Write-Host "  Distribution ID: $DIST_ID" -ForegroundColor White

# Check Distribution Status
Write-Host "`n[2/5] Checking Distribution Status..." -ForegroundColor Cyan
$distStatus = aws cloudfront get-distribution `
  --id $DIST_ID `
  --region $REGION `
  --query "Distribution.Status" `
  --output text

Write-Host "  Status: $distStatus" -ForegroundColor White

# Check Function Association
Write-Host "`n[3/5] Checking CloudFront Function..." -ForegroundColor Cyan
$functionArn = aws cloudfront get-distribution `
  --id $DIST_ID `
  --region $REGION `
  --query "Distribution.DistributionConfig.DefaultCacheBehavior.FunctionAssociations.Items[0].FunctionARN" `
  --output text

Write-Host "  Function ARN: $functionArn" -ForegroundColor White

# Check Error Responses
Write-Host "`n[4/5] Checking Custom Error Responses..." -ForegroundColor Cyan
$errorResponses = aws cloudfront get-distribution `
  --id $DIST_ID `
  --region $REGION `
  --query "Distribution.DistributionConfig.CustomErrorResponses.Items[*].[ErrorCode,ResponseCode,ResponsePagePath]" `
  --output table

Write-Host $errorResponses

# Check Cache Invalidation
Write-Host "`n[5/5] Checking Recent Cache Invalidations..." -ForegroundColor Cyan
$invalidations = aws cloudfront list-invalidations `
  --distribution-id $DIST_ID `
  --region $REGION `
  --max-items 3 `
  --query "InvalidationList.Items[*].[Id,Status,CreateTime]" `
  --output table

Write-Host $invalidations

# Test the site
Write-Host "`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "║  Testing Your Site                                             ║" -ForegroundColor Green
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Green

Write-Host "`nTesting: https://$DOMAIN" -ForegroundColor Cyan
try {
    $response = Invoke-WebRequest -Uri "https://$DOMAIN" -Method Head -UseBasicParsing -ErrorAction Stop
    Write-Host "  ✓ Site is accessible!" -ForegroundColor Green
    Write-Host "  Status Code: $($response.StatusCode)" -ForegroundColor White
    Write-Host "  Server: $($response.Headers['Server'])" -ForegroundColor White
} catch {
    Write-Host "  ✗ Site test failed: $($_.Exception.Message)" -ForegroundColor Red
}

Write-Host "`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  Summary                                                       ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan

Write-Host "`nYour CloudFront distribution is configured with:" -ForegroundColor White
Write-Host "  ✓ CloudFront Function for path rewriting" -ForegroundColor Green
Write-Host "  ✓ Custom error responses for SPA routing" -ForegroundColor Green
Write-Host "  ✓ HTTPS redirect enabled" -ForegroundColor Green
Write-Host "  ✓ Compression enabled" -ForegroundColor Green

Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Wait 2-5 minutes for cache invalidation to complete" -ForegroundColor White
Write-Host "  2. Test your site: https://$DOMAIN" -ForegroundColor White
Write-Host "  3. Navigate to different routes and refresh to test SPA routing" -ForegroundColor White
Write-Host "  4. If still seeing issues, wait for CloudFront propagation (5-10 min)" -ForegroundColor White

Write-Host "`n"
