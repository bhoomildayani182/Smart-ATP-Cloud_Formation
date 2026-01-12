# ============================================================================
# Module 02: ACM Certificate Deployment (Simplified)
# ============================================================================
# Assumes Route53 hosted zone already exists
# Creates ACM certificate and validation CNAME records
# ============================================================================

# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

Write-Host "`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  Module 02: ACM Certificate Deployment                        ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan

Write-Host "`nClient: $CLIENT_NAME" -ForegroundColor White
Write-Host "Domain: $DOMAIN_NAME" -ForegroundColor White

# ============================================================================
# Step 1: Get Hosted Zone ID
# ============================================================================
Write-Host "`n[1/5] Getting Route53 hosted zone ID..." -ForegroundColor Cyan

$hostedZoneId = aws route53 list-hosted-zones `
  --query "HostedZones[?Name=='$DOMAIN_NAME.'].Id" `
  --output text 2>$null

  if ([string]::IsNullOrEmpty($hostedZoneId)) {
    Write-Host "ERROR: Hosted zone not found for $DOMAIN_NAME" -ForegroundColor Red
    Write-Host "Please create the hosted zone first in Route53" -ForegroundColor Yellow
    exit 1
}

# Remove /hostedzone/ prefix
$hostedZoneId = $hostedZoneId.Replace('/hostedzone/', '')

Write-Host "  ✓ Hosted Zone ID: $hostedZoneId" -ForegroundColor Green

# ============================================================================
# Step 2: Check DNS Propagation
# ============================================================================
Write-Host "`n[2/5] Checking DNS propagation..." -ForegroundColor Blue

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
# Step 3: Check if Certificate Stack Already Exists
# ============================================================================
Write-Host "`n[3/5] Checking existing certificate stack..." -ForegroundColor Cyan

$stackName = "smart-atp-$CLIENT_NAME-certificate"
$stackExists = aws cloudformation describe-stacks --stack-name $stackName --region $REGION 2>$null

if ($stackExists) {
    Write-Host "  Stack already exists: $stackName" -ForegroundColor Yellow
    Write-Host "  Do you want to delete and recreate? (Y/N): " -ForegroundColor Yellow -NoNewline
    $response = Read-Host
    
    if ($response -eq 'Y' -or $response -eq 'y') {
        Write-Host "  Deleting existing stack..." -ForegroundColor Yellow
        aws cloudformation delete-stack --stack-name $stackName --region $REGION
        
        Write-Host "  Waiting for deletion..." -ForegroundColor Yellow
        aws cloudformation wait stack-delete-complete --stack-name $stackName --region $REGION
        
        Write-Host "  ✓ Stack deleted" -ForegroundColor Green
    } else {
        Write-Host "  Keeping existing stack. Exiting..." -ForegroundColor Yellow
        exit 0
    }
}

# ============================================================================
# Step 4: Deploy ACM Certificate (after DNS propagation)
# ============================================================================
Write-Host "`n[4/5] Deploying ACM certificate..." -ForegroundColor Blue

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
  --stack-name $stackName `
  --region $REGION `
  --query "Stacks[0].Outputs[?OutputKey=='CertificateArn'].OutputValue" `
  --output text 2>$null

if ([string]::IsNullOrEmpty($certArn)) {
    Write-Host "  Waiting for certificate resource..." -ForegroundColor Yellow
    Start-Sleep -Seconds 20
    
    $certArn = aws cloudformation describe-stacks `
      --stack-name $stackName `
      --region $REGION `
      --query "Stacks[0].Outputs[?OutputKey=='CertificateArn'].OutputValue" `
      --output text 2>$null
}

Write-Host "  Certificate ARN: $certArn" -ForegroundColor White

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

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "║  Module 02 Deployment Complete!                               ║" -ForegroundColor Green
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Green

Write-Host "`nCertificate Details:" -ForegroundColor Cyan
Write-Host "  ARN: $certArn" -ForegroundColor White
Write-Host "  Domain: $DOMAIN_NAME" -ForegroundColor White
Write-Host "  Hosted Zone: $hostedZoneId" -ForegroundColor White

Write-Host "`nValidation Status:" -ForegroundColor Cyan
Write-Host "  Check status with:" -ForegroundColor White
Write-Host "    aws acm describe-certificate --certificate-arn $certArn --region $REGION --query `"Certificate.Status`" --output text" -ForegroundColor Gray

Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Wait for certificate validation (5-30 minutes)" -ForegroundColor White
Write-Host "  2. Monitor with: .\monitor-certificate.ps1" -ForegroundColor White
Write-Host "  3. Once ISSUED, deploy Module 03 (ECR)" -ForegroundColor White

Write-Host "`n"
