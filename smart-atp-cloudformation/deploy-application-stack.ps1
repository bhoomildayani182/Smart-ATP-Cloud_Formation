# ============================================================================
# Smart ATP - Deploy Application Stack (Phase 2)
# ============================================================================
# This script deploys the application components including:
# - Database, ECS Cluster, Services, API Gateway, DNS, Pipeline, EventBridge
# PREREQUISITE: Infrastructure stack (Phase 1) must be deployed and Docker
# images must be pushed to ECR repositories
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$TemplateFile = "application-stack.yaml",

    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "default",

    [Parameter(Mandatory=$false)]
    [string]$ParameterFile = "",

    [Parameter(Mandatory=$false)]
    [string]$InfrastructureStackName = "",

    [Parameter(Mandatory=$false)]
    [switch]$CreateChangeSet = $false,

    [Parameter(Mandatory=$false)]
    [switch]$SkipValidation = $false
)

$ErrorActionPreference = "Stop"

# Clear AWS_PROFILE to use default credentials
$env:AWS_PROFILE = $null

# Determine parameter file
if (-not $ParameterFile) {
    $ParameterFile = "parameters\$ClientName.json"
}

# Determine infrastructure stack name
if (-not $InfrastructureStackName) {
    $InfrastructureStackName = "smart-atp-$ClientName-infrastructure"
}

# Stack name
$StackName = "smart-atp-$ClientName-application"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Smart ATP - Application Deployment" -ForegroundColor Cyan
Write-Host "  (Phase 2 of 2)" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Configuration:" -ForegroundColor Yellow
Write-Host "  Client: $ClientName" -ForegroundColor Gray
Write-Host "  Stack Name: $StackName" -ForegroundColor Gray
Write-Host "  Infrastructure Stack: $InfrastructureStackName" -ForegroundColor Gray
Write-Host "  Region: $Region" -ForegroundColor Gray
Write-Host "  Profile: $Profile" -ForegroundColor Gray
Write-Host "  Parameter File: $ParameterFile" -ForegroundColor Gray

# ============================================================================
# Step 1: Validate Prerequisites
# ============================================================================
Write-Host "`n[1/6] Validating prerequisites..." -ForegroundColor Cyan

# Check if parameter file exists
if (-not (Test-Path $ParameterFile)) {
    Write-Host "  ❌ Parameter file not found: $ParameterFile" -ForegroundColor Red
    Write-Host "`nAvailable parameter files:" -ForegroundColor Yellow
    Get-ChildItem "parameters\*.json" | ForEach-Object { Write-Host "  - $($_.Name)" -ForegroundColor Gray }
    exit 1
}
Write-Host "  ✅ Parameter file found" -ForegroundColor Green

# Check if template file exists
if (-not (Test-Path $TemplateFile)) {
    Write-Host "  ❌ Template file not found: $TemplateFile" -ForegroundColor Red
    exit 1
}
Write-Host "  ✅ Template file found: $TemplateFile" -ForegroundColor Green

# Check AWS credentials
$identity = aws sts get-caller-identity --region $Region 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "  ❌ AWS credentials not configured" -ForegroundColor Red
    exit 1
}
$accountId = ($identity | ConvertFrom-Json).Account
Write-Host "  ✅ AWS credentials valid (Account: $accountId)" -ForegroundColor Green

# ============================================================================
# Step 2: Validate Infrastructure Stack (Phase 1)
# ============================================================================
Write-Host "`n[2/6] Validating infrastructure stack..." -ForegroundColor Cyan

$infraStack = aws cloudformation describe-stacks `
    --stack-name $InfrastructureStackName `
    --region $Region 2>&1

if ($LASTEXITCODE -ne 0) {
    Write-Host "  ❌ Infrastructure stack not found: $InfrastructureStackName" -ForegroundColor Red
    Write-Host "`nPlease deploy the infrastructure stack first:" -ForegroundColor Yellow
    Write-Host "  ./deploy-infrastructure-stack.ps1 -ClientName $ClientName" -ForegroundColor Gray
    exit 1
}

