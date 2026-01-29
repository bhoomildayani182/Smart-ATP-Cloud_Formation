# Check Stack Failure Details

$StackName = "smart-atp-adaptscaletechnologies"
$Region = "us-east-1"

Write-Host "`nChecking stack failure details...`n" -ForegroundColor Cyan

# Get stack status
$stack = aws cloudformation describe-stacks --stack-name $StackName --region $Region 2>$null | ConvertFrom-Json
if ($stack) {
    Write-Host "Stack Status: $($stack.Stacks[0].StackStatus)" -ForegroundColor Yellow
    Write-Host "Stack Status Reason: $($stack.Stacks[0].StackStatusReason)`n" -ForegroundColor Yellow
}

# Get failed events
Write-Host "Recent Failed Events:" -ForegroundColor Red
$events = aws cloudformation describe-stack-events --stack-name $StackName --region $Region --max-items 50 2>$null | ConvertFrom-Json

$failedEvents = $events.StackEvents | Where-Object { 
    $_.ResourceStatus -match "FAILED" -or $_.ResourceStatus -match "ROLLBACK"
} | Select-Object -First 10

foreach ($event in $failedEvents) {
    Write-Host "`n[$($event.Timestamp)]" -ForegroundColor Gray
    Write-Host "  Resource: $($event.LogicalResourceId)" -ForegroundColor White
    Write-Host "  Status: $($event.ResourceStatus)" -ForegroundColor Red
    if ($event.ResourceStatusReason) {
        Write-Host "  Reason: $($event.ResourceStatusReason)" -ForegroundColor Yellow
    }
}
