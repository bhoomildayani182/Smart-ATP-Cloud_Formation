# ============================================================================
# Verification and Fix Script for S3 + CloudFront + DNS
# ============================================================================
# This script will:
# 1. Check S3 bucket policy
# 2. Check DNS A record
# 3. Fix any issues found
# 4. Test website access
# ============================================================================

# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

Write-Host "`n========================================" -ForegroundColor Blue
Write-Host "S3 + CloudFront + DNS Verification" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

Write-Host "`nClient: $CLIENT_NAME" -ForegroundColor White
Write-Host "Domain: $DOMAIN_NAME" -ForegroundColor White
Write-Host "Region: $REGION" -ForegroundColor White

$issuesFound = @()
$fixesApplied = @()

# ============================================================================
# Step 1: Check S3 Bucket Exists
# ============================================================================
Write-Host "`n[1/6] Checking S3 bucket..." -ForegroundColor Cyan

$bucketExists = aws s3api head-bucket --bucket $DOMAIN_NAME --region $REGION 2>$null
if ($LASTEXITCODE -eq 0) {
    Write-Host "  SUCCESS: S3 bucket exists: $DOMAIN_NAME" -ForegroundColor Green
} else {
    Write-Host "  ERROR: S3 bucket not found: $DOMAIN_NAME" -ForegroundColor Red
    Write-Host "  Please deploy Module 04 (S3) first" -ForegroundColor Yellow
    exit 1
}

# ============================================================================
# Step 2: Check S3 Bucket Policy
# ============================================================================
Write-Host "`n[2/6] Checking S3 bucket policy..." -ForegroundColor Cyan

$bucketPolicy = aws s3api get-bucket-policy --bucket $DOMAIN_NAME --region $REGION 2>$null

if ($LASTEXITCODE -eq 0) {
    Write-Host "  SUCCESS: Bucket policy exists" -ForegroundColor Green
    
    # Parse and display policy
    $policyJson = $bucketPolicy | ConvertFrom-Json
    $policy = $policyJson.Policy | ConvertFrom-Json
    
    # Check if CloudFront is allowed
    $cloudFrontAllowed = $false
    foreach ($statement in $policy.Statement) {
        if ($statement.Principal.Service -eq "cloudfront.amazonaws.com") {
            $cloudFrontAllowed = $true
            Write-Host "  SUCCESS: CloudFront access is allowed" -ForegroundColor Green
            break
        }
    }
    
    if (-not $cloudFrontAllowed) {
        Write-Host "  WARNING: CloudFront access not found in policy" -ForegroundColor Yellow
        $issuesFound += "CloudFront access not configured in S3 bucket policy"
    }
} else {
    Write-Host "  WARNING: No bucket policy found" -ForegroundColor Yellow
    $issuesFound += "S3 bucket policy missing"
}

# ============================================================================
# Step 3: Check S3 Public Access Block Settings
# ============================================================================
Write-Host "`n[3/6] Checking S3 public access block settings..." -ForegroundColor Cyan

$publicAccessBlock = aws s3api get-public-access-block --bucket $DOMAIN_NAME --region $REGION 2>$null | ConvertFrom-Json

if ($LASTEXITCODE -eq 0) {
    $config = $publicAccessBlock.PublicAccessBlockConfiguration
    
    Write-Host "  Block Public ACLs: $($config.BlockPublicAcls)" -ForegroundColor White
    Write-Host "  Ignore Public ACLs: $($config.IgnorePublicAcls)" -ForegroundColor White
    Write-Host "  Block Public Policy: $($config.BlockPublicPolicy)" -ForegroundColor White
    Write-Host "  Restrict Public Buckets: $($config.RestrictPublicBuckets)" -ForegroundColor White
    
    if ($config.BlockPublicAcls -and $config.BlockPublicPolicy -and $config.IgnorePublicAcls -and $config.RestrictPublicBuckets) {
        Write-Host "  SUCCESS: Public access is correctly blocked (CloudFront uses OAC)" -ForegroundColor Green
    } else {
        Write-Host "  INFO: Some public access settings are disabled" -ForegroundColor Yellow
        Write-Host "  NOTE: This is OK if CloudFront bucket policy exists" -ForegroundColor Cyan
    }
}

# ============================================================================
# Step 4: Check CloudFront Distribution
# ============================================================================
Write-Host "`n[4/6] Checking CloudFront distribution..." -ForegroundColor Cyan

$stackName = "smart-atp-$CLIENT_NAME-cloudfront"
$cfOutputs = aws cloudformation describe-stacks --stack-name $stackName --region $REGION --query "Stacks[0].Outputs" --output json 2>$null

if ($LASTEXITCODE -eq 0) {
    $outputs = $cfOutputs | ConvertFrom-Json
    
    $distId = ($outputs | Where-Object { $_.OutputKey -eq "DistributionId" }).OutputValue
    $distDomain = ($outputs | Where-Object { $_.OutputKey -eq "DistributionDomainName" }).OutputValue
    
    Write-Host "  SUCCESS: CloudFront distribution found" -ForegroundColor Green
    Write-Host "  Distribution ID: $distId" -ForegroundColor White
    Write-Host "  CloudFront Domain: $distDomain" -ForegroundColor White
    
    # Check distribution status
    $distStatus = aws cloudfront get-distribution --id $distId --query "Distribution.Status" --output text 2>$null
    Write-Host "  Status: $distStatus" -ForegroundColor White
    
    if ($distStatus -eq "Deployed") {
        Write-Host "  SUCCESS: Distribution is deployed and ready" -ForegroundColor Green
    } else {
        Write-Host "  WARNING: Distribution is still deploying" -ForegroundColor Yellow
        $issuesFound += "CloudFront distribution not fully deployed yet"
    }
} else {
    Write-Host "  ERROR: CloudFront distribution not found" -ForegroundColor Red
    Write-Host "  Please deploy Module 05 (CloudFront) first" -ForegroundColor Yellow
    exit 1
}

