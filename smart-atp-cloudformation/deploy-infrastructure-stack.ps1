# ============================================================================
# Smart ATP - Deploy Infrastructure Stack (Phase 1)
# ============================================================================
# This script deploys the infrastructure components including:
# - Networking, ECR, S3, IAM, Secrets, Load Balancers, CloudFront, DNS
# After this deployment, push Docker images to ECR before running Phase 2
# ============================================================================

param(
    [Parameter(Mandatory=$true)]
    [string]$ClientName,

    [Parameter(Mandatory=$true)]
    [string]$Region,

    [Parameter(Mandatory=$true)]
    [string]$Profile = "default",
    [Parameter(Mandatory=$false)]
    [string]$ParameterFile = "",

    [Parameter(Mandatory=$false)]
    [switch]$CreateChangeSet = $false
)

$ErrorActionPreference = "Stop"

# Clear AWS_PROFILE to use default credentials
$env:AWS_PROFILE = $null

# Determine parameter file
if (-not $ParameterFile) {
    $ParameterFile = "parameters\$ClientName.json"
}

# Stack name
$StackName = "smart-atp-$ClientName-infrastructure"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Smart ATP - Infrastructure Deployment" -ForegroundColor Cyan
Write-Host "  (Phase 1 of 2)" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Configuration:" -ForegroundColor Yellow
Write-Host "  Client: $ClientName" -ForegroundColor Gray
Write-Host "  Stack Name: $StackName" -ForegroundColor Gray
Write-Host "  Region: $Region" -ForegroundColor Gray
Write-Host "  Profile: $Profile" -ForegroundColor Gray
Write-Host "  Parameter File: $ParameterFile" -ForegroundColor Gray

# ============================================================================
# Step 1: Validate Prerequisites
# ============================================================================
Write-Host "`n[1/5] Validating prerequisites..." -ForegroundColor Cyan

# Check if parameter file exists
if (-not (Test-Path $ParameterFile)) {
    Write-Host "  ❌ Parameter file not found: $ParameterFile" -ForegroundColor Red
    Write-Host "`nAvailable parameter files:" -ForegroundColor Yellow
    Get-ChildItem "parameters\*.json" | ForEach-Object { Write-Host "  - $($_.Name)" -ForegroundColor Gray }
    exit 1
}
Write-Host "  ✅ Parameter file found" -ForegroundColor Green

# Check if infrastructure-stack.yaml exists
if (-not (Test-Path "infrastructure-stack.yaml")) {
    Write-Host "  ❌ infrastructure-stack.yaml not found" -ForegroundColor Red
    exit 1
}
Write-Host "  ✅ Infrastructure template found" -ForegroundColor Green

# Check AWS credentials
$identity = aws sts get-caller-identity --region $Region 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "  ❌ AWS credentials not configured" -ForegroundColor Red
    exit 1
}
$accountId = ($identity | ConvertFrom-Json).Account
Write-Host "  ✅ AWS credentials valid (Account: $accountId)" -ForegroundColor Green


# ============================================================================
# Step 2: Validate Infrastructure Template
# ============================================================================
Write-Host "`n[2/5] Validating infrastructure template..." -ForegroundColor Cyan

$validation = aws cloudformation validate-template `
    --template-body file://infrastructure-stack.yaml `
    --region $Region 2>&1

if ($LASTEXITCODE -ne 0) {
    Write-Host "  ❌ Infrastructure template validation failed" -ForegroundColor Red
    Write-Host $validation -ForegroundColor Red
    exit 1
}
Write-Host "  ✅ Infrastructure template is valid" -ForegroundColor Green

# ============================================================================
# Step 3: Check if stack exists
# ============================================================================
Write-Host "`n[3/5] Checking stack status..." -ForegroundColor Cyan

$previousErrorAction = $ErrorActionPreference
$ErrorActionPreference = "Continue"

$stackExists = aws cloudformation describe-stacks `
    --stack-name $StackName `
    --region $Region 2>$null