$infraStackInfo = $infraStack | ConvertFrom-Json
$infraStatus = $infraStackInfo.Stacks[0].StackStatus

if ($infraStatus -notmatch "COMPLETE$") {
    Write-Host "  ❌ Infrastructure stack is not in a COMPLETE state: $infraStatus" -ForegroundColor Red
    Write-Host "`nPlease ensure infrastructure stack is successfully deployed." -ForegroundColor Yellow
    exit 1
}

Write-Host "  ✅ Infrastructure stack found and complete: $infraStatus" -ForegroundColor Green

# ============================================================================
# Step 3: Validate ECR Images (unless skipped)
# ============================================================================
if (-not $SkipValidation) {
    Write-Host "`n[3/6] Validating ECR images..." -ForegroundColor Cyan
    
    # Get ECR repository URIs from infrastructure stack outputs
    $outputs = $infraStackInfo.Stacks[0].Outputs
    $apiRepoUri = ($outputs | Where-Object { $_.OutputKey -eq "ApiRepositoryUri" }).OutputValue
    $reportRepoUri = ($outputs | Where-Object { $_.OutputKey -eq "ReportRepositoryUri" }).OutputValue
    $workerRepoUri = ($outputs | Where-Object { $_.OutputKey -eq "WorkerRepositoryUri" }).OutputValue
    
    $allImagesExist = $true
    
    # Check API repository
    if ($apiRepoUri) {
        $repoName = $apiRepoUri.Split('/')[1]
        $images = aws ecr describe-images --repository-name $repoName --region $Region 2>&1
        if ($LASTEXITCODE -eq 0) {
            $imageCount = ($images | ConvertFrom-Json).imageDetails.Count
            if ($imageCount -gt 0) {
                Write-Host "  ✅ API repository has $imageCount image(s)" -ForegroundColor Green
            } else {
                Write-Host "  ⚠️  API repository is empty" -ForegroundColor Yellow
                $allImagesExist = $false
            }
        } else {
            Write-Host "  ⚠️  Could not check API repository" -ForegroundColor Yellow
            $allImagesExist = $false
        }
    }
    
    # Check Report repository
    if ($reportRepoUri) {
        $repoName = $reportRepoUri.Split('/')[1]
        $images = aws ecr describe-images --repository-name $repoName --region $Region 2>&1
        if ($LASTEXITCODE -eq 0) {
            $imageCount = ($images | ConvertFrom-Json).imageDetails.Count
            if ($imageCount -gt 0) {
                Write-Host "  ✅ Report repository has $imageCount image(s)" -ForegroundColor Green
            } else {
                Write-Host "  ⚠️  Report repository is empty" -ForegroundColor Yellow
                $allImagesExist = $false
            }
        } else {
            Write-Host "  ⚠️  Could not check Report repository" -ForegroundColor Yellow
            $allImagesExist = $false
        }
    }
    
    # Check Worker repository
    if ($workerRepoUri) {
        $repoName = $workerRepoUri.Split('/')[1]
        $images = aws ecr describe-images --repository-name $repoName --region $Region 2>&1
        if ($LASTEXITCODE -eq 0) {
            $imageCount = ($images | ConvertFrom-Json).imageDetails.Count
            if ($imageCount -gt 0) {
                Write-Host "  ✅ Worker repository has $imageCount image(s)" -ForegroundColor Green
            } else {
                Write-Host "  ⚠️  Worker repository is empty" -ForegroundColor Yellow
                $allImagesExist = $false
            }
        } else {
            Write-Host "  ⚠️  Could not check Worker repository" -ForegroundColor Yellow
            $allImagesExist = $false
        }
    }
    
    if (-not $allImagesExist) {
        Write-Host "`n⚠️  WARNING: Some ECR repositories may be empty!" -ForegroundColor Yellow
        Write-Host "ECS services require Docker images to start successfully." -ForegroundColor Yellow
        Write-Host "`nTo skip this validation, use: -SkipValidation" -ForegroundColor Gray
        
        $continue = Read-Host "`nContinue anyway? (yes/no)"
        if ($continue -ne "yes") {
            Write-Host "Deployment cancelled" -ForegroundColor Yellow
            exit 0
        }
    }
} else {
    Write-Host "`n[3/6] Skipping ECR image validation..." -ForegroundColor Yellow
}

