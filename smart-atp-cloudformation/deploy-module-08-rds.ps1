#!/usr/bin/env pwsh
# ============================================================================
# Smart ATP - Module 08: RDS Database Deployment Script
# ============================================================================
# This script deploys the RDS module along with all required dependencies:
#   1. Networking (VPC, Subnets, Security Groups)
#   2. Secrets Manager (DB Password)
#   3. Parameter Group
#   4. RDS MySQL Instance
#
# Usage: .\deploy-module-08-rds.ps1 -ClientName "gujaratyoga" [-Profile "myprofile"] [-SkipNetworking]
# ============================================================================

param(
    [Parameter(Mandatory=$true)]
    [string]$ClientName,
    
    [Parameter(Mandatory=$false)]
    [string]$Profile = "smart",
    
    [Parameter(Mandatory=$false)]
    [string]$VpcCIDR = "10.0.0.0/16",
    
    [Parameter(Mandatory=$false)]
    [string]$DBInstanceClass = "db.t3.micro",
    
    [Parameter(Mandatory=$false)]
    [int]$DBAllocatedStorage = 20,
    
    [Parameter(Mandatory=$false)]
    [string]$EnableMultiAZ = "false",
    
    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",
    
    [switch]$SkipNetworking,
    [switch]$SkipSecrets,
    [switch]$SkipParameterGroup
)

$ClientName = $ClientName.Trim().ToLower()
Write-Host "ClientName: $ClientName" -ForegroundColor Green
if ($ClientName -notmatch '^[a-z0-9-]+$') {
    Write-Host "❌ Invalid ClientName: '$ClientName'" -ForegroundColor Red
    exit 1
}

$ErrorActionPreference = "Stop"

# ============================================================================
# Function: Monitor CloudFormation Stack Events in Real-Time
# ============================================================================
function Watch-StackEvents {
    param(
        [string]$StackName,
        [string]$Region,
        [int]$TimeoutMinutes = 30
    )
    
    $seenEvents = @{}
    $startTime = Get-Date
    $timeoutTime = $startTime.AddMinutes($TimeoutMinutes)
    
    Write-Host ""
    Write-Host "  📋 Live Stack Events:" -ForegroundColor Cyan
    Write-Host "  ─────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
    
    while ((Get-Date) -lt $timeoutTime) {
        # Get current stack status
        $stackInfo = aws cloudformation describe-stacks --stack-name $StackName --region $Region --output json 2>$null | ConvertFrom-Json
        
        if (-not $stackInfo) {
            Start-Sleep -Seconds 5
            continue
        }
        
        $stackStatus = $stackInfo.Stacks[0].StackStatus
        
        # Get recent events
        $events = aws cloudformation describe-stack-events --stack-name $StackName --region $Region --output json 2>$null | ConvertFrom-Json
        
        if ($events -and $events.StackEvents) {
            # Process events in reverse order (oldest first)
            $newEvents = $events.StackEvents | Sort-Object Timestamp
            
            foreach ($event in $newEvents) {
                $eventId = $event.EventId
                
                if (-not $seenEvents.ContainsKey($eventId)) {
                    $seenEvents[$eventId] = $true
                    
                    $timestamp = [DateTime]::Parse($event.Timestamp).ToString("HH:mm:ss")
                    $resource = $event.LogicalResourceId
                    $status = $event.ResourceStatus
                    $reason = if ($event.ResourceStatusReason) { " - $($event.ResourceStatusReason)" } else { "" }
                    
                    # Truncate resource name if too long
                    if ($resource.Length -gt 25) {
                        $resource = $resource.Substring(0, 22) + "..."
                    }
                    
                    # Color based on status
                    $color = switch -Wildcard ($status) {
                        "*COMPLETE" { "Green" }
                        "*IN_PROGRESS" { "Yellow" }
                        "*FAILED" { "Red" }
                        "*ROLLBACK*" { "Red" }
                        default { "White" }
                    }
                    
                    # Status indicator
                    $indicator = switch -Wildcard ($status) {
                        "*COMPLETE" { "✅" }
                        "*IN_PROGRESS" { "⏳" }
                        "*FAILED" { "❌" }
                        "*ROLLBACK*" { "🔄" }
                        default { "  " }
                    }
                    
                    Write-Host "  $indicator [$timestamp] " -NoNewline -ForegroundColor DarkGray
                    Write-Host "$($resource.PadRight(25)) " -NoNewline -ForegroundColor White
                    Write-Host "$status" -NoNewline -ForegroundColor $color
                    
                    if ($reason -and $status -like "*FAILED*") {
                        Write-Host ""
                        Write-Host "     └─ $reason" -ForegroundColor Red
                    } else {
                        Write-Host ""
                    }
                }
            }
        }
        
        # Check terminal states
        if ($stackStatus -eq "CREATE_COMPLETE" -or $stackStatus -eq "UPDATE_COMPLETE") {
            Write-Host "  ─────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
            return $true
        } elseif ($stackStatus -like "*FAILED*" -or $stackStatus -like "*ROLLBACK_COMPLETE*") {
            Write-Host "  ─────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
            return $false
        }
        
        Start-Sleep -Seconds 5
    }
    
    Write-Host "  ⚠️  Timeout reached after $TimeoutMinutes minutes" -ForegroundColor Yellow
    return $false
}

