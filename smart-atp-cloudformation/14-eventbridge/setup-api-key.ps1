# setup-api-key.ps1
# Generate and store API key in AWS Secrets Manager

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$ApiKey = ""
)

$ErrorActionPreference = "Stop"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  API Key Setup for EventBridge" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# Generate API key if not provided
if ([string]::IsNullOrEmpty($ApiKey)) {
    Write-Host "Generating secure API key..." -ForegroundColor Yellow
    
    # Generate a secure random API key (32 characters)
    $bytes = New-Object byte[] 32
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    $ApiKey = [Convert]::ToBase64String($bytes)
    
    Write-Host "  [OK] API key generated" -ForegroundColor Green
}

$secretName = "prod/SmartATP/$ClientName/apikey"

Write-Host "`nStoring API key in Secrets Manager..." -ForegroundColor Yellow
Write-Host "  Secret Name: $secretName" -ForegroundColor Gray

# Check if secret already exists
$secretExists = $false
try {
    aws secretsmanager describe-secret --secret-id $secretName --region $Region 2>$null
    if ($LASTEXITCODE -eq 0) {
        $secretExists = $true
    }
} catch {
    $secretExists = $false
}

if ($secretExists) {
    Write-Host "  Secret already exists, updating..." -ForegroundColor Yellow
    
    aws secretsmanager update-secret `
        --secret-id $secretName `
        --secret-string $ApiKey `
        --region $Region
} else {
    Write-Host "  Creating new secret..." -ForegroundColor Yellow
    
    aws secretsmanager create-secret `
        --name $secretName `
        --description "API key for Smart ATP EventBridge API destinations" `
        --secret-string $ApiKey `
        --region $Region
}

if ($LASTEXITCODE -eq 0) {
    Write-Host "  [OK] API key stored successfully!" -ForegroundColor Green
} else {
    Write-Host "  [ERROR] Failed to store API key" -ForegroundColor Red
    exit 1
}

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "  API Key Setup Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Green

Write-Host "API Key Details:" -ForegroundColor Cyan
Write-Host "  Secret Name: $secretName" -ForegroundColor White
Write-Host "  API Key: $ApiKey" -ForegroundColor White
Write-Host "`n  [IMPORTANT] Save this API key securely!" -ForegroundColor Yellow
Write-Host "  You'll need it to configure your application endpoints." -ForegroundColor Yellow

Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Configure your API endpoints to validate this API key" -ForegroundColor White
Write-Host "  2. Redeploy EventBridge to enable API destinations:" -ForegroundColor White
Write-Host "     cd .." -ForegroundColor Gray
Write-Host "     .\deploy-module-14-eventbridge.ps1" -ForegroundColor Gray
Write-Host ""
