# ============================================================================
# Smart ATP - Deploy Infrastructure Stack (Phase 1)
# ============================================================================
# This script deploys the infrastructure components including:
# - Networking, ECR, S3, IAM, Secrets, Load Balancers, CloudFront, DNS, Database, API Gateway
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
Write-Host "`n[1/8] Validating prerequisites..." -ForegroundColor Cyan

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
Write-Host "`n[2/8] Validating infrastructure template..." -ForegroundColor Cyan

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
# Step 3: Deploy ACM Certificate in us-east-1 (for CloudFront)
# ============================================================================
Write-Host "`n[3/8] Deploying ACM certificate in us-east-1 (for CloudFront)..." -ForegroundColor Cyan

$certStackUsEast1 = "smart-atp-$ClientName-cert-us-east-1"
$certTemplatePath = Join-Path (Get-Location) "02-dns-acm/acm-certificate.yaml"

# Read DomainName and HostedZoneId from parameter file for cert stack
$paramContentForCert = Get-Content "parameters\$ClientName.json" | ConvertFrom-Json
$domainName  = ($paramContentForCert | Where-Object { $_.ParameterKey -eq "DomainName" }).ParameterValue
$hostedZoneId = ($paramContentForCert | Where-Object { $_.ParameterKey -eq "HostedZoneId" }).ParameterValue

if (-not $domainName -or -not $hostedZoneId) {
    Write-Host "  ❌ DomainName or HostedZoneId not found in parameter file" -ForegroundColor Red
    exit 1
}

Write-Host "  Stack : $certStackUsEast1" -ForegroundColor Gray
Write-Host "  Domain: $domainName" -ForegroundColor Gray

aws cloudformation deploy `
    --stack-name $certStackUsEast1 `
    --template-file $certTemplatePath `
    --parameter-overrides "DomainName=$domainName" "HostedZoneId=$hostedZoneId" `
    --region us-east-1 `
    --no-fail-on-empty-changeset

if ($LASTEXITCODE -ne 0) {
    Write-Host "  ❌ Failed to deploy ACM certificate in us-east-1" -ForegroundColor Red
    exit 1
}

# Get the CloudFront cert ARN from stack output
$cfCertStackInfo = aws cloudformation describe-stacks `
    --stack-name $certStackUsEast1 `
    --region us-east-1 2>$null | ConvertFrom-Json

$cloudFrontCertArn = ($cfCertStackInfo.Stacks[0].Outputs | Where-Object { $_.OutputKey -eq "CertificateArn" }).OutputValue
if (-not $cloudFrontCertArn) {
    Write-Host "  ❌ Could not retrieve CertificateArn from stack: $certStackUsEast1" -ForegroundColor Red
    exit 1
}
Write-Host "  ✅ CloudFront cert ARN: $cloudFrontCertArn" -ForegroundColor Green

# ============================================================================
# Step 4: Deploy ACM Certificate in $Region (for ALB)
# ============================================================================
Write-Host "`n[4/8] Deploying ACM certificate in $Region (for ALB)..." -ForegroundColor Cyan

$certStackRegional = "smart-atp-$ClientName-cert-$Region"

if ($Region -eq "us-east-1") {
    Write-Host "  Region is us-east-1 — reusing CloudFront cert for ALB" -ForegroundColor Gray
    $regionalCertArn = $cloudFrontCertArn
} else {
    Write-Host "  Stack : $certStackRegional" -ForegroundColor Gray
    Write-Host "  Domain: $domainName" -ForegroundColor Gray

    aws cloudformation deploy `
        --stack-name $certStackRegional `
        --template-file $certTemplatePath `
        --parameter-overrides "DomainName=$domainName" "HostedZoneId=$hostedZoneId" `
        --region $Region `
        --no-fail-on-empty-changeset

    if ($LASTEXITCODE -ne 0) {
        Write-Host "  ❌ Failed to deploy ACM certificate in $Region" -ForegroundColor Red
        exit 1
    }

    # Get the regional cert ARN from stack output
    $regionalCertStackInfo = aws cloudformation describe-stacks `
        --stack-name $certStackRegional `
        --region $Region 2>$null | ConvertFrom-Json

    $regionalCertArn = ($regionalCertStackInfo.Stacks[0].Outputs | Where-Object { $_.OutputKey -eq "CertificateArn" }).OutputValue
    if (-not $regionalCertArn) {
        Write-Host "  ❌ Could not retrieve CertificateArn from stack: $certStackRegional" -ForegroundColor Red
        exit 1
    }
    Write-Host "  ✅ Regional cert ARN: $regionalCertArn" -ForegroundColor Green
}

# ============================================================================
# Step 5: Check for Existing Database Resources (to prevent collision errors)
# ============================================================================
Write-Host "`n[5/8] Checking for existing database resources..." -ForegroundColor Cyan

# Read parameter file and build base overrides
$paramContent = Get-Content $ParameterFile | ConvertFrom-Json
$paramOverrides = @()
foreach ($param in $paramContent) {
    $paramOverrides += "$($param.ParameterKey)=$($param.ParameterValue)"
}

$ParamGroupName = "smart-atp-$ClientName-parameter-group"
$DBInstanceId   = "ecssmartatp${ClientName}prod"

# Check Parameter Group
$paramGroupResult = aws rds describe-db-parameter-groups `
    --db-parameter-group-name $ParamGroupName `
    --region $Region 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "  ✅ Found existing DB Parameter Group: $ParamGroupName" -ForegroundColor Green
    $paramOverrides += "ExistingParameterGroupName=$ParamGroupName"
} else {
    Write-Host "  ℹ️  No existing DB Parameter Group found - will create new" -ForegroundColor Gray
}

# Check RDS Instance
$dbInstanceResult = aws rds describe-db-instances `
    --db-instance-identifier $DBInstanceId `
    --region $Region 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "  ✅ Found existing RDS Instance: $DBInstanceId" -ForegroundColor Green
    $paramOverrides += "ExistingDBInstanceIdentifier=$DBInstanceId"
    try {
        $dbData    = $dbInstanceResult | ConvertFrom-Json
        $dbEndpoint = $dbData.DBInstances[0].Endpoint.Address
        $paramOverrides += "ExistingRdsEndpoint=$dbEndpoint"
        Write-Host "     Endpoint: $dbEndpoint" -ForegroundColor Gray
    } catch {
        Write-Host "     Warning: Could not retrieve endpoint from existing DB" -ForegroundColor Yellow
    }
} else {
    Write-Host "  ℹ️  No existing RDS Instance found - will create new" -ForegroundColor Gray
}

# Inject both certificate ARNs resolved from pre-deployment cert stacks
$paramOverrides += "CloudFrontCertificateArn=$cloudFrontCertArn"
$paramOverrides += "RegionalCertificateArn=$regionalCertArn"
Write-Host "  Injected CloudFrontCertificateArn: $cloudFrontCertArn" -ForegroundColor Gray
Write-Host "  Injected RegionalCertificateArn  : $regionalCertArn" -ForegroundColor Gray

$paramString = $paramOverrides -join " "

# ============================================================================
# Step 6: Check if stack exists
# ============================================================================
Write-Host "`n[6/8] Checking stack status..." -ForegroundColor Cyan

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
Write-Host "`n[7/8] Deployment confirmation..." -ForegroundColor Cyan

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
Write-Host "`n[8/8] Deploying infrastructure stack...`n" -ForegroundColor Cyan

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
    
    # $paramOverrides and $paramString were already built in Step 5 (DB check)
    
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
