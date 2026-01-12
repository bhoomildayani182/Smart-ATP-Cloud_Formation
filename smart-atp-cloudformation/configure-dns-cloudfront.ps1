# ============================================================================
# DNS Configuration Script - Create A Record for CloudFront
# ============================================================================
# Automatically creates Route53 A record pointing domain to CloudFront
# Works for any client - fully dynamic
# ============================================================================

# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

Write-Host "`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  DNS Configuration - Create CloudFront A Record                ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan

Write-Host "`nClient: $CLIENT_NAME" -ForegroundColor White
Write-Host "Domain: $DOMAIN_NAME" -ForegroundColor White

# ============================================================================
# Step 1: Get CloudFront Distribution Domain
# ============================================================================
Write-Host "`n[1/5] Getting CloudFront distribution domain..." -ForegroundColor Cyan

$DIST_DOMAIN = aws cloudformation describe-stacks `
  --stack-name "smart-atp-$CLIENT_NAME-cloudfront" `
  --region $REGION `
  --query "Stacks[0].Outputs[?OutputKey=='DistributionDomainName'].OutputValue" `
  --output text 2>$null

if ([string]::IsNullOrEmpty($DIST_DOMAIN)) {
    Write-Host "ERROR: CloudFront distribution not found!" -ForegroundColor Red
    Write-Host "Please deploy Module 05 (CloudFront) first" -ForegroundColor Yellow
    exit 1
}

Write-Host "  CloudFront Domain: $DIST_DOMAIN" -ForegroundColor Green

# ============================================================================
# Step 2: Get Route53 Hosted Zone ID
# ============================================================================
Write-Host "`n[2/5] Getting Route53 hosted zone..." -ForegroundColor Cyan

$HOSTED_ZONE_ID = aws route53 list-hosted-zones `
  --query "HostedZones[?Name=='$DOMAIN_NAME.'].Id" `
  --output text 2>$null

if ([string]::IsNullOrEmpty($HOSTED_ZONE_ID)) {
    Write-Host "ERROR: Hosted zone not found for $DOMAIN_NAME" -ForegroundColor Red
    Write-Host "Please deploy Module 02 (DNS) first" -ForegroundColor Yellow
    exit 1
}

# Remove /hostedzone/ prefix
$HOSTED_ZONE_ID = $HOSTED_ZONE_ID.Replace('/hostedzone/', '')

Write-Host "  Hosted Zone ID: $HOSTED_ZONE_ID" -ForegroundColor Green

# ============================================================================
# Step 3: Generate DNS Change Batch JSON
# ============================================================================
Write-Host "`n[3/5] Generating DNS change batch..." -ForegroundColor Cyan

$changeBatch = @{
    Changes = @(
        @{
            Action = "UPSERT"
            ResourceRecordSet = @{
                Name = $DOMAIN_NAME
                Type = "A"
                AliasTarget = @{
                    HostedZoneId = "Z2FDTNDATAQYW2"  # CloudFront hosted zone ID (constant)
                    DNSName = $DIST_DOMAIN
                    EvaluateTargetHealth = $false
                }
            }
        }
    )
}

$changeBatchJson = $changeBatch | ConvertTo-Json -Depth 10
$changeBatchJson | Out-File -FilePath "dns-change-batch-$CLIENT_NAME.json" -Encoding utf8

Write-Host "  Generated: dns-change-batch-$CLIENT_NAME.json" -ForegroundColor Green

# ============================================================================
# Step 4: Create/Update DNS Record
# ============================================================================
Write-Host "`n[4/5] Creating DNS A record..." -ForegroundColor Cyan
Write-Host "  Domain: $DOMAIN_NAME" -ForegroundColor White
Write-Host "  Target: $DIST_DOMAIN" -ForegroundColor White

$result = aws route53 change-resource-record-sets `
  --hosted-zone-id $HOSTED_ZONE_ID `
  --change-batch "file://dns-change-batch-$CLIENT_NAME.json" `
  --output json 2>&1

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Failed to create DNS record" -ForegroundColor Red
    Write-Host $result -ForegroundColor Red
    exit 1
}

$changeInfo = $result | ConvertFrom-Json
$changeId = $changeInfo.ChangeInfo.Id

Write-Host "  ✓ DNS record created/updated successfully" -ForegroundColor Green
Write-Host "  Change ID: $changeId" -ForegroundColor White

# ============================================================================
# Step 5: Verify DNS Record
# ============================================================================
Write-Host "`n[5/5] Verifying DNS record..." -ForegroundColor Cyan

Start-Sleep -Seconds 2

$dnsRecord = aws route53 list-resource-record-sets `
  --hosted-zone-id $HOSTED_ZONE_ID `
  --query "ResourceRecordSets[?Name=='$DOMAIN_NAME.' && Type=='A']" `
  --output json | ConvertFrom-Json

if ($dnsRecord.Count -gt 0) {
    Write-Host "  ✓ DNS A record verified" -ForegroundColor Green
    Write-Host "  Target: $($dnsRecord[0].AliasTarget.DNSName)" -ForegroundColor White
} else {
    Write-Host "  ⚠ DNS record not found (may take a moment to appear)" -ForegroundColor Yellow
}

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "║  DNS Configuration Complete!                                   ║" -ForegroundColor Green
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Green

Write-Host "`nDNS Record Created:" -ForegroundColor Cyan
Write-Host "  Domain: $DOMAIN_NAME" -ForegroundColor White
Write-Host "  Type: A (Alias)" -ForegroundColor White
Write-Host "  Target: $DIST_DOMAIN" -ForegroundColor White

Write-Host "`nDNS Propagation:" -ForegroundColor Cyan
Write-Host "  Route53: Immediate (within seconds)" -ForegroundColor White
Write-Host "  Global DNS: 1-5 minutes" -ForegroundColor White

Write-Host "`nTesting:" -ForegroundColor Cyan
Write-Host "  Wait 1-2 minutes, then visit: https://$DOMAIN_NAME" -ForegroundColor White

Write-Host "`nTo test now:" -ForegroundColor Cyan
Write-Host "  curl https://$DOMAIN_NAME -I" -ForegroundColor White

Write-Host "`n"

# Cleanup
Remove-Item "dns-change-batch-$CLIENT_NAME.json" -ErrorAction SilentlyContinue
