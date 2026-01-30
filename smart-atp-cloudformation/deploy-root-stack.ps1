# ============================================================================
# Smart ATP - Deploy Root Stack (Single Command Deployment)
# ============================================================================
# This script deploys the entire Smart ATP infrastructure using the root stack
# All 14 modules are deployed automatically with proper dependency management
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "default",

    [Parameter(Mandatory=$false)]
    [string]$ParameterFile = "",

    [Parameter(Mandatory=$false)]
    [switch]$SkipTemplateUpload = $false,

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
$StackName = "smart-atp-$ClientName"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Smart ATP - Root Stack Deployment" -ForegroundColor Cyan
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
Write-Host "`n[1/6] Validating prerequisites..." -ForegroundColor Cyan

# Check if parameter file exists
if (-not (Test-Path $ParameterFile)) {
    Write-Host "  ❌ Parameter file not found: $ParameterFile" -ForegroundColor Red
    Write-Host "`nAvailable parameter files:" -ForegroundColor Yellow
    Get-ChildItem "parameters\*.json" | ForEach-Object { Write-Host "  - $($_.Name)" -ForegroundColor Gray }
    exit 1
}
Write-Host "  ✅ Parameter file found" -ForegroundColor Green

# Check if root.yaml exists
if (-not (Test-Path "root.yaml")) {
    Write-Host "  ❌ root.yaml not found" -ForegroundColor Red
    exit 1
}
Write-Host "  ✅ Root template found" -ForegroundColor Green

# Check AWS credentials
$identity = aws sts get-caller-identity --region $Region 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "  ❌ AWS credentials not configured" -ForegroundColor Red
    exit 1
}
$accountId = ($identity | ConvertFrom-Json).Account
Write-Host "  ✅ AWS credentials valid (Account: $accountId)" -ForegroundColor Green

# ============================================================================
# Step 2: Validate Root Template
# ============================================================================
Write-Host "`n[2/5] Validating root template..." -ForegroundColor Cyan

$validation = aws cloudformation validate-template `
    --template-body file://root.yaml `
    --region $Region 2>&1

if ($LASTEXITCODE -ne 0) {
    Write-Host "  ❌ Root template validation failed" -ForegroundColor Red
    Write-Host $validation -ForegroundColor Red
    exit 1
}
Write-Host "  ✅ Root template is valid" -ForegroundColor Green

# ============================================================================
# Step 3: Check if stack exists
# ============================================================================
Write-Host "`n[3/5] Checking stack status..." -ForegroundColor Cyan

# Temporarily allow errors for this check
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
    Write-Host "`n⚠️  WARNING: This will UPDATE the existing stack!" -ForegroundColor Yellow
    Write-Host "  Stack: $StackName" -ForegroundColor Yellow
    Write-Host "  Current Status: $stackStatus" -ForegroundColor Yellow
} else {
    Write-Host "`nThis will CREATE a new stack:" -ForegroundColor Yellow
    Write-Host "  Stack: $StackName" -ForegroundColor Yellow
}

Write-Host "`nEstimated deployment time: 30-45 minutes" -ForegroundColor Gray

$confirm = Read-Host "`nProceed with deployment? (yes/no)"
if ($confirm -ne "yes") {
    Write-Host "Deployment cancelled" -ForegroundColor Yellow
    exit 0
}

# ============================================================================
# Step 5: Deploy Stack
# ============================================================================
Write-Host "`n[5/5] Deploying root stack..." -ForegroundColor Cyan
Write-Host "This will take 30-45 minutes...`n" -ForegroundColor Yellow

if ($CreateChangeSet) {
    # Create change set for review
    $changeSetName = "changeset-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    Write-Host "Creating change set: $changeSetName" -ForegroundColor Cyan
    
    aws cloudformation create-change-set `
        --stack-name $StackName `
        --change-set-name $changeSetName `
        --template-body file://root.yaml `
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
    # Deploy using 'aws cloudformation deploy' command with event monitoring
    # This command automatically handles create/update and waits for completion
    $startTime = Get-Date
    
    # Convert parameter file path to use forward slashes for cross-platform compatibility
    $paramFilePathUnix = $ParameterFile -replace '\\', '/'
    
    Write-Host "Starting deployment in background with event monitoring...`n" -ForegroundColor Green
    
    # Start deployment in background
    $deployJob = Start-Job -ScriptBlock {
        param($stackName, $paramFile, $region)
        aws cloudformation deploy `
            --stack-name $stackName `
            --template-file root.yaml `
            --parameter-overrides file://$paramFile `
            --capabilities CAPABILITY_NAMED_IAM `
            --region $region `
            --no-fail-on-empty-changeset 2>&1
    } -ArgumentList $StackName, $paramFilePathUnix, $Region
    
    # Wait a moment for deployment to start
    Start-Sleep -Seconds 3
    
    # Monitor deployment events
    $seenEvents = @{}
    $completed = $false
    
    while (-not $completed) {
        # Check if deployment job is still running
        $jobState = $deployJob.State
        
        # Get stack events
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
        
        # Check if job completed
        if ($jobState -eq "Completed" -or $jobState -eq "Failed") {
            # Get final stack status
            $stackInfo = aws cloudformation describe-stacks `
                --stack-name $StackName `
                --region $Region 2>$null | ConvertFrom-Json
            
            if ($stackInfo) {
                $currentStatus = $stackInfo.Stacks[0].StackStatus
                
                if ($currentStatus -match "COMPLETE$" -or $currentStatus -match "FAILED$") {
                    $completed = $true
                }
            }
        }
        
        if (-not $completed) {
            Start-Sleep -Seconds 5
        }
    }
    
    # Wait for job to complete and get result
    $deployResult = Receive-Job -Job $deployJob -Wait
    $deployExitCode = if ($deployJob.State -eq "Completed") { 0 } else { 1 }
    Remove-Job -Job $deployJob
    
    $endTime = Get-Date
    $duration = $endTime - $startTime
    
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "  Deployment Finished" -ForegroundColor Cyan
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    Write-Host "Duration: $($duration.ToString('hh\:mm\:ss'))" -ForegroundColor Gray
    
    # Get final stack information
    $stackInfo = aws cloudformation describe-stacks `
        --stack-name $StackName `
        --region $Region 2>$null | ConvertFrom-Json
    
    if ($stackInfo) {
        $currentStatus = $stackInfo.Stacks[0].StackStatus
        
        if ($currentStatus -match "COMPLETE") {
            Write-Host "Final Status: $currentStatus" -ForegroundColor Green
            
            # Display outputs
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
            } else {
                Write-Host "  No outputs defined" -ForegroundColor Gray
            }
            
            Write-Host "`n✅ Deployment completed successfully!" -ForegroundColor Green
            
            Write-Host "`nNext Steps:" -ForegroundColor Yellow
            Write-Host "  1. Push Docker images to ECR" -ForegroundColor White
            Write-Host "  2. Update Secrets Manager with application secrets" -ForegroundColor White
            Write-Host "  3. Upload frontend to S3" -ForegroundColor White
            Write-Host "  4. Configure EventBridge API key" -ForegroundColor White
            Write-Host "  5. Verify deployment with health checks" -ForegroundColor White
            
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
        Write-Host "`nCloudFormation console:" -ForegroundColor Yellow
        Write-Host "  https://console.aws.amazon.com/cloudformation/home?region=$Region#/stacks" -ForegroundColor Gray
        exit 1
    }
}

Write-Host ""
