# ============================================================================
# Smart ATP CloudFormation - Module 05 CloudFront Validation Script
# ============================================================================
# Purpose: Validate CloudFront Function and Distribution deployment
# Usage: .\validate-module-05-cloudfront.ps1 -ClientName "adaptscaletechnologies"
# ============================================================================

param(
    [Parameter(Mandatory=$true)]
    [string]$ClientName,
    
    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1"
)

# Color output functions
function Write-Success { param($msg) Write-Host "SUCCESS: $msg" -ForegroundColor Green }
function Write-ErrorMsg { param($msg) Write-Host "ERROR: $msg" -ForegroundColor Red }
function Write-InfoMsg { param($msg) Write-Host "INFO: $msg" -ForegroundColor Cyan }
function Write-WarnMsg { param($msg) Write-Host "WARNING: $msg" -ForegroundColor Yellow }
function Write-HeaderMsg { 
    param($msg)
    Write-Host "`n========================================" -ForegroundColor Blue
    Write-Host $msg -ForegroundColor Blue
    Write-Host "========================================" -ForegroundColor Blue
}

# ============================================================================
# Main Validation
# ============================================================================

Write-HeaderMsg "Module 05: CloudFront Validation"
Write-InfoMsg "Client Name: $ClientName"
Write-InfoMsg "Region: $Region"
Write-InfoMsg "Date: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"

# ============================================================================
# Step 1: Check CloudFormation Stacks
# ============================================================================

Write-HeaderMsg "Step 1: Checking CloudFormation Stacks"

# Check CloudFront Function Stack
Write-InfoMsg "Checking CloudFront Function Stack..."
$functionStackName = "smart-atp-$ClientName-cloudfront-function"
try {
    $functionStack = aws cloudformation describe-stacks --stack-name $functionStackName --region $Region --query "Stacks[0].[StackName,StackStatus]" --output text 2>$null
    
    if ($LASTEXITCODE -eq 0) {
        $stackStatus = $functionStack.Split("`t")[1]
        if ($stackStatus -eq "CREATE_COMPLETE" -or $stackStatus -eq "UPDATE_COMPLETE") {
            Write-Success "Function Stack: $functionStackName - Status: $stackStatus"
        } else {
            Write-WarnMsg "Function Stack: $functionStackName - Status: $stackStatus"
        }
    } else {
        Write-ErrorMsg "Function Stack not found: $functionStackName"
    }
} catch {
    Write-ErrorMsg "Error checking function stack: $_"
}

# Check CloudFront Distribution Stack
Write-InfoMsg "`nChecking CloudFront Distribution Stack..."
$distributionStackName = "smart-atp-$ClientName-cloudfront-distribution"
try {
    $distributionStack = aws cloudformation describe-stacks --stack-name $distributionStackName --region $Region --query "Stacks[0].[StackName,StackStatus]" --output text 2>$null
    
    if ($LASTEXITCODE -eq 0) {
        $stackStatus = $distributionStack.Split("`t")[1]
        if ($stackStatus -eq "CREATE_COMPLETE" -or $stackStatus -eq "UPDATE_COMPLETE") {
            Write-Success "Distribution Stack: $distributionStackName - Status: $stackStatus"
        } else {
            Write-WarnMsg "Distribution Stack: $distributionStackName - Status: $stackStatus"
        }
    } else {
        Write-ErrorMsg "Distribution Stack not found: $distributionStackName"
    }
} catch {
    Write-ErrorMsg "Error checking distribution stack: $_"
}

# ============================================================================
# Step 2: Validate CloudFront Function
# ============================================================================

Write-HeaderMsg "Step 2: Validating CloudFront Function"

