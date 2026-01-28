# test-eventbridge.ps1
# Test EventBridge rules with dynamic parameters

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$EventType = "PatientUpdate",
    [string]$PatientId = "12345",
    [string]$UpdateType = "status_change"
)

$ErrorActionPreference = "Stop"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Testing EventBridge Rules" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# Get current timestamp
$timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

# Create event JSON dynamically
$eventJson = @"
[
  {
    "Source": "smart-atp",
    "DetailType": "$EventType",
    "Detail": "{\"clientName\":\"$ClientName\",\"patientId\":\"$PatientId\",\"updateType\":\"$UpdateType\",\"timestamp\":\"$timestamp\"}",
    "EventBusName": "default"
  }
]
"@

Write-Host "Event Details:" -ForegroundColor Yellow
Write-Host "  Client: $ClientName" -ForegroundColor Gray
Write-Host "  Event Type: $EventType" -ForegroundColor Gray
Write-Host "  Patient ID: $PatientId" -ForegroundColor Gray
Write-Host "  Update Type: $UpdateType" -ForegroundColor Gray
Write-Host "  Timestamp: $timestamp" -ForegroundColor Gray

# Send event to EventBridge
Write-Host "`nSending event to EventBridge..." -ForegroundColor Yellow

$eventJson | Out-File -FilePath "temp-event.json" -Encoding UTF8

aws events put-events --entries file://temp-event.json --region $Region

if ($LASTEXITCODE -eq 0) {
    Write-Host "  [OK] Event sent successfully!" -ForegroundColor Green
} else {
    Write-Host "  [ERROR] Failed to send event" -ForegroundColor Red
    exit 1
}

# Cleanup temp file
Remove-Item "temp-event.json" -ErrorAction SilentlyContinue

Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Check CloudWatch Logs for ECS task executions" -ForegroundColor White
Write-Host "  2. View EventBridge metrics in AWS Console" -ForegroundColor White
Write-Host ""
