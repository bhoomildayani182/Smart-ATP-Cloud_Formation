# Deploy Certificate with DNS Propagation Check
# This script waits for nameserver propagation before deploying the certificate

$ErrorActionPreference = "Stop"
$env:AWS_PAGER = ""

Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "ACM Certificate Deployment" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan

# ============================================================================
# Step 1: Get Hosted Zone Details
# ============================================================================
Write-Host "`n[1/3] Getting hosted zone details..." -ForegroundColor Blue

$hostedZoneId = aws cloudformation describe-stacks `
  --stack-name smart-atp-adaptscaletechnologies-dns `
  --region us-east-1 `
  --query "Stacks[0].Outputs[?OutputKey=='HostedZoneId'].OutputValue" `
  --output text

if (-not $hostedZoneId) {
    Write-Host "❌ DNS stack not found. Please deploy DNS stack first." -ForegroundColor Red
    exit 1
}

Write-Host "Hosted Zone ID: $hostedZoneId" -ForegroundColor Yellow

# Get nameservers
$nameservers = aws route53 get-hosted-zone --id $hostedZoneId --query "DelegationSet.NameServers" --output json | ConvertFrom-Json
Write-Host "Nameservers:" -ForegroundColor Yellow
$nameservers | ForEach-Object { Write-Host "  - $_" -ForegroundColor Cyan }

# ============================================================================
# Step 2: Check DNS Propagation
# ============================================================================
Write-Host "`n[2/3] Checking DNS propagation..." -ForegroundColor Blue

$maxAttempts = 10
$attempt = 0
$propagated = $false

while ($attempt -lt $maxAttempts -and -not $propagated) {
    $attempt++
    Write-Host "  Attempt $attempt/$maxAttempts..." -ForegroundColor Yellow
    
    try {
        # Query NS records for the domain
        $result = nslookup -type=NS adaptscaletechnologies.com 2>&1 | Out-String
        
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
# Step 3: Deploy Certificate
# ============================================================================
Write-Host "`n[3/3] Deploying ACM certificate..." -ForegroundColor Blue

# Check if stack already exists
$existingStack = aws cloudformation describe-stacks --stack-name smart-atp-adaptscaletechnologies-acm --region us-east-1 2>&1

if ($LASTEXITCODE -eq 0) {
    Write-Host "  ACM stack already exists. Deleting first..." -ForegroundColor Yellow
    aws cloudformation delete-stack --stack-name smart-atp-adaptscaletechnologies-acm --region us-east-1
    Start-Sleep -Seconds 30
}

# Deploy certificate
Write-Host "  Creating certificate stack..." -ForegroundColor Yellow
aws cloudformation create-stack `
  --stack-name smart-atp-adaptscaletechnologies-acm `
  --template-body file://02-dns-acm/acm-certificate.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=adaptscaletechnologies.com ParameterKey=HostedZoneId,ParameterValue=$hostedZoneId `
  --region us-east-1

Write-Host "`n⏳ Certificate stack created. Monitoring validation..." -ForegroundColor Yellow
Write-Host "This may take 5-30 minutes. Press Ctrl+C to stop monitoring." -ForegroundColor Gray

# Monitor certificate status
$maxWait = 30  # 30 minutes max
$waited = 0

while ($waited -lt $maxWait) {
    Start-Sleep -Seconds 60
    $waited++
    
    # Check stack status
    $stackStatus = aws cloudformation describe-stacks `
      --stack-name smart-atp-adaptscaletechnologies-acm `
      --region us-east-1 `
      --query "Stacks[0].StackStatus" `
      --output text 2>&1
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "❌ Stack not found or deleted" -ForegroundColor Red
        break
    }
    
    Write-Host "  [$waited min] Stack: $stackStatus" -ForegroundColor Gray
    
    if ($stackStatus -eq 'CREATE_COMPLETE') {
        Write-Host "`n✅ Certificate deployed successfully!" -ForegroundColor Green
        
        # Get certificate details
        $certArn = aws acm list-certificates --region us-east-1 --query "CertificateSummaryList[?contains(DomainName,'adaptscaletechnologies')].CertificateArn" --output text
        if ($certArn) {
            $certStatus = aws acm describe-certificate --certificate-arn $certArn --region us-east-1 --query "Certificate.Status" --output text
            Write-Host "Certificate Status: $certStatus" -ForegroundColor $(if ($certStatus -eq 'ISSUED') { 'Green' } else { 'Yellow' })
        }
        break
    } elseif ($stackStatus -like '*ROLLBACK*' -or $stackStatus -like '*FAILED*') {
        Write-Host "`n❌ Stack deployment failed" -ForegroundColor Red
        Write-Host "Checking failure reason..." -ForegroundColor Yellow
        
        aws cloudformation describe-stack-events `
          --stack-name smart-atp-adaptscaletechnologies-acm `
          --region us-east-1 `
          --query "StackEvents[?ResourceStatus=='CREATE_FAILED'].{Resource:LogicalResourceId,Reason:ResourceStatusReason}" `
          --output table
        break
    }
}

if ($waited -ge $maxWait) {
    Write-Host "`n⏳ Monitoring timed out after $maxWait minutes" -ForegroundColor Yellow
    Write-Host "Certificate may still be validating. Check AWS Console for status." -ForegroundColor Gray
}

Write-Host "`n=========================================" -ForegroundColor Cyan
