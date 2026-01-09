
# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

# ============================================================================
# Step 1: Deploy DNS Hosted Zone
# ============================================================================
aws cloudformation create-stack `
  --stack-name "smart-atp-$CLIENT_NAME-dns" `
  --template-body file://02-dns-acm/dns-zone.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=$DOMAIN_NAME `
  --region $REGION

Write-Host "  Waiting for DNS stack creation..." -ForegroundColor Yellow
# Wait for completion
aws cloudformation wait stack-create-complete `
  --stack-name "smart-atp-$CLIENT_NAME-dns" `
  --region $REGION

Write-Host "✅ DNS stack deployed" -ForegroundColor Green

# Get hosted zone details
$hostedZoneId = aws cloudformation describe-stacks `
  --stack-name "smart-atp-$CLIENT_NAME-dns" `
  --region $REGION `
  --query "Stacks[0].Outputs[?OutputKey=='HostedZoneId'].OutputValue" `
  --output text

$nameservers = aws route53 get-hosted-zone --id $hostedZoneId --query "DelegationSet.NameServers" --output json | ConvertFrom-Json

Write-Host "`nNameservers for ${DOMAIN_NAME}:" -ForegroundColor Yellow
$nameservers | ForEach-Object { Write-Host "  $_" -ForegroundColor Cyan }

Write-Host "`nUpdate these nameservers in your domain registrar" -ForegroundColor Yellow
Write-Host "Wait 5-30 minutes for DNS propagation" -ForegroundColor Yellow

# ============================================================================
# Step 2: Deploy ACM Certificate (after DNS propagation)
# ============================================================================
Write-Host "`n[2/4] Updating registered domain nameservers..." -ForegroundColor Blue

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
    
    $updateCmd = "aws route53domains update-domain-nameservers --domain-name $DOMAIN_NAME --nameservers '$nsListJson' --region $REGION"
    Invoke-Expression $updateCmd
    
    Write-Host "✅ Nameservers updated successfully!" -ForegroundColor Green
    Write-Host "  Propagation may take 5-30 minutes" -ForegroundColor Gray
} catch {
    Write-Host "⚠️  Automatic nameserver update failed" -ForegroundColor Yellow
    Write-Host "  Error: $_" -ForegroundColor Red
    Write-Host "`n  Please update manually:" -ForegroundColor Yellow
    Write-Host "  1. Go to Route53 → Registered domains" -ForegroundColor Gray
    Write-Host "  2. Click on ${DOMAIN_NAME}" -ForegroundColor Gray
    Write-Host "  3. Click 'Add or edit name servers'" -ForegroundColor Gray
    Write-Host "  4. Replace with the nameservers shown above" -ForegroundColor Gray
}

# ============================================================================
# Step 3: Check DNS Propagation
# ============================================================================
Write-Host "`n[3/4] Checking DNS propagation..." -ForegroundColor Blue

$maxAttempts = 10
$attempt = 0
$propagated = $false

while ($attempt -lt $maxAttempts -and -not $propagated) {
    $attempt++
    Write-Host "  Attempt $attempt/$maxAttempts..." -ForegroundColor Yellow
    
    try {
        # Query NS records for the domain
        $result = nslookup -type=NS $DOMAIN_NAME 2>&1 | Out-String
        
        # Check if any of the Route53 nameservers appear in the result
        $foundNS = $false
        foreach ($ns in $nameservers) {
            if ($result -like "*$ns*") {
                $foundNS = $true
                break
            }
        }
        
        if ($foundNS) {
            Write-Host "✅ DNS propagation detected!" -ForegroundColor Green
            $propagated = $true
        } else {
            Write-Host "  Nameservers not yet propagated. Waiting 30 seconds..." -ForegroundColor Gray
            Start-Sleep -Seconds 30
        }
    } catch {
        Write-Host "  DNS query failed. Waiting 30 seconds..." -ForegroundColor Gray
        Start-Sleep -Seconds 30
    }
}

if (-not $propagated) {
    Write-Host "`n⚠️  DNS propagation not detected after $maxAttempts attempts" -ForegroundColor Yellow
    Write-Host "Proceeding anyway - certificate may take longer to validate" -ForegroundColor Gray
}

# ============================================================================
# Step 4: Deploy ACM Certificate (after DNS propagation)
# ============================================================================
Write-Host "`n[4/4] Deploying ACM certificate..." -ForegroundColor Blue

Write-Host "`nDeploying ACM Certificate..." -ForegroundColor Cyan
Write-Host "Make sure DNS nameservers are updated first!" -ForegroundColor Yellow