$functionArn = $null
try {
    # Get function ARN from stack outputs
    $functionArn = aws cloudformation describe-stacks --stack-name $functionStackName --region $Region --query "Stacks[0].Outputs[?OutputKey=='CloudFrontFunctionArn'].OutputValue" --output text 2>$null
    
    if ($LASTEXITCODE -eq 0 -and $functionArn) {
        Write-Success "CloudFront Function ARN: $functionArn"
        
        # Extract function name from ARN
        $functionName = $functionArn.Split("/")[-1]
        
        # Get function details
        $functionDetails = aws cloudfront describe-function --name $functionName --region $Region --query "FunctionSummary.[Name,Status,FunctionMetadata.Stage]" --output text 2>$null
        
        if ($LASTEXITCODE -eq 0) {
            $details = $functionDetails.Split("`t")
            Write-InfoMsg "  Function Name: $($details[0])"
            Write-InfoMsg "  Status: $($details[1])"
            Write-InfoMsg "  Stage: $($details[2])"
            
            if ($details[1] -eq "UNASSOCIATED" -or $details[1] -eq "DEPLOYED") {
                Write-Success "Function is ready to use"
            } else {
                Write-WarnMsg "Function status: $($details[1])"
            }
        }
    } else {
        Write-ErrorMsg "CloudFront Function ARN not found in stack outputs"
    }
} catch {
    Write-ErrorMsg "Error validating CloudFront Function: $_"
}

# ============================================================================
# Step 3: Validate CloudFront Distribution
# ============================================================================

Write-HeaderMsg "Step 3: Validating CloudFront Distribution"

$distributionId = $null
$distribution = $null
try {
    # Get distribution ID from stack outputs
    $distributionId = aws cloudformation describe-stacks --stack-name $distributionStackName --region $Region --query "Stacks[0].Outputs[?OutputKey=='DistributionId'].OutputValue" --output text 2>$null
    
    if ($LASTEXITCODE -eq 0 -and $distributionId) {
        Write-Success "Distribution ID: $distributionId"
        
        # Get distribution details
        Write-InfoMsg "`nFetching distribution details..."
        $distJson = aws cloudfront get-distribution --id $distributionId --region $Region --output json 2>$null
        
        if ($LASTEXITCODE -eq 0) {
            $distribution = $distJson | ConvertFrom-Json
            $distConfig = $distribution.Distribution
            
            Write-InfoMsg "  Status: $($distConfig.Status)"
            Write-InfoMsg "  Domain Name: $($distConfig.DomainName)"
            Write-InfoMsg "  Enabled: $($distConfig.DistributionConfig.Enabled)"
            
            if ($distConfig.DistributionConfig.Aliases.Items) {
                Write-InfoMsg "  Custom Domain(s):"
                foreach ($alias in $distConfig.DistributionConfig.Aliases.Items) {
                    Write-InfoMsg "    - $alias"
                }
            }
            
            if ($distConfig.Status -eq "Deployed") {
                Write-Success "Distribution is fully deployed and ready"
            } elseif ($distConfig.Status -eq "InProgress") {
                Write-WarnMsg "Distribution deployment is still in progress (this can take 15-30 minutes)"
            } else {
                Write-WarnMsg "Distribution status: $($distConfig.Status)"
            }
        }
    } else {
        Write-ErrorMsg "Distribution ID not found in stack outputs"
    }
} catch {
    Write-ErrorMsg "Error validating CloudFront Distribution: $_"
}

# ============================================================================
# Step 4: Check Distribution Configuration
# ============================================================================

Write-HeaderMsg "Step 4: Checking Distribution Configuration"