# ============================================================================
# Function: Check Stack Status and Cleanup if Failed
# ============================================================================
function Get-StackStatusOrCleanup {
    param(
        [string]$StackName,
        [string]$Region
    )
    
    $stackInfo = aws cloudformation describe-stacks --stack-name $StackName --region $Region --output json 2>$null | ConvertFrom-Json
    
    if (-not $stackInfo -or -not $stackInfo.Stacks -or $stackInfo.Stacks.Count -eq 0) {
        # Stack doesn't exist
        return "NOT_EXISTS"
    }
    
    $status = $stackInfo.Stacks[0].StackStatus
    
    # Check if stack is in a failed/rollback state that needs cleanup
    $failedStates = @(
        "ROLLBACK_COMPLETE",
        "ROLLBACK_FAILED", 
        "CREATE_FAILED",
        "DELETE_FAILED",
        "UPDATE_ROLLBACK_COMPLETE",
        "UPDATE_ROLLBACK_FAILED"
    )
    
    if ($failedStates -contains $status) {
        Write-Host "  ⚠️  Stack exists but in '$status' state. Deleting and recreating..." -ForegroundColor Yellow
        
        # Delete the failed stack
        aws cloudformation delete-stack --stack-name $StackName --region $Region 2>$null
        
        # Wait for deletion
        Write-Host "  Waiting for stack deletion..." -ForegroundColor Gray
        $deleteAttempt = 0
        $maxDeleteAttempts = 60
        
        while ($deleteAttempt -lt $maxDeleteAttempts) {
            $deleteAttempt++
            Start-Sleep -Seconds 5
            
            $checkStack = aws cloudformation describe-stacks --stack-name $StackName --region $Region 2>$null | ConvertFrom-Json
            
            if (-not $checkStack -or -not $checkStack.Stacks -or $checkStack.Stacks.Count -eq 0) {
                Write-Host "  ✅ Old stack deleted successfully" -ForegroundColor Green
                return "NOT_EXISTS"
            }
            
            $deleteStatus = $checkStack.Stacks[0].StackStatus
            if ($deleteStatus -eq "DELETE_COMPLETE") {
                Write-Host "  ✅ Old stack deleted successfully" -ForegroundColor Green
                return "NOT_EXISTS"
            } elseif ($deleteStatus -eq "DELETE_FAILED") {
                Write-Host "  ❌ Failed to delete old stack!" -ForegroundColor Red
                return "DELETE_FAILED"
            }
        }
        
        return "DELETE_TIMEOUT"
    }
    
    # Stack exists and is in a good state
    if ($status -eq "CREATE_COMPLETE" -or $status -eq "UPDATE_COMPLETE") {
        return "READY"
    }
    
    # Stack is in progress
    if ($status -like "*IN_PROGRESS*") {
        Write-Host "  ⏳ Stack is currently in progress ($status). Waiting..." -ForegroundColor Yellow
        $success = Watch-StackEvents -StackName $StackName -Region $Region -TimeoutMinutes 15
        if ($success) {
            return "READY"
        } else {
            return "FAILED"
        }
    }
    
    return $status
}