# ============================================================================
# Step 4: Check for Existing Database Resources (to prevent collision errors)
# ============================================================================
Write-Host "`n[4/8] Checking for existing database resources..." -ForegroundColor Cyan

# Read parameter file content first
$paramContent = Get-Content $ParameterFile | ConvertFrom-Json
$paramOverrides = @()
foreach ($param in $paramContent) {
    $paramOverrides += "$($param.ParameterKey)=$($param.ParameterValue)"
}
# Add infrastructure stack name
$paramOverrides += "InfrastructureStackName=$InfrastructureStackName"

$ParamGroupName = "smart-atp-$ClientName-parameter-group"
$DBInstanceId = "ecssmartatp${ClientName}prod"

# Check Parameter Group
$paramGroupResult = aws rds describe-db-parameter-groups --db-parameter-group-name $ParamGroupName --region $Region 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "  ✅ Found existing DB Parameter Group: $ParamGroupName" -ForegroundColor Green
    $paramOverrides += "ExistingParameterGroupName=$ParamGroupName"
}

# Check RDS Instance
$dbInstanceResult = aws rds describe-db-instances --db-instance-identifier $DBInstanceId --region $Region 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "  ✅ Found existing RDS Instance: $DBInstanceId" -ForegroundColor Green
    $paramOverrides += "ExistingDBInstanceIdentifier=$DBInstanceId"
    
    try {
        $dbData = $dbInstanceResult | ConvertFrom-Json
        $dbEndpoint = $dbData.DBInstances[0].Endpoint.Address
        $paramOverrides += "ExistingRdsEndpoint=$dbEndpoint"
        Write-Host "     Endpoint: $dbEndpoint" -ForegroundColor Gray
    } catch {
        Write-Host "     Warning: Could not retrieve endpoint from existing DB" -ForegroundColor Yellow
    }
}

$paramString = $paramOverrides -join " "

# ============================================================================
# Step 5: Validate Application Template
# ============================================================================
Write-Host "`n[5/7] Validating application template..." -ForegroundColor Cyan

$validation = aws cloudformation validate-template `
    --template-body file://$TemplateFile `
    --region $Region 2>&1

if ($LASTEXITCODE -ne 0) {
    Write-Host "  ❌ Application template validation failed" -ForegroundColor Red
    Write-Host $validation -ForegroundColor Red
    exit 1
}
Write-Host "  ✅ Template is valid" -ForegroundColor Green

# ============================================================================
# Step 7: Check if stack exists
# ============================================================================
Write-Host "`n[7/8] Checking stack status..." -ForegroundColor Cyan

$previousErrorAction = $ErrorActionPreference
$ErrorActionPreference = "Continue"

$stackExists = aws cloudformation describe-stacks `
    --stack-name $StackName `
    --region $Region 2>$null

$ErrorActionPreference = $previousErrorAction

$isUpdate = $false
# ... continue status check logic ...
if ($stackExists -and $LASTEXITCODE -eq 0) {
    $stackStatus = ($stackExists | ConvertFrom-Json).Stacks[0].StackStatus
    Write-Host "  Stack exists with status: $stackStatus" -ForegroundColor Yellow
    $isUpdate = $true
} else {
    Write-Host "  Stack does not exist - will create new stack" -ForegroundColor Yellow
}

# ============================================================================
# Step 7: Deployment confirmation
# ============================================================================
$currentDir = Get-Location
Write-Host "`n[7/7] Deployment confirmation..." -ForegroundColor Cyan

