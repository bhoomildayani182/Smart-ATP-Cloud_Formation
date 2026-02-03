# ============================================================================
# DNS Configuration Script - Create A Record for CloudFront
# ============================================================================

$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "DNS Configuration - CloudFront A Record" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

# Get CloudFront Distribution Domain
Write-Host "`n[1/4] Getting CloudFront distribution..." -ForegroundColor Cyan

$DIST_DOMAIN = aws cloudformation describe-stacks `
  --stack-name "smart-atp-$CLIENT_NAME-cloudfront" `
  --region $REGION `
  --query "Stacks[0].Outputs[?OutputKey=='DistributionDomainName'].OutputValue" `
  --output text

if ([string]::IsNullOrEmpty($DIST_DOMAIN)) {
    Write-Host "ERROR: CloudFront distribution not found!" -ForegroundColor Red
    exit 1
}

Write-Host "  CloudFront Domain: $DIST_DOMAIN" -ForegroundColor Green

# Get Route53 Hosted Zone ID
Write-Host "`n[2/4] Getting Route53 hosted zone..." -ForegroundColor Cyan

$HOSTED_ZONE_ID = aws route53 list-hosted-zones `
  --query "HostedZones[?Name=='$DOMAIN_NAME.'].Id" `
  --output text

if ([string]::IsNullOrEmpty($HOSTED_ZONE_ID)) {
    Write-Host "ERROR: Hosted zone not found!" -ForegroundColor Red
    exit 1
}

$HOSTED_ZONE_ID = $HOSTED_ZONE_ID.Replace('/hostedzone/', '')
Write-Host "  Hosted Zone ID: $HOSTED_ZONE_ID" -ForegroundColor Green

# Create DNS Change Batch JSON file
Write-Host "`n[3/4] Creating DNS change batch..." -ForegroundColor Cyan

# NOTE: Z2FDTNDATAQYW2 is the CONSTANT CloudFront hosted zone ID used by ALL CloudFront distributions globally
# This is different from your domain's Route53 hosted zone ID (which is fetched dynamically above)
# See: https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/aws-properties-route53-aliastarget.html

# Use simple string replacement to create valid JSON
$jsonContent = '{
  "Changes": [
    {
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "DOMAIN_PLACEHOLDER",
        "Type": "A",
        "AliasTarget": {
          "HostedZoneId": "Z2FDTNDATAQYW2",
          "DNSName": "CLOUDFRONT_PLACEHOLDER",
          "EvaluateTargetHealth": false
        }
      }
    }
  ]
}'

# Replace placeholders with dynamic values
$jsonContent = $jsonContent.Replace('DOMAIN_PLACEHOLDER', $DOMAIN_NAME)
$jsonContent = $jsonContent.Replace('CLOUDFRONT_PLACEHOLDER', $DIST_DOMAIN)

# Write to file with UTF-8 encoding (no BOM)
[System.IO.File]::WriteAllText("$PWD\dns-change-batch.json", $jsonContent, [System.Text.UTF8Encoding]::new($false))

Write-Host "  Change batch created" -ForegroundColor Green

# Apply DNS Change
Write-Host "`n[4/4] Creating DNS A record..." -ForegroundColor Cyan
Write-Host "  Domain: $DOMAIN_NAME" -ForegroundColor White
Write-Host "  Target: $DIST_DOMAIN" -ForegroundColor White

try {
    $result = aws route53 change-resource-record-sets `
      --hosted-zone-id $HOSTED_ZONE_ID `
      --change-batch file://dns-change-batch.json `
      2>&1
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "`n========================================" -ForegroundColor Green
        Write-Host "SUCCESS! DNS A Record Created" -ForegroundColor Green
        Write-Host "========================================" -ForegroundColor Green
        
        Write-Host "`nDNS Record:" -ForegroundColor Cyan
        Write-Host "  Domain: $DOMAIN_NAME" -ForegroundColor White
        Write-Host "  Type: A (Alias)" -ForegroundColor White
        Write-Host "  Target: $DIST_DOMAIN" -ForegroundColor White
        
        Write-Host "`nVerifying..." -ForegroundColor Cyan
        Start-Sleep -Seconds 2
        
        $dnsCheck = aws route53 list-resource-record-sets `
          --hosted-zone-id $HOSTED_ZONE_ID `
          --query "ResourceRecordSets[?Name=='$DOMAIN_NAME.' && Type=='A']" `
          --output json | ConvertFrom-Json
        
        if ($dnsCheck.Count -gt 0) {
            Write-Host "  DNS A record verified!" -ForegroundColor Green
        }
        
        Write-Host "`nNext Steps:" -ForegroundColor Cyan
        Write-Host "  1. Wait 1-2 minutes for DNS propagation" -ForegroundColor White
        Write-Host "  2. Test: https://$DOMAIN_NAME" -ForegroundColor White
        
    } else {
        Write-Host "`nERROR: Failed to create DNS record" -ForegroundColor Red
        Write-Host $result -ForegroundColor Red
        exit 1
    }
}
finally {
    # Cleanup
    Remove-Item "dns-change-batch.json" -ErrorAction SilentlyContinue
}

Write-Host "`n"