$ErrorActionPreference = $previousErrorAction

$isUpdate = $false
if ($stackExists -and $LASTEXITCODE -eq 0) {
    $stackStatus = ($stackExists | ConvertFrom-Json).Stacks[0].StackStatus
    Write-Host "  Stack exists with status: $stackStatus" -ForegroundColor Yellow
    $isUpdate = $true
} else {
    Write-Host "  Stack does not exist - will create new stack" -ForegroundColor Yellow
}

# ============================================================================
# Step 4: Confirm Deployment
# ============================================================================
Write-Host "`n[4/5] Deployment confirmation..." -ForegroundColor Cyan

if ($isUpdate) {
    Write-Host "`n⚠️  WARNING: This will UPDATE the existing infrastructure stack!" -ForegroundColor Yellow
    Write-Host "  Stack: $StackName" -ForegroundColor Yellow
    Write-Host "  Current Status: $stackStatus" -ForegroundColor Yellow
} else {
    Write-Host "`nThis will CREATE a new infrastructure stack:" -ForegroundColor Yellow
    Write-Host "  Stack: $StackName" -ForegroundColor Yellow
}

Write-Host "`nEstimated deployment time: 15-20 minutes" -ForegroundColor Gray

$confirm = Read-Host "`nProceed with deployment? (yes/no)"
if ($confirm -ne "yes") {
    Write-Host "Deployment cancelled" -ForegroundColor Yellow
    exit 0
}

# ============================================================================
# Step 5: Deploy Stack
# ============================================================================
Write-Host "`n[5/5] Deploying infrastructure stack...`n" -ForegroundColor Cyan