$config = $null
$functionAssociations = $null
if ($distributionId) {
    try {
        Write-InfoMsg "Checking distribution configuration..."
        
        # Get detailed configuration
        $configJson = aws cloudfront get-distribution-config --id $distributionId --region $Region --output json 2>$null
        
        if ($LASTEXITCODE -eq 0) {
            $config = ($configJson | ConvertFrom-Json).DistributionConfig
            
            Write-InfoMsg "  Default Root Object: $($config.DefaultRootObject)"
            Write-InfoMsg "  Origin (S3): $($config.Origins.Items[0].DomainName)"
            Write-InfoMsg "  Price Class: $($config.PriceClass)"
            
            if ($config.ViewerCertificate.ACMCertificateArn) {
                Write-Success "SSL Certificate configured: $($config.ViewerCertificate.ACMCertificateArn)"
            } else {
                Write-WarnMsg "No SSL certificate configured"
            }
            
            # Check if function is associated
            $functionAssociations = $config.DefaultCacheBehavior.FunctionAssociations.Items
            
            if ($functionAssociations -and $functionAssociations.Count -gt 0) {
                Write-Success "CloudFront Function is associated with distribution"
                foreach ($assoc in $functionAssociations) {
                    Write-InfoMsg "  Event Type: $($assoc.EventType)"
                    Write-InfoMsg "  Function ARN: $($assoc.FunctionARN)"
                }
            } else {
                Write-WarnMsg "No CloudFront Function associated with distribution"
            }
        }
    } catch {
        Write-ErrorMsg "Error checking distribution configuration: $_"
    }
}

# ============================================================================
# Step 5: Check Origin Access Identity (OAI)
# ============================================================================

Write-HeaderMsg "Step 5: Checking Origin Access Identity"

try {
    # List all OAIs
    $oaiJson = aws cloudfront list-cloud-front-origin-access-identities --region $Region --output json 2>$null
    
    if ($LASTEXITCODE -eq 0) {
        $allOais = ($oaiJson | ConvertFrom-Json).CloudFrontOriginAccessIdentityList.Items
        $oais = $allOais | Where-Object { $_.Comment -like "*$ClientName*" }
        
        if ($oais -and $oais.Count -gt 0) {
            Write-Success "Origin Access Identity found"
            foreach ($oai in $oais) {
                Write-InfoMsg "  OAI ID: $($oai.Id)"
                Write-InfoMsg "  Comment: $($oai.Comment)"
                Write-InfoMsg "  S3 Canonical User ID: $($oai.S3CanonicalUserId)"
            }
        } else {
            Write-WarnMsg "No Origin Access Identity found for $ClientName"
        }
    }
} catch {
    Write-ErrorMsg "Error checking Origin Access Identity: $_"
}

# ============================================================================
# Step 6: Test Distribution Endpoint
# ============================================================================

Write-HeaderMsg "Step 6: Testing Distribution Endpoint"

if ($distribution -and $distribution.Distribution.DomainName) {
    Write-InfoMsg "Testing CloudFront endpoint..."
    $testUrl = "https://$($distribution.Distribution.DomainName)"
    
    try {
        Write-InfoMsg "Testing: $testUrl"
        $response = Invoke-WebRequest -Uri $testUrl -Method Head -TimeoutSec 10 -ErrorAction SilentlyContinue
        
        if ($response.StatusCode -eq 200) {
            Write-Success "Distribution endpoint is accessible (HTTP 200)"
        } else {
            Write-InfoMsg "Response Status: $($response.StatusCode)"
        }
    } catch {
        Write-WarnMsg "Could not test endpoint (this is normal if S3 bucket is empty or distribution is still deploying)"
        Write-InfoMsg "Error: $($_.Exception.Message)"
    }
}

# ============================================================================
# Step 7: Check S3 Bucket Policy
# ============================================================================

Write-HeaderMsg "Step 7: Checking S3 Bucket Policy"

$frontendBucket = $null
try {
    # Get frontend bucket name from Module 04 stack
    $s3StackName = "smart-atp-$ClientName-s3"
    $frontendBucket = aws cloudformation describe-stacks --stack-name $s3StackName --region $Region --query "Stacks[0].Outputs[?OutputKey=='FrontendBucketName'].OutputValue" --output text 2>$null
    
    if ($LASTEXITCODE -eq 0 -and $frontendBucket) {
        Write-InfoMsg "Frontend Bucket: $frontendBucket"
        
        # Check bucket policy
        $bucketPolicy = aws s3api get-bucket-policy --bucket $frontendBucket --region $Region --query "Policy" --output text 2>$null
        
        if ($LASTEXITCODE -eq 0) {
            Write-Success "Bucket policy is configured"
            
            # Check if policy allows CloudFront OAI
            if ($bucketPolicy -match "CloudFront") {
                Write-Success "Policy includes CloudFront access"
            } else {
                Write-WarnMsg "Policy may not include CloudFront OAI access"
            }
        } else {
            Write-WarnMsg "Could not retrieve bucket policy"
        }
    } else {
        Write-WarnMsg "Could not find frontend bucket from Module 04"
    }
} catch {
    Write-ErrorMsg "Error checking S3 bucket policy: $_"
}

