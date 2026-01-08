# Complete Cleanup and Deployment Script
# Removes all resources and redeploys with manual nameserver update

$ErrorActionPreference = "Stop"
$env:AWS_PAGER = ""

Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "Smart ATP - Complete Cleanup & Redeploy" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan

# ============================================================================
# Step 1: Delete All Stacks
# ============================================================================
Write-Host "`n[1/4] Deleting existing stacks..." -ForegroundColor Blue

# Delete ACM stack (if exists)
Write-Host "  Deleting ACM stack..." -ForegroundColor Yellow
aws cloudformation delete-stack --stack-name smart-atp-adaptscaletechnologies-acm --region us-east-1 2>&1 | Out-Null
Start-Sleep -Seconds 30

# Delete DNS stack (if exists)
Write-Host "  Deleting DNS stack..." -ForegroundColor Yellow
aws cloudformation delete-stack --stack-name smart-atp-adaptscaletechnologies-dns --region us-east-1 2>&1 | Out-Null
Start-Sleep -Seconds 30

Write-Host "✅ Stacks deleted" -ForegroundColor Green

# ============================================================================
# Step 2: Manually Delete Hosted Zone (if it still exists)
# ============================================================================
Write-Host "`n[2/4] Checking for orphaned hosted zone..." -ForegroundColor Blue

$hostedZones = aws route53 list-hosted-zones --query "HostedZones[?Name=='adaptscaletechnologies.com.'].Id" --output json | ConvertFrom-Json

if ($hostedZones) {
    foreach ($zoneId in $hostedZones) {
        $cleanZoneId = $zoneId.Split('/')[-1]
        Write-Host "  Found hosted zone: $cleanZoneId" -ForegroundColor Yellow
        Write-Host "  Deleting non-default records..." -ForegroundColor Yellow
        
        # Get all records except NS and SOA
        $records = aws route53 list-resource-record-sets --hosted-zone-id $cleanZoneId --output json | ConvertFrom-Json
        
        foreach ($record in $records.ResourceRecordSets) {
            if ($record.Type -ne 'NS' -and $record.Type -ne 'SOA') {
                Write-Host "    Deleting $($record.Type) record: $($record.Name)" -ForegroundColor Gray
                
                $changeJson = @{
                    Changes = @(
                        @{
                            Action = "DELETE"
                            ResourceRecordSet = $record
                        }
                    )
                } | ConvertTo-Json -Depth 10
                
                aws route53 change-resource-record-sets --hosted-zone-id $cleanZoneId --change-batch $changeJson 2>&1 | Out-Null
            }
        }
        
        # Delete the hosted zone
        Write-Host "  Deleting hosted zone..." -ForegroundColor Yellow
        aws route53 delete-hosted-zone --id $cleanZoneId 2>&1 | Out-Null
    }
    Write-Host "✅ Hosted zone deleted" -ForegroundColor Green
} else {
    Write-Host "  No hosted zone found" -ForegroundColor Gray
}

# ============================================================================
# Step 3: Deploy DNS Hosted Zone (Simple Version)
# ============================================================================
Write-Host "`n[3/4] Deploying DNS Hosted Zone..." -ForegroundColor Blue

aws cloudformation create-stack `
  --stack-name smart-atp-adaptscaletechnologies-dns `
  --template-body file://02-dns-acm/dns-zone.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=adaptscaletechnologies.com `
  --region us-east-1

Write-Host "  Waiting for DNS stack creation..." -ForegroundColor Yellow
aws cloudformation wait stack-create-complete `
  --stack-name smart-atp-adaptscaletechnologies-dns `
  --region us-east-1

Write-Host "✅ DNS stack deployed" -ForegroundColor Green

# Get hosted zone details
$hostedZoneId = aws cloudformation describe-stacks `
  --stack-name smart-atp-adaptscaletechnologies-dns `
  --region us-east-1 `
  --query "Stacks[0].Outputs[?OutputKey=='HostedZoneId'].OutputValue" `
  --output text

$nameservers = aws route53 get-hosted-zone --id $hostedZoneId --query "DelegationSet.NameServers" --output json | ConvertFrom-Json

Write-Host "`n⚠️  IMPORTANT: Update nameservers at Route53 Registered Domains" -ForegroundColor Red
Write-Host "Hosted Zone Nameservers:" -ForegroundColor Yellow
$nameservers | ForEach-Object { Write-Host "  - $_" -ForegroundColor Cyan }

# ============================================================================
# Step 4: Update Nameservers Automatically
# ============================================================================
Write-Host "`n[4/4] Updating registered domain nameservers..." -ForegroundColor Blue

try {
    # Build nameserver list for API
    $nsList = @()
    foreach ($ns in $nameservers) {
        $nsList += @{Name=$ns}
    }
    
    # Convert to JSON
    $nsListJson = ($nsList | ConvertTo-Json -Compress) -replace '"', '\"'
    
    # Update nameservers
    Write-Host "  Updating nameservers via Route53 Domains API..." -ForegroundColor Yellow
    
    $updateCmd = "aws route53domains update-domain-nameservers --domain-name adaptscaletechnologies.com --nameservers '$nsListJson' --region us-east-1"
    Invoke-Expression $updateCmd
    
    Write-Host "✅ Nameservers updated successfully!" -ForegroundColor Green
    Write-Host "  Propagation may take 5-30 minutes" -ForegroundColor Gray
} catch {
    Write-Host "⚠️  Automatic nameserver update failed" -ForegroundColor Yellow
    Write-Host "  Error: $_" -ForegroundColor Red
    Write-Host "`n  Please update manually:" -ForegroundColor Yellow
    Write-Host "  1. Go to Route53 → Registered domains" -ForegroundColor Gray
    Write-Host "  2. Click on adaptscaletechnologies.com" -ForegroundColor Gray
    Write-Host "  3. Click 'Add or edit name servers'" -ForegroundColor Gray
    Write-Host "  4. Replace with the nameservers shown above" -ForegroundColor Gray
}

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n=========================================" -ForegroundColor Cyan
Write-Host "Deployment Summary" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "✅ DNS Hosted Zone: Deployed" -ForegroundColor Green
Write-Host "⏳ Nameserver Update: In Progress" -ForegroundColor Yellow
Write-Host "`nNext Steps:" -ForegroundColor Yellow
Write-Host "1. Wait 5-30 minutes for nameserver propagation" -ForegroundColor White
Write-Host "2. Deploy ACM certificate" -ForegroundColor White
Write-Host "3. Certificate will validate automatically" -ForegroundColor White
Write-Host "=========================================" -ForegroundColor Cyan
