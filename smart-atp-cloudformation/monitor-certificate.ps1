# ============================================================================
# Monitor ACM Certificate Validation Status
# ============================================================================
# Run this script to check if your certificate is validated
# ============================================================================

$REGION = "us-east-1"
$certArn = "arn:aws:acm:us-east-1:129162862682:certificate/32840986-bbb5-4ea8-b043-9e330c57d85f"

Write-Host "`n========================================" -ForegroundColor Blue
Write-Host "ACM Certificate Validation Monitor" -ForegroundColor Blue
Write-Host "========================================`n" -ForegroundColor Blue

$cert = aws acm describe-certificate --certificate-arn $certArn --region $REGION --output json | ConvertFrom-Json

$overallStatus = $cert.Certificate.Status
Write-Host "Overall Certificate Status: $overallStatus" -ForegroundColor $(if ($overallStatus -eq 'ISSUED') { 'Green' } elseif ($overallStatus -eq 'PENDING_VALIDATION') { 'Yellow' } else { 'Red' })

Write-Host "`nDomain Validation Status:" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

$allValidated = $true
foreach ($domain in $cert.Certificate.DomainValidationOptions) {
    $status = $domain.ValidationStatus
    $color = if ($status -eq 'SUCCESS') { 'Green' } else { 'Yellow'; $allValidated = $false }
    
    $icon = if ($status -eq 'SUCCESS') { '[OK]' } else { '[  ]' }
    Write-Host "  $icon $($domain.DomainName)" -ForegroundColor $color
    Write-Host "       Status: $status" -ForegroundColor $color
}

Write-Host "`n========================================" -ForegroundColor Blue

if ($allValidated -and $overallStatus -eq 'ISSUED') {
    Write-Host "SUCCESS! Certificate is fully validated!" -ForegroundColor Green
    Write-Host "`nYou can now deploy CloudFront Distribution:" -ForegroundColor Cyan
    Write-Host "  cd d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation" -ForegroundColor White
    Write-Host "  .\deploy-module-05-cloudfront.ps1" -ForegroundColor White
} else {
    Write-Host "Certificate validation in progress..." -ForegroundColor Yellow
    Write-Host "`nThis can take 5-30 minutes" -ForegroundColor Gray
    Write-Host "`nRun this script again to check status:" -ForegroundColor Cyan
    Write-Host "  .\monitor-certificate.ps1" -ForegroundColor White
}

Write-Host "`n========================================`n" -ForegroundColor Blue
