# ============================================================================
# Smart ATP - Complete Deployment Script (Final)
# ============================================================================
# This script handles the entire deployment process with proper dependencies
# ============================================================================

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1"
)

$ErrorActionPreference = "Stop"
$StackName = "smart-atp-$ClientName"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Smart ATP - Complete Deployment" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# 1. Clear AWS Profile to avoid conflicts
$env:AWS_PROFILE = $null

# ============================================================================
# Step 1: Check and clean existing stack
# ============================================================================
Write-Host "[1/4] Checking existing stack..." -ForegroundColor Yellow

$stackStatus = aws cloudformation describe-stacks --stack-name $StackName --region $Region --query 'Stacks[0].StackStatus' --output text 2>$null

if ($stackStatus) {
    Write-Host "  Found stack in status: $stackStatus" -ForegroundColor Yellow
    
    if ($stackStatus -match "ROLLBACK|FAILED") {
        Write-Host "  Stack is in failed state. Deleting..." -ForegroundColor Red
        aws cloudformation delete-stack --stack-name $StackName --region $Region
        
        Write-Host "  Waiting for deletion (this takes a few minutes)..." -ForegroundColor Yellow
        aws cloudformation wait stack-delete-complete --stack-name $StackName --region $Region
        Write-Host "  ✅ Stack deleted" -ForegroundColor Green
    }
} else {
    Write-Host "  No existing stack found (clean slate)" -ForegroundColor Green
}

# ============================================================================
# Step 2: Upload templates to S3
# ============================================================================
Write-Host "`n[2/4] Uploading templates to S3..." -ForegroundColor Yellow
& ".\upload-templates-to-s3.ps1"

if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Template upload failed" -ForegroundColor Red
    exit 1
}

# ============================================================================
# Step 3: Deploy root stack
# ============================================================================
Write-Host "`n[3/4] Deploying root stack..." -ForegroundColor Yellow

$paramFile = "parameters\$ClientName.json"

aws cloudformation create-stack `
    --stack-name $StackName `
    --template-body file://root.yaml `
    --parameters file://$paramFile `
    --capabilities CAPABILITY_NAMED_IAM `
    --region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Stack creation failed" -ForegroundColor Red
    exit 1
}

Write-Host "  ✅ Stack creation initiated" -ForegroundColor Green

# ============================================================================
# Step 4: Monitor deployment
# ============================================================================
Write-Host "`n[4/4] Monitoring deployment..." -ForegroundColor Yellow
Write-Host "  (Press Ctrl+C to stop monitoring, deployment will continue in background)" -ForegroundColor Gray

$completed = $false
$seenEvents = @{}

while (-not $completed) {
    Start-Sleep -Seconds 10
    
    $stackInfo = aws cloudformation describe-stacks --stack-name $StackName --region $Region 2>$null | ConvertFrom-Json
    if (-not $stackInfo) { continue }
    
    $status = $stackInfo.Stacks[0].StackStatus
    
    # Show recent events
    $events = aws cloudformation describe-stack-events --stack-name $StackName --region $Region --max-items 20 2>$null | ConvertFrom-Json
    if ($events.StackEvents) {
        $events.StackEvents | Sort-Object Timestamp | ForEach-Object {
            if (-not $seenEvents[$_.EventId]) {
                $seenEvents[$_.EventId] = $true
                $color = if ($_.ResourceStatus -match "FAILED") { "Red" } 
                        elseif ($_.ResourceStatus -match "COMPLETE") { "Green" } 
                        else { "Gray" }
                
                Write-Host "[$($_.ResourceStatus)] $($_.LogicalResourceId)" -ForegroundColor $color
                if ($_.ResourceStatusReason) { Write-Host "  - $($_.ResourceStatusReason)" -ForegroundColor DarkGray }
            }
        }
    }
    
    if ($status -match "COMPLETE$" -or $status -match "FAILED$") {
        $completed = $true
        Write-Host "`nFinal Status: $status" -ForegroundColor $(if ($status -match "COMPLETE") { "Green" } else { "Red" })
    }
}