aws cloudformation create-stack `
  --stack-name "smart-atp-$CLIENT_NAME-certificate" `
  --template-body file://02-dns-acm/acm-certificate.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=$DOMAIN_NAME ParameterKey=HostedZoneId,ParameterValue=$hostedZoneId `
  --region $REGION
  
Write-Host "`n⏳ Certificate stack created. Monitoring validation..." -ForegroundColor Yellow
Write-Host "This may take 5-30 minutes. Press Ctrl+C to stop monitoring." -ForegroundColor Gray

# Wait for completion (can take 5-30 minutes)
Write-Host "Waiting for certificate validation (5-30 minutes)..." -ForegroundColor Yellow
aws cloudformation wait stack-create-complete `
  --stack-name "smart-atp-$CLIENT_NAME-certificate" `
  --region $REGION

Write-Host "ACM Certificate deployed and validated" -ForegroundColor Green

# Get certificate ARN
$certArn = aws cloudformation describe-stacks `
  --stack-name "smart-atp-$CLIENT_NAME-certificate" `
  --region $REGION `
  --query "Stacks[0].Outputs[?OutputKey=='CertificateArn'].OutputValue" `
  --output text

Write-Host "`nCertificate ARN: $certArn" -ForegroundColor Cyan

# ============================================================================
# Step 5: Create ACM Validation CNAME Records (if needed)
# ============================================================================
Write-Host "`n[5/5] Checking for pending validation domains..." -ForegroundColor Blue

# Get certificate details
$certJson = aws acm describe-certificate --certificate-arn $certArn --region $REGION --output json
$certDetails = $certJson | ConvertFrom-Json

# Get pending validation domains
$pendingDomains = $certDetails.Certificate.DomainValidationOptions | Where-Object { $_.ValidationStatus -eq 'PENDING_VALIDATION' }

if ($pendingDomains -and $pendingDomains.Count -gt 0) {
    Write-Host "Found $($pendingDomains.Count) domain(s) requiring manual validation" -ForegroundColor Yellow
    Write-Host "Creating validation CNAME records in Route53...`n" -ForegroundColor Cyan
    
    $cleanZoneId = $hostedZoneId.Split('/')[-1]
    $successCount = 0
    $failCount = 0
    $recordNumber = 1
    
    foreach ($domain in $pendingDomains) {
        $domainName = $domain.DomainName
        $recordName = $domain.ResourceRecord.Name
        $recordValue = $domain.ResourceRecord.Value
        
        Write-Host "  [$recordNumber/$($pendingDomains.Count)] $domainName" -ForegroundColor White
        Write-Host "    Creating CNAME: $recordName" -ForegroundColor Gray
        
        # Create JSON file for this record
        $jsonContent = @"
{
  "Changes": [
    {
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "$recordName",
        "Type": "CNAME",
        "TTL": 300,
        "ResourceRecords": [
          {
            "Value": "$recordValue"
          }
        ]
      }
    }
  ]
}
"@
        
        $tempFile = "validation-record-$recordNumber.json"
        $jsonContent | Out-File -FilePath $tempFile -Encoding ASCII -NoNewline
        
        # Execute the command
        $result = aws route53 change-resource-record-sets --hosted-zone-id $cleanZoneId --change-batch file://$tempFile 2>&1
        
        if ($LASTEXITCODE -eq 0) {
            Write-Host "    SUCCESS" -ForegroundColor Green
            $successCount++
        } else {
            Write-Host "    FAILED: $result" -ForegroundColor Red
            $failCount++
        }
        
        # Cleanup temp file
        Remove-Item $tempFile -ErrorAction SilentlyContinue
        $recordNumber++
    }
    
    Write-Host "`n  Created $successCount/$($pendingDomains.Count) validation records" -ForegroundColor $(if ($successCount -eq $pendingDomains.Count) { 'Green' } else { 'Yellow' })
    
    if ($successCount -gt 0) {
        Write-Host "`n  Validation will complete in 5-30 minutes" -ForegroundColor Yellow
        Write-Host "  Monitor status with:" -ForegroundColor Cyan
        Write-Host "    aws acm describe-certificate --certificate-arn $certArn --region $REGION --query `"Certificate.Status`" --output text" -ForegroundColor White
    }
} else {
    Write-Host "All domains validated successfully!" -ForegroundColor Green
}

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "Module 02 Deployment Complete" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Wait for certificate validation (if pending)" -ForegroundColor White
Write-Host "  2. Deploy Module 03 (ECR)" -ForegroundColor White
Write-Host "  3. Deploy Module 04 (S3)" -ForegroundColor White
Write-Host "  4. Deploy Module 05 (CloudFront)" -ForegroundColor White

