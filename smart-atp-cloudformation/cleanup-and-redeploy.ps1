# Delete Failed Stack and Redeploy

$StackName = "smart-atp-adaptscaletechnologies"
$Region = "us-east-1"
$ClientName = "adaptscaletechnologies"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Cleanup and Redeploy" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# Step 1: Delete failed stack
Write-Host "[1/3] Deleting failed stack..." -ForegroundColor Yellow
aws cloudformation delete-stack --stack-name $StackName --region $Region

Write-Host "  Waiting for stack deletion..." -ForegroundColor Gray
aws cloudformation wait stack-delete-complete --stack-name $StackName --region $Region

Write-Host "  ✅ Stack deleted`n" -ForegroundColor Green

# Step 2: Upload fixed templates
Write-Host "[2/3] Uploading fixed templates..." -ForegroundColor Yellow
& ".\upload-templates-to-s3.ps1"

# Step 3: Deploy again
Write-Host "`n[3/3] Starting deployment..." -ForegroundColor Yellow
Write-Host "Run this command to deploy:" -ForegroundColor Cyan
Write-Host "  .\deploy-root-stack.ps1 -ClientName '$ClientName'`n" -ForegroundColor White