# ============================================================================
# Step 5: Check DNS A Record
# ============================================================================
Write-Host "`n[5/6] Checking DNS A record..." -ForegroundColor Cyan

# Get hosted zone ID
$hostedZoneId = aws route53 list-hosted-zones --query "HostedZones[?Name=='$DOMAIN_NAME.'].Id" --output text 2>$null
if ([string]::IsNullOrEmpty($hostedZoneId)) {
    Write-Host "  ERROR: Hosted zone not found for $DOMAIN_NAME" -ForegroundColor Red
    exit 1
}

$hostedZoneId = $hostedZoneId.Replace('/hostedzone/', '')
Write-Host "  Hosted Zone ID: $hostedZoneId" -ForegroundColor White

# Check for A record
$aRecord = aws route53 list-resource-record-sets `
  --hosted-zone-id $hostedZoneId `
  --query "ResourceRecordSets[?Name=='$DOMAIN_NAME.' && Type=='A']" `
  --output json 2>$null | ConvertFrom-Json

if ($aRecord.Count -gt 0) {
    Write-Host "  SUCCESS: DNS A record exists" -ForegroundColor Green
    Write-Host "  Target: $($aRecord[0].AliasTarget.DNSName)" -ForegroundColor White
    
    # Verify it points to CloudFront
    if ($aRecord[0].AliasTarget.DNSName -like "*cloudfront.net") {
        Write-Host "  SUCCESS: A record points to CloudFront" -ForegroundColor Green
    } else {
        Write-Host "  WARNING: A record does not point to CloudFront" -ForegroundColor Yellow
        $issuesFound += "DNS A record points to wrong target"
    }
} else {
    Write-Host "  WARNING: DNS A record not found" -ForegroundColor Yellow
    $issuesFound += "DNS A record missing"
}

# ============================================================================
# Step 6: Apply Fixes
# ============================================================================
Write-Host "`n[6/6] Applying fixes..." -ForegroundColor Cyan

if ($issuesFound.Count -eq 0) {
    Write-Host "  SUCCESS: No issues found!" -ForegroundColor Green
} else {
    Write-Host "  Found $($issuesFound.Count) issue(s):" -ForegroundColor Yellow
    foreach ($issue in $issuesFound) {
        Write-Host "    - $issue" -ForegroundColor Yellow
    }
    
    # Fix DNS A record if missing or incorrect
    if ($issuesFound -contains "DNS A record missing" -or $issuesFound -contains "DNS A record points to wrong target") {
        Write-Host "`n  Fixing DNS A record..." -ForegroundColor Cyan
        
        & ".\configure-dns-cloudfront.ps1"
        
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  SUCCESS: DNS A record fixed" -ForegroundColor Green
            $fixesApplied += "Created/updated DNS A record"
        } else {
            Write-Host "  ERROR: Failed to fix DNS A record" -ForegroundColor Red
        }
    }
    
    # Fix S3 bucket policy if missing
    if ($issuesFound -contains "S3 bucket policy missing" -or $issuesFound -contains "CloudFront access not configured in S3 bucket policy") {
        Write-Host "`n  Fixing S3 bucket policy..." -ForegroundColor Cyan
        Write-Host "  NOTE: This requires updating the CloudFormation stack" -ForegroundColor Yellow
        Write-Host "  Run: .\update-module-05b-cloudfront-distribution.ps1" -ForegroundColor White
    }
}

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n========================================" -ForegroundColor Green
Write-Host "Verification Complete" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green

if ($issuesFound.Count -eq 0) {
    Write-Host "`nSTATUS: All checks passed!" -ForegroundColor Green
    Write-Host "`nYour website should be accessible at:" -ForegroundColor Cyan
    Write-Host "  https://$DOMAIN_NAME" -ForegroundColor White
    Write-Host "`nNote: If you just made changes, wait 1-2 minutes for DNS propagation" -ForegroundColor Yellow
} else {
    Write-Host "`nIssues Found: $($issuesFound.Count)" -ForegroundColor Yellow
    foreach ($issue in $issuesFound) {
        Write-Host "  - $issue" -ForegroundColor Yellow
    }
    
    if ($fixesApplied.Count -gt 0) {
        Write-Host "`nFixes Applied: $($fixesApplied.Count)" -ForegroundColor Green
        foreach ($fix in $fixesApplied) {
            Write-Host "  - $fix" -ForegroundColor Green
        }
    }
}

Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Wait 1-2 minutes for DNS propagation" -ForegroundColor White
Write-Host "  2. Test: https://$DOMAIN_NAME" -ForegroundColor White
Write-Host "  3. If still not working, check CloudFront cache" -ForegroundColor White

Write-Host "`n"
