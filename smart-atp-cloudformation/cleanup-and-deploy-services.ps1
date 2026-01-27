# cleanup-and-deploy-services.ps1
# Delete failed service stacks and redeploy

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$EcsSecurityGroup = "sg-0deb116f503ccfbed"
)

Write-Host "`n=== Cleaning Up Failed Stacks ===" -ForegroundColor Cyan

# Check and delete failed stacks
$serviceStacks = @(
    "smart-atp-$ClientName-api-service",
    "smart-atp-$ClientName-report-service",
    "smart-atp-$ClientName-worker-service"
)

foreach ($stack in $serviceStacks) {
    Write-Host "`nChecking $stack..." -ForegroundColor Yellow
    
    $status = aws cloudformation describe-stacks `
        --stack-name $stack `
        --region $Region `
        --query "Stacks[0].StackStatus" `
        --output text 2>$null
    
    if ($status) {
        Write-Host "  Current status: $status" -ForegroundColor Cyan
        
        if ($status -match "ROLLBACK|FAILED") {
            Write-Host "  Deleting failed stack..." -ForegroundColor Yellow
            aws cloudformation delete-stack --stack-name $stack --region $Region
            
            Write-Host "  Waiting for deletion..." -ForegroundColor Yellow
            aws cloudformation wait stack-delete-complete --stack-name $stack --region $Region 2>$null
            
            if ($LASTEXITCODE -eq 0) {
                Write-Host "  [OK] Stack deleted" -ForegroundColor Green
            } else {
                Write-Host "  [WARNING] Delete may still be in progress" -ForegroundColor Yellow
            }
        } elseif ($status -match "DELETE_IN_PROGRESS") {
            Write-Host "  [INFO] Stack is already being deleted" -ForegroundColor Cyan
        } else {
            Write-Host "  [INFO] Stack exists with status: $status" -ForegroundColor Cyan
        }
    } else {
        Write-Host "  [INFO] Stack does not exist" -ForegroundColor Gray
    }
}

Write-Host "`n=== Deploying Services ===" -ForegroundColor Cyan
Write-Host "Starting deployment in 3 seconds...`n" -ForegroundColor Yellow
Start-Sleep -Seconds 3

# Deploy services
.\deploy-services-simple.ps1 `
    -EcsSecurityGroup $EcsSecurityGroup `
    -ClientName $ClientName `
    -Region $Region `
    -Profile default