# ============================================================================
# AWS Profile Configuration
# ============================================================================
$ProfileArg = ""
if ($Profile -ne "") {
    $ProfileArg = "--profile $Profile"
    $env:AWS_PROFILE = $Profile
}

# Get current AWS identity
Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "AWS Configuration" -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan

try {
    $awsIdentity = aws sts get-caller-identity $ProfileArg --output json 2>$null | ConvertFrom-Json
    $awsProfile = if ($Profile -ne "") { $Profile } else { if ($env:AWS_PROFILE) { $env:AWS_PROFILE } else { "default" } }
    
    Write-Host "Profile: $awsProfile" -ForegroundColor Yellow
    Write-Host "Account ID: $($awsIdentity.Account)" -ForegroundColor White
    Write-Host "User/Role: $($awsIdentity.Arn)" -ForegroundColor White
} catch {
    Write-Host "⚠️  Could not get AWS identity. Check your credentials." -ForegroundColor Red
    Write-Host "Available profiles:" -ForegroundColor Yellow
    aws configure list-profiles
    exit 1
}

# Stack names
$NetworkingStackName = "smart-atp-$ClientName-networking"
$SecretsStackName = "smart-atp-$ClientName-secrets"
$ParamGroupStackName = "smart-atp-$ClientName-db-params"
$RdsStackName = "smart-atp-$ClientName-rds"

Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "Smart ATP - RDS Module Deployment" -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "Client: $ClientName" -ForegroundColor White
Write-Host "Region: $Region" -ForegroundColor White
Write-Host "DB Instance: $DBInstanceClass" -ForegroundColor White
Write-Host "Storage: ${DBAllocatedStorage}GB" -ForegroundColor White
Write-Host "Multi-AZ: $EnableMultiAZ" -ForegroundColor White
Write-Host "=============================================" -ForegroundColor Cyan