if ($isUpdate) {
    Write-Host "`n⚠️  WARNING: This will UPDATE the existing application stack!" -ForegroundColor Yellow
    Write-Host "  Stack: $StackName" -ForegroundColor Yellow
    Write-Host "  Current Status: $stackStatus" -ForegroundColor Yellow
} else {
    Write-Host "`nThis will CREATE a new application stack:" -ForegroundColor Yellow
    Write-Host "  Stack: $StackName" -ForegroundColor Yellow
}

Write-Host "`nEstimated deployment time: 20-30 minutes" -ForegroundColor Gray

$confirm = Read-Host "`nProceed with deployment? (yes/no)"
if ($confirm -ne "yes") {
    Write-Host "Deployment cancelled" -ForegroundColor Yellow
    exit 0
}

# ============================================================================
# Step 8: Deploy Stack
# ============================================================================
Write-Host "`n[8/8] Deploying application stack...`n" -ForegroundColor Cyan

if ($CreateChangeSet) {
    # Change Set logic using packaged template
    $changeSetName = "changeset-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    Write-Host "Creating change set: $changeSetName" -ForegroundColor Cyan
    
    aws cloudformation create-change-set `
        --stack-name $StackName `
        --change-set-name $changeSetName `
        --template-body file://$TemplateFile `
        --parameter-overrides @($paramString -split " ") `
        --capabilities CAPABILITY_NAMED_IAM `
        --region $Region
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "`n❌ Change set creation failed" -ForegroundColor Red
        exit 1
    }
    Write-Host "`n✅ Change set created: $changeSetName" -ForegroundColor Green
    
} else {
    $startTime = Get-Date

    Write-Host "Starting deployment in background with event monitoring...`n" -ForegroundColor Green
    
    # Start deployment in background
    $deployJob = Start-Job -ScriptBlock {
        param($stackName, $templatePath, $paramArray, $region, $workingDir, $s3Bucket)
        
        Set-Location $workingDir
        
        # Use array splatting with @Params
        aws cloudformation deploy `
            --stack-name $stackName `
            --template-file $templatePath `
            --parameter-overrides $paramArray `
            --s3-bucket $s3Bucket `
            --capabilities CAPABILITY_NAMED_IAM `
            --region $region `
            --no-fail-on-empty-changeset 2>&1
            
    } -ArgumentList $StackName, $TemplateFile, ($paramString -split " "), $Region, $currentDir.Path, "smart-atp-$ClientName-cfn-templates"
    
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
        
        # Try to get stack events
        $events = aws cloudformation describe-stack-events `
            --stack-name $StackName `
            --region $Region `
            --max-items 20 2>$null | ConvertFrom-Json
        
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
                        "*COMPLETE" { "✅" }
                        "*IN_PROGRESS" { "⏳" }
                        "*FAILED" { "❌" }
                        "*ROLLBACK*" { "🔄" }
                        default { "ℹ️" }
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
            $stackInfo = aws cloudformation describe-stacks `
                --stack-name $StackName `
                --region $Region 2>$null | ConvertFrom-Json
            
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
            
            Write-Host "`n✅ Application deployment completed successfully!" -ForegroundColor Green
            
            Write-Host "`n========================================" -ForegroundColor Green
            Write-Host "  🎉 DEPLOYMENT COMPLETE!" -ForegroundColor Green
            Write-Host "========================================`n" -ForegroundColor Green
            
            Write-Host "Both infrastructure and application stacks are now deployed." -ForegroundColor White
            Write-Host "`nNext steps:" -ForegroundColor Yellow
            Write-Host "  1. Upload frontend files to S3" -ForegroundColor White
            Write-Host "  2. Update Secrets Manager with application secrets" -ForegroundColor White
            Write-Host "  3. Configure EventBridge API key" -ForegroundColor White
            Write-Host "  4. Verify deployment with health checks" -ForegroundColor White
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
