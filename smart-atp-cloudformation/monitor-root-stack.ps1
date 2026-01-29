# ============================================================================
# Smart ATP - Monitor Root Stack Deployment
# ============================================================================
# This script monitors an ongoing root stack deployment
# Shows real-time status of all nested stacks
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "default"
)

$ErrorActionPreference = "Stop"

# AWS Configuration
if ($Profile) { $env:AWS_PROFILE = $Profile }

$StackName = "smart-atp-$ClientName"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Stack Deployment Monitor" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Monitoring: $StackName" -ForegroundColor Yellow
Write-Host "Region: $Region`n" -ForegroundColor Yellow

# Check if stack exists
$stackInfo = aws cloudformation describe-stacks `
    --stack-name $StackName `
    --region $Region 2>$null

if (-not $stackInfo) {
    Write-Host "❌ Stack not found: $StackName" -ForegroundColor Red
    exit 1
}

$stack = ($stackInfo | ConvertFrom-Json).Stacks[0]
$currentStatus = $stack.StackStatus

Write-Host "Current Status: $currentStatus`n" -ForegroundColor Cyan

# Get all nested stacks
$resources = aws cloudformation list-stack-resources `
    --stack-name $StackName `
    --region $Region | ConvertFrom-Json

$nestedStacks = $resources.StackResourceSummaries | Where-Object { $_.ResourceType -eq "AWS::CloudFormation::Stack" }

Write-Host "Nested Stacks Status:" -ForegroundColor Cyan
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Gray

foreach ($nestedStack in $nestedStacks) {
    $status = $nestedStack.ResourceStatus
    $name = $nestedStack.LogicalResourceId
    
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
    
    Write-Host "$icon " -NoNewline -ForegroundColor $color
    Write-Host "$name".PadRight(40) -NoNewline -ForegroundColor White
    Write-Host $status -ForegroundColor $color
}

Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Gray

# Show recent events
Write-Host "`nRecent Events:" -ForegroundColor Cyan
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Gray

$events = aws cloudformation describe-stack-events `
    --stack-name $StackName `
    --region $Region `
    --max-items 10 | ConvertFrom-Json

foreach ($evt in $events.StackEvents) {
    $timestamp = Get-Date $evt.Timestamp -Format "HH:mm:ss"
    $status = $evt.ResourceStatus
    $resource = $evt.LogicalResourceId
    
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
    
    Write-Host "[$timestamp] $icon $resource" -ForegroundColor $color
    if ($evt.ResourceStatusReason) {
        Write-Host "           $($evt.ResourceStatusReason)" -ForegroundColor Gray
    }
}

Write-Host ""