# ============================================================================
# Step 1: Deploy Networking (VPC, Subnets, Security Groups)
# ============================================================================
if (-not $SkipNetworking) {
    Write-Host "`n[1/4] Deploying Networking Stack..." -ForegroundColor Yellow
    
    # Check stack status and cleanup if needed
    $stackStatus = Get-StackStatusOrCleanup -StackName $NetworkingStackName -Region $Region
    
    if ($stackStatus -eq "READY") {
        Write-Host "  Networking stack already exists and is ready. Skipping..." -ForegroundColor Gray
    } elseif ($stackStatus -eq "NOT_EXISTS") {
        aws cloudformation create-stack `
            --stack-name $NetworkingStackName `
            --template-body file://01-networking/vpc.yaml `
            --parameters `
                ParameterKey=ClientName,ParameterValue=$ClientName `
                ParameterKey=VpcCIDR,ParameterValue=$VpcCIDR `
            --region $Region | Out-Null
        
        $success = Watch-StackEvents -StackName $NetworkingStackName -Region $Region -TimeoutMinutes 10
        
        if (-not $success) {
            Write-Host "  ❌ Networking stack failed!" -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "  ❌ Networking stack in unexpected state: $stackStatus" -ForegroundColor Red
        exit 1
    }
    Write-Host "  ✅ Networking stack ready" -ForegroundColor Green
} else {
    Write-Host "`n[1/4] Networking - SKIPPED (using existing)" -ForegroundColor Gray
}

# ============================================================================
# Step 2: Deploy Secrets Manager
# ============================================================================
if (-not $SkipSecrets) {
    Write-Host "`n[2/4] Deploying Secrets Manager Stack..." -ForegroundColor Yellow
    
    # Check stack status and cleanup if needed
    $stackStatus = Get-StackStatusOrCleanup -StackName $SecretsStackName -Region $Region
    
    if ($stackStatus -eq "READY") {
        Write-Host "  Secrets stack already exists and is ready. Skipping..." -ForegroundColor Gray
    } elseif ($stackStatus -eq "NOT_EXISTS") {
        aws cloudformation create-stack `
            --stack-name $SecretsStackName `
            --template-body file://07-secrets/secrets-manager.yaml `
            --parameters file://parameters/secret.json `
            --region $Region | Out-Null
        
        $success = Watch-StackEvents -StackName $SecretsStackName -Region $Region -TimeoutMinutes 5
        
        if (-not $success) {
            Write-Host "  ❌ Secrets stack failed!" -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "  ❌ Secrets stack in unexpected state: $stackStatus" -ForegroundColor Red
        exit 1
    }
    Write-Host "  ✅ Secrets stack ready" -ForegroundColor Green
} else {
    Write-Host "`n[2/4] Secrets Manager - SKIPPED (using existing)" -ForegroundColor Gray
}

# ============================================================================
# Step 3: Deploy Parameter Group
# ============================================================================
if (-not $SkipParameterGroup) {
    Write-Host "`n[3/4] Deploying Parameter Group Stack..." -ForegroundColor Yellow
    
    # Check stack status and cleanup if needed
    $stackStatus = Get-StackStatusOrCleanup -StackName $ParamGroupStackName -Region $Region
    
    if ($stackStatus -eq "READY") {
        Write-Host "  Parameter Group stack already exists and is ready. Skipping..." -ForegroundColor Gray
    } elseif ($stackStatus -eq "NOT_EXISTS") {
        aws cloudformation create-stack `
            --stack-name $ParamGroupStackName `
            --template-body file://08-database/parameter-group.yaml `
            --region $Region | Out-Null
        
        $success = Watch-StackEvents -StackName $ParamGroupStackName -Region $Region -TimeoutMinutes 5
        
        if (-not $success) {
            Write-Host "  ❌ Parameter Group stack failed!" -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "  ❌ Parameter Group stack in unexpected state: $stackStatus" -ForegroundColor Red
        exit 1
    }
    Write-Host "  ✅ Parameter Group stack ready" -ForegroundColor Green
} else {
    Write-Host "`n[3/4] Parameter Group - SKIPPED (using existing)" -ForegroundColor Gray
}

# ============================================================================
# Step 4: Get Outputs from Dependencies
# ============================================================================
Write-Host "`n[4/4] Deploying RDS Stack..." -ForegroundColor Yellow
Write-Host "  Gathering dependency outputs..." -ForegroundColor Gray

# Get Networking outputs
$VpcId = aws cloudformation describe-stacks --stack-name $NetworkingStackName --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='VpcId'].OutputValue" --output text
$PrivateSubnet1 = aws cloudformation describe-stacks --stack-name $NetworkingStackName --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='PrivateSubnet1'].OutputValue" --output text
$PrivateSubnet2 = aws cloudformation describe-stacks --stack-name $NetworkingStackName --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='PrivateSubnet2'].OutputValue" --output text
$RdsSecurityGroup = aws cloudformation describe-stacks --stack-name $NetworkingStackName --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='RdsSecurityGroup'].OutputValue" --output text

# Get Secrets output
$SecretArn = aws cloudformation describe-stacks --stack-name $SecretsStackName --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='SecretArn'].OutputValue" --output text

# Get Parameter Group output
$ParameterGroupName = aws cloudformation describe-stacks --stack-name $ParamGroupStackName --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='ParameterGroupName'].OutputValue" --output text

# Get DB Password from Secrets Manager
$SecretValue = aws secretsmanager get-secret-value --secret-id $SecretArn --region $Region --query "SecretString" --output text | ConvertFrom-Json
$MasterPassword = $SecretValue.DB_PASSWORD

Write-Host "  VPC ID: $VpcId" -ForegroundColor Gray
Write-Host "  Private Subnet 1: $PrivateSubnet1" -ForegroundColor Gray
Write-Host "  Private Subnet 2: $PrivateSubnet2" -ForegroundColor Gray
Write-Host "  RDS Security Group: $RdsSecurityGroup" -ForegroundColor Gray
Write-Host "  Parameter Group: $ParameterGroupName" -ForegroundColor Gray

