# Check Database Stack Failure Details

$Region = "us-east-1"

Write-Host "`nFinding DatabaseStack..." -ForegroundColor Cyan

# Find the database stack
$stacks = aws cloudformation list-stacks --region $Region --stack-status-filter CREATE_FAILED ROLLBACK_COMPLETE DELETE_IN_PROGRESS 2>$null | ConvertFrom-Json

$dbStack = $stacks.StackSummaries | Where-Object { $_.StackName -like "*DatabaseStack*" } | Select-Object -First 1

if ($dbStack) {
    Write-Host "Found: $($dbStack.StackName)`n" -ForegroundColor Yellow
    
    # Get events
    $events = aws cloudformation describe-stack-events --stack-name $dbStack.StackName --region $Region --max-items 20 2>$null | ConvertFrom-Json
    
    $failedEvents = $events.StackEvents | Where-Object { 
        $_.ResourceStatus -match "FAILED"
    } | Select-Object -First 5
    
    foreach ($event in $failedEvents) {
        Write-Host "[$($event.Timestamp)]" -ForegroundColor Gray
        Write-Host "  Resource: $($event.LogicalResourceId)" -ForegroundColor White
        Write-Host "  Type: $($event.ResourceType)" -ForegroundColor Cyan
        Write-Host "  Status: $($event.ResourceStatus)" -ForegroundColor Red
        if ($event.ResourceStatusReason) {
            Write-Host "  Reason: $($event.ResourceStatusReason)" -ForegroundColor Yellow
        }
        Write-Host ""
    }
} else {
    Write-Host "No DatabaseStack found in failed state" -ForegroundColor Yellow
}