if ($CreateChangeSet) {
    $changeSetName = "changeset-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    Write-Host "Creating change set: $changeSetName" -ForegroundColor Cyan
    
    aws cloudformation create-change-set `
        --stack-name $StackName `
        --change-set-name $changeSetName `
        --template-body file://infrastructure-stack.yaml `
        --parameters file://$ParameterFile `
        --capabilities CAPABILITY_NAMED_IAM `
        --region $Region
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "`n❌ Change set creation failed" -ForegroundColor Red
        exit 1
    }
    
    Write-Host "`n✅ Change set created: $changeSetName" -ForegroundColor Green
    Write-Host "`nReview the change set in AWS Console, then execute it:" -ForegroundColor Yellow
    Write-Host "  aws cloudformation execute-change-set --change-set-name $changeSetName --stack-name $StackName --region $Region" -ForegroundColor Gray
    
} else {
    $startTime = Get-Date
    
    # Get absolute paths for the background job
    $currentDir = Get-Location
    $templatePath = Join-Path $currentDir "infrastructure-stack.yaml"
    $paramFilePath = Join-Path $currentDir $ParameterFile
    
    # Read parameter file and convert to Key=Value format
    $paramContent = Get-Content $paramFilePath | ConvertFrom-Json
    $paramOverrides = @()
    foreach ($param in $paramContent) {
        $paramOverrides += "$($param.ParameterKey)=$($param.ParameterValue)"
    }

    # -------------------------------------------------------------------------
    # Resolve CloudFrontCertificateArn from us-east-1
    # CloudFront is a global service - AWS mandates its ACM cert be in us-east-1
    # regardless of which region the rest of the infrastructure is in.
    # We auto-create a dedicated CloudFormation stack in us-east-1 for this cert.
    # -------------------------------------------------------------------------
    $cfCertInParams = $paramContent | Where-Object { $_.ParameterKey -eq "CloudFrontCertificateArn" }
    if (-not $cfCertInParams) {
        $domainParam   = ($paramContent | Where-Object { $_.ParameterKey -eq "DomainName" }).ParameterValue
        $hostedZoneParam = ($paramContent | Where-Object { $_.ParameterKey -eq "HostedZoneId" }).ParameterValue
        $cfCertStackName = "smart-atp-$ClientName-cloudfront-certificate"

        Write-Host "  Resolving CloudFront certificate in us-east-1 for: $domainParam" -ForegroundColor Gray

        # Check for an already ISSUED cert first (fastest path)
        try {
            $certsJson = aws acm list-certificates `
                --region us-east-1 `
                --certificate-statuses ISSUED `
                --query "CertificateSummaryList[?DomainName=='$domainParam'].CertificateArn" `
                --output json 2>$null
            $existingCerts = if ($LASTEXITCODE -eq 0 -and $certsJson) { $certsJson | ConvertFrom-Json } else { @() }
        } catch {
            $existingCerts = @()
        }

        if ($existingCerts -and $existingCerts.Count -gt 0) {
            # Cert already exists and is ISSUED - use it directly
            $cfCertArn = $existingCerts[0]
            Write-Host "  Found existing ISSUED certificate: $cfCertArn" -ForegroundColor Green
        } else {
            # No ISSUED cert - deploy/update the CloudFormation stack in us-east-1
            Write-Host "  No existing certificate found. Deploying certificate stack in us-east-1..." -ForegroundColor Yellow
            Write-Host "  Stack: $cfCertStackName" -ForegroundColor Gray

            $certTemplatePath = Join-Path $currentDir "02-dns-acm\acm-certificate.yaml"
            if (-not (Test-Path $certTemplatePath)) {
                Write-Host "  ERROR: Certificate template not found at: $certTemplatePath" -ForegroundColor Red
                exit 1
            }

            aws cloudformation deploy `
                --stack-name $cfCertStackName `
                --template-file $certTemplatePath `
                --parameter-overrides "DomainName=$domainParam" "HostedZoneId=$hostedZoneParam" `
                --region us-east-1 `
                --no-fail-on-empty-changeset 2>&1 | Write-Host

            if ($LASTEXITCODE -ne 0) {
                Write-Host "  ERROR: Certificate stack deployment failed." -ForegroundColor Red
                Write-Host "  Check: https://console.aws.amazon.com/cloudformation/home?region=us-east-1" -ForegroundColor Gray
                exit 1
            }

            Write-Host "  Certificate stack deployed successfully." -ForegroundColor Green

            # Read the cert ARN from the stack output
            try {
                $cfCertStackJson = aws cloudformation describe-stacks `
                    --stack-name $cfCertStackName `
                    --region us-east-1 `
                    --query "Stacks[0].Outputs[?OutputKey=='CertificateArn'].OutputValue" `
                    --output json 2>$null
                $cfCertArn = if ($LASTEXITCODE -eq 0 -and $cfCertStackJson) {
                    ($cfCertStackJson | ConvertFrom-Json)[0]
                } else { $null }
            } catch {
                $cfCertArn = $null
            }

            if (-not $cfCertArn) {
                Write-Host "  ERROR: Could not read CertificateArn from stack outputs." -ForegroundColor Red
                exit 1
            }

            Write-Host "  Certificate ARN: $cfCertArn" -ForegroundColor Green
        }

        $paramOverrides += "CloudFrontCertificateArn=$cfCertArn"
    } else {
        Write-Host "  Using CloudFrontCertificateArn from parameter file." -ForegroundColor Gray
    }

    $paramString = $paramOverrides -join " "
    
    Write-Host "Starting deployment in background with event monitoring...`n" -ForegroundColor Green
    
    # Start deployment in background
    $deployJob = Start-Job -ScriptBlock {
        param($stackName, $templatePath, $paramString, $region, $workingDir, $s3Bucket)
        
        # Set working directory for the job
        Set-Location $workingDir
        
        # Split parameter string back into array for splatting
        $Params = $paramString -split " "
        
        # Use array splatting with @Params
        aws cloudformation deploy `
            --stack-name $stackName `
            --template-file $templatePath `
            --parameter-overrides @Params `
            --s3-bucket $s3Bucket `
            --capabilities CAPABILITY_NAMED_IAM `
            --region $region `
            --no-fail-on-empty-changeset 2>&1
    } -ArgumentList $StackName, $templatePath, $paramString, $Region, $currentDir.Path, "smart-atp-$ClientName-cfn-templates"
    
    Start-Sleep -Seconds 3
    
    # Monitor deployment events
    $seenEvents = @{}
    $completed = $false
    $iterationCount = 0
    $maxIterationsBeforeStackExists = 12  # 1 minute (12 * 5 seconds)
    
    while (-not $completed) {
        $jobState = $deployJob.State
        $iterationCount++
        
        # Check if job failed early (before stack was created)
        if ($jobState -eq "Failed" -and $iterationCount -le $maxIterationsBeforeStackExists) {
            Write-Host "`n❌ Deployment job failed before stack creation!" -ForegroundColor Red
            $jobOutput = Receive-Job -Job $deployJob
            Write-Host "`nJob output:" -ForegroundColor Yellow
            Write-Host $jobOutput -ForegroundColor Gray
            Remove-Job -Job $deployJob
            exit 1
        }
        
        # Try to get stack events (stack may not exist yet - ignore errors)
        try {
            $eventsJson = aws cloudformation describe-stack-events `
                --stack-name $StackName `
                --region $Region `
                --max-items 20 2>$null
            if ($LASTEXITCODE -eq 0 -and $eventsJson) {
                $events = $eventsJson | ConvertFrom-Json
            } else {
                $events = $null
            }
        } catch {
            $events = $null
        }
        
        if ($events -and $events.StackEvents) {
            $newEvents = $events.StackEvents | Sort-Object Timestamp
            
            foreach ($evt in $newEvents) {
                if (-not $seenEvents.ContainsKey($evt.EventId)) {
                    $seenEvents[$evt.EventId] = $true
                    
                    $timestamp = Get-Date $evt.Timestamp -Format "HH:mm:ss"
                    $status = $evt.ResourceStatus
                    $resource = $evt.LogicalResourceId
                    $reason = if ($evt.ResourceStatusReason) { " - $($evt.ResourceStatusReason)" } else { "" }
                    
                    $icon = switch -Wildcard ($status) {
                        "*COMPLETE" { "complete" }
                        "*IN_PROGRESS" { "in progress" }
                        "*FAILED" { "failed" }
                        "*ROLLBACK*" { "rollback" }
                        default { "info" }
                    }
                    
                    $color = switch -Wildcard ($status) {
                        "*COMPLETE" { "Green" }
                        "*IN_PROGRESS" { "Yellow" }
                        "*FAILED" { "Red" }
                        "*ROLLBACK*" { "Magenta" }
                        default { "Gray" }
                    }
                    
                    Write-Host "[$timestamp] $icon $status - $resource" -ForegroundColor $color
                    if ($reason) {
                        Write-Host "           $reason" -ForegroundColor Gray
                    }
                }
            }
        }
        
        if ($jobState -eq "Completed" -or $jobState -eq "Failed") {
            try {
                $stackInfoJson = aws cloudformation describe-stacks `
                    --stack-name $StackName `
                    --region $Region 2>$null
                $stackInfo = if ($LASTEXITCODE -eq 0 -and $stackInfoJson) { $stackInfoJson | ConvertFrom-Json } else { $null }
            } catch {
                $stackInfo = $null
            }
            
            if ($stackInfo) {
                $currentStatus = $stackInfo.Stacks[0].StackStatus
                
                if ($currentStatus -match "COMPLETE$" -or $currentStatus -match "FAILED$") {
                    $completed = $true
                }
            } else {
                # Job completed but stack doesn't exist - deployment failed
                Write-Host "`n❌ Deployment job completed but stack was not created!" -ForegroundColor Red
                $jobOutput = Receive-Job -Job $deployJob
                Write-Host "`nJob output:" -ForegroundColor Yellow
                Write-Host $jobOutput -ForegroundColor Gray
                Remove-Job -Job $deployJob
                exit 1
            }
        }
        
        if (-not $completed) {
            Start-Sleep -Seconds 5
        }
    }
    
    $deployResult = Receive-Job -Job $deployJob -Wait
    Remove-Job -Job $deployJob
    
    $endTime = Get-Date
    $duration = $endTime - $startTime
    
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "  Deployment Finished" -ForegroundColor Cyan
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    Write-Host "Duration: $($duration.ToString('hh\:mm\:ss'))" -ForegroundColor Gray
    
    $stackInfo = aws cloudformation describe-stacks `
        --stack-name $StackName `
        --region $Region 2>$null | ConvertFrom-Json
    
    if ($stackInfo) {
        $currentStatus = $stackInfo.Stacks[0].StackStatus
        
        if ($currentStatus -match "COMPLETE") {
            Write-Host "Final Status: $currentStatus" -ForegroundColor Green
            
            Write-Host "`n========================================" -ForegroundColor Green
            Write-Host "  Stack Outputs" -ForegroundColor Green
            Write-Host "========================================`n" -ForegroundColor Green
            
            $outputs = $stackInfo.Stacks[0].Outputs
            if ($outputs) {
                foreach ($output in $outputs) {
                    Write-Host "$($output.OutputKey):" -ForegroundColor Cyan
                    Write-Host "  $($output.OutputValue)" -ForegroundColor White
                    if ($output.Description) {
                        Write-Host "  ($($output.Description))" -ForegroundColor Gray
                    }
                    Write-Host ""
                }
            }
            
            Write-Host "`n✅ Infrastructure deployment completed successfully!" -ForegroundColor Green
            
            Write-Host "`n========================================" -ForegroundColor Yellow
            Write-Host "  NEXT STEPS (Phase 2)" -ForegroundColor Yellow
            Write-Host "========================================`n" -ForegroundColor Yellow
            
            Write-Host "1. Push Docker images to ECR repositories:" -ForegroundColor White
            Write-Host "   - API image to: " -NoNewline -ForegroundColor Gray
            $apiRepo = ($outputs | Where-Object { $_.OutputKey -eq "ApiRepositoryUri" }).OutputValue
            if ($apiRepo) { Write-Host $apiRepo -ForegroundColor Cyan }
            Write-Host "   - Report image to: " -NoNewline -ForegroundColor Gray
            $reportRepo = ($outputs | Where-Object { $_.OutputKey -eq "ReportRepositoryUri" }).OutputValue
            if ($reportRepo) { Write-Host $reportRepo -ForegroundColor Cyan }
            Write-Host "   - Worker image to: " -NoNewline -ForegroundColor Gray
            $workerRepo = ($outputs | Where-Object { $_.OutputKey -eq "WorkerRepositoryUri" }).OutputValue
            if ($workerRepo) { Write-Host $workerRepo -ForegroundColor Cyan }
            Write-Host ""
            
            Write-Host "2. Deploy application stack:" -ForegroundColor White
            Write-Host "   ./deploy-application-stack.ps1 -ClientName $ClientName" -ForegroundColor Cyan
            Write-Host ""
            
        } else {
            Write-Host "Final Status: $currentStatus" -ForegroundColor Red
            Write-Host "`n❌ Deployment failed!" -ForegroundColor Red
            Write-Host "Check the events above for error details." -ForegroundColor Yellow
            Write-Host "`nCloudFormation console:" -ForegroundColor Yellow
            Write-Host "  https://console.aws.amazon.com/cloudformation/home?region=$Region#/stacks" -ForegroundColor Gray
            exit 1
        }
    } else {
        Write-Host "`n❌ Deployment failed!" -ForegroundColor Red
        Write-Host "Could not retrieve stack information." -ForegroundColor Yellow
        exit 1
    }
}

Write-Host ""