# Check stack status and cleanup if needed
$stackStatus = Get-StackStatusOrCleanup -StackName $RdsStackName -Region $Region

if ($stackStatus -eq "READY") {
    Write-Host "  RDS stack already exists and is ready. Skipping creation..." -ForegroundColor Gray
} elseif ($stackStatus -eq "NOT_EXISTS") {
    # Deploy RDS
    Write-Host "  Creating RDS stack (this takes 10-20 minutes)..." -ForegroundColor Gray
    
    # Convert boolean to lowercase string for CloudFormation allowed values
    $MultiAZValue = $EnableMultiAZ.ToString().ToLower()

    aws cloudformation create-stack `
        --stack-name $RdsStackName `
        --template-body file://08-database/rds.yaml `
        --parameters `
            ParameterKey=ClientName,ParameterValue="adaptscaletechnologies" `
            ParameterKey=Environment,ParameterValue="production" `
            ParameterKey=DBInstanceClass,ParameterValue="db.t3.small" `
            ParameterKey=DBAllocatedStorage,ParameterValue=20 `
            ParameterKey=EnableMultiAZ,ParameterValue="false" `
            ParameterKey=VpcId,ParameterValue="vpc-01451bc6de24024f7" `
            ParameterKey=PrivateSubnet1,ParameterValue="subnet-00f3f01070b13fbbb" `
            ParameterKey=PrivateSubnet2,ParameterValue="subnet-02271d7bf7f5b6c92" `
            ParameterKey=RdsSecurityGroup,ParameterValue="sg-023a03a6790c71ea3" `
            ParameterKey=ParameterGroupName,ParameterValue="smartatpcustomerparametergroup" `
            ParameterKey=MasterPassword,ParameterValue="s4U9*;C1j7lwnj3NoU?Y-t6i|gnZg,mb" `
        --region $Region | Out-Null
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  ❌ RDS stack creation failed!" -ForegroundColor Red
        exit 1
    }
    
    $success = Watch-StackEvents -StackName $RdsStackName -Region $Region -TimeoutMinutes 30
    
    if (-not $success) {
        Write-Host "  ❌ RDS stack failed!" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "  ❌ RDS stack in unexpected state: $stackStatus" -ForegroundColor Red
    exit 1
}

Write-Host "  ✅ RDS stack ready" -ForegroundColor Green

# ============================================================================
# Show Results
# ============================================================================
Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "Deployment Complete!" -ForegroundColor Green
Write-Host "=============================================" -ForegroundColor Cyan

# Get RDS outputs
$RdsEndpoint = aws cloudformation describe-stacks --stack-name $RdsStackName --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='RdsEndpoint'].OutputValue" --output text
$RdsPort = aws cloudformation describe-stacks --stack-name $RdsStackName --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='RdsPort'].OutputValue" --output text

Write-Host "`nRDS Connection Details:" -ForegroundColor Yellow
Write-Host "  Endpoint: $RdsEndpoint" -ForegroundColor White
Write-Host "  Port: $RdsPort" -ForegroundColor White
Write-Host "  Database: smartatp" -ForegroundColor White
Write-Host "  Username: admin" -ForegroundColor White
Write-Host "  Password: Stored in Secrets Manager ($SecretArn)" -ForegroundColor White

Write-Host "`nStacks Deployed:" -ForegroundColor Yellow
Write-Host "  - $NetworkingStackName" -ForegroundColor White
Write-Host "  - $SecretsStackName" -ForegroundColor White
Write-Host "  - $ParamGroupStackName" -ForegroundColor White
Write-Host "  - $RdsStackName" -ForegroundColor White

Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "To cleanup all resources, run:" -ForegroundColor Yellow
Write-Host "  .\cleanup-module-08-rds.ps1 -ClientName $ClientName" -ForegroundColor White
Write-Host "=============================================" -ForegroundColor Cyan

