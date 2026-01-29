# ============================================================================
# Smart ATP - Cleanup Root Stack
# ============================================================================
# This script safely deletes the entire root stack and all nested stacks
# WARNING: This will delete ALL resources created by the stack
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "default",

    [Parameter(Mandatory=$false)]
    [switch]$Force = $false
)

$ErrorActionPreference = "Stop"

# AWS Configuration
if ($Profile) { $env:AWS_PROFILE = $Profile }

$StackName = "smart-atp-$ClientName"

Write-Host "`n========================================" -ForegroundColor Red
Write-Host "  ⚠️  STACK DELETION WARNING ⚠️" -ForegroundColor Red
Write-Host "========================================`n" -ForegroundColor Red

Write-Host "This will DELETE the following stack and ALL its resources:" -ForegroundColor Yellow
Write-Host "  Stack: $StackName" -ForegroundColor White
Write-Host "  Region: $Region" -ForegroundColor White

# Check if stack exists
$stackInfo = aws cloudformation describe-stacks `
    --stack-name $StackName `
    --region $Region 2>$null

if (-not $stackInfo) {
    Write-Host "`n❌ Stack not found: $StackName" -ForegroundColor Red
    exit 1
}

$stack = ($stackInfo | ConvertFrom-Json).Stacks[0]

Write-Host "`nStack Details:" -ForegroundColor Cyan
Write-Host "  Status: $($stack.StackStatus)" -ForegroundColor White
Write-Host "  Created: $($stack.CreationTime)" -ForegroundColor White

# Get nested stacks
$resources = aws cloudformation list-stack-resources `
    --stack-name $StackName `
    --region $Region | ConvertFrom-Json

$nestedStacks = $resources.StackResourceSummaries | Where-Object { $_.ResourceType -eq "AWS::CloudFormation::Stack" }

Write-Host "`nNested Stacks to be deleted:" -ForegroundColor Yellow
foreach ($nestedStack in $nestedStacks) {
    Write-Host "  - $($nestedStack.LogicalResourceId)" -ForegroundColor Gray
}

Write-Host "`n⚠️  WARNING: This action cannot be undone!" -ForegroundColor Red
Write-Host "Resources that will be deleted:" -ForegroundColor Yellow
Write-Host "  - VPC and all networking resources" -ForegroundColor White
Write-Host "  - RDS database (with all data)" -ForegroundColor White
Write-Host "  - ECS services and tasks" -ForegroundColor White
Write-Host "  - Load balancers" -ForegroundColor White
Write-Host "  - S3 buckets (if empty)" -ForegroundColor White
Write-Host "  - CloudFront distribution" -ForegroundColor White
Write-Host "  - All other AWS resources" -ForegroundColor White

if (-not $Force) {
    Write-Host "`nType the stack name to confirm deletion: " -NoNewline -ForegroundColor Red
    $confirmation = Read-Host
    
    if ($confirmation -ne $StackName) {
        Write-Host "`nDeletion cancelled - confirmation did not match" -ForegroundColor Yellow
        exit 0
    }
}

Write-Host "`nDeleting stack..." -ForegroundColor Yellow

aws cloudformation delete-stack `
    --stack-name $StackName `
    --region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Failed to initiate stack deletion" -ForegroundColor Red
    exit 1
}

Write-Host "✅ Stack deletion initiated" -ForegroundColor Green
Write-Host "`nMonitoring deletion progress...`n" -ForegroundColor Cyan

# Monitor deletion
$seenEvents = @{}
$completed = $false

while (-not $completed) {
    Start-Sleep -Seconds 5
    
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
                
                $icon = switch -Wildcard ($status) {
                    "*COMPLETE" { "✅" }
                    "*IN_PROGRESS" { "⏳" }
                    "*FAILED" { "❌" }
                    default { "ℹ️" }
                }
                
                $color = switch -Wildcard ($status) {
                    "*COMPLETE" { "Green" }
                    "*IN_PROGRESS" { "Yellow" }
                    "*FAILED" { "Red" }
                    default { "Gray" }
                }
                
                Write-Host "[$timestamp] $icon $resource - $status" -ForegroundColor $color
            }
        }
    }
    
    # Check if stack still exists
    $stackCheck = aws cloudformation describe-stacks `
        --stack-name $StackName `
        --region $Region 2>$null
    
    if (-not $stackCheck) {
        $completed = $true
        Write-Host "`n✅ Stack deleted successfully!" -ForegroundColor Green
    } else {
        $currentStatus = ($stackCheck | ConvertFrom-Json).Stacks[0].StackStatus
        if ($currentStatus -match "FAILED") {
            Write-Host "`n❌ Stack deletion failed!" -ForegroundColor Red
            Write-Host "Status: $currentStatus" -ForegroundColor Red
            exit 1
        }
    }
}

Write-Host ""