# ============================================================================
# Summary
# ============================================================================

Write-HeaderMsg "Validation Summary"

$checks = @{
    "CloudFront Function Stack" = $false
    "CloudFront Distribution Stack" = $false
    "Function Deployed" = $false
    "Distribution Deployed" = $false
    "SSL Certificate Configured" = $false
    "Function Associated" = $false
}

# Update check results
if ($functionStack) { $checks["CloudFront Function Stack"] = $true }
if ($distributionStack) { $checks["CloudFront Distribution Stack"] = $true }
if ($functionArn) { $checks["Function Deployed"] = $true }
if ($distributionId -and $distribution.Distribution.Status -eq "Deployed") { $checks["Distribution Deployed"] = $true }
if ($config.ViewerCertificate.ACMCertificateArn) { $checks["SSL Certificate Configured"] = $true }
if ($functionAssociations -and $functionAssociations.Count -gt 0) { $checks["Function Associated"] = $true }

$passedChecks = ($checks.Values | Where-Object { $_ -eq $true }).Count
$totalChecks = $checks.Count

Write-InfoMsg "`nValidation Results: $passedChecks/$totalChecks checks passed"
Write-InfoMsg ""

foreach ($check in $checks.GetEnumerator()) {
    if ($check.Value) {
        Write-Success "$($check.Key)"
    } else {
        Write-ErrorMsg "$($check.Key)"
    }
}

Write-InfoMsg ""
if ($passedChecks -eq $totalChecks) {
    Write-Success "Module 05 (CloudFront) is fully deployed and configured!"
} elseif ($passedChecks -gt 0) {
    Write-WarnMsg "Module 05 is partially deployed ($passedChecks/$totalChecks)"
    Write-InfoMsg "Note: CloudFront distribution deployment can take 15-30 minutes"
} else {
    Write-ErrorMsg "Module 05 is not deployed"
    Write-InfoMsg "Run deployment commands to deploy Module 05"
}

Write-HeaderMsg "Next Steps"

if ($distribution -and $distribution.Distribution.Status -eq "InProgress") {
    Write-InfoMsg "1. Wait for CloudFront distribution to finish deploying (15-30 minutes)"
    Write-InfoMsg "2. Monitor deployment status:"
    Write-InfoMsg "   aws cloudfront get-distribution --id $distributionId --query Distribution.Status --output text"
} elseif ($passedChecks -eq $totalChecks) {
    Write-InfoMsg "1. Upload frontend files to S3 bucket: $frontendBucket"
    Write-InfoMsg "2. Test the CloudFront URL: https://$($distribution.Distribution.DomainName)"
    Write-InfoMsg "3. Configure Route53 DNS records (Module 20) to point to CloudFront"
    Write-InfoMsg "4. Proceed to Module 06 (IAM Roles and Policies)"
} else {
    Write-InfoMsg "1. Deploy Module 05 CloudFront Function:"
    Write-InfoMsg "   aws cloudformation create-stack --stack-name $functionStackName --template-body file://05-cloudfront/function.yaml --region $Region"
    Write-InfoMsg ""
    Write-InfoMsg "2. Deploy Module 05 CloudFront Distribution:"
    Write-InfoMsg "   aws cloudformation create-stack --stack-name $distributionStackName --template-body file://05-cloudfront/distribution.yaml --parameters file://parameters/$ClientName.json --region $Region"
}

Write-Host "`n========================================`n" -ForegroundColor Blue
