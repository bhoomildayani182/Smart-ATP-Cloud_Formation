# ============================================================================
# Master Update Script: CloudFront & S3 Stack Updates
# ============================================================================
# Orchestrates updates to Module 04 (S3) and Module 05 (CloudFront)
# Runs in sequence to ensure proper dependency handling
# ============================================================================

$ErrorActionPreference = "Stop"

Write-Host "`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  CloudFront Distribution & S3 Security Updates                 ║" -ForegroundColor Cyan
Write-Host "║  Implementing OAC, SPA Error Handling, and Security Hardening  ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan

Write-Host "`nThis script will update the following stacks:" -ForegroundColor Yellow
Write-Host "  1. Module 04: S3 Buckets (Block public access)" -ForegroundColor White
Write-Host "  2. Module 05A: CloudFront Function (Path rewriting)" -ForegroundColor White
Write-Host "  3. Module 05B: CloudFront Distribution (OAC + SPA routing)" -ForegroundColor White

Write-Host "`nEstimated total time: 20-35 minutes" -ForegroundColor Yellow

# Ask for confirmation
Write-Host "`nDo you want to proceed? (Y/N): " -ForegroundColor Cyan -NoNewline
$confirmation = Read-Host

if ($confirmation -ne 'Y' -and $confirmation -ne 'y') {
    Write-Host "`nUpdate cancelled by user." -ForegroundColor Yellow
    exit 0
}

$totalStartTime = Get-Date

# ============================================================================
# Step 1: Update S3 Stack
# ============================================================================
Write-Host "`n`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Blue
Write-Host "║  STEP 1/3: Updating S3 Buckets                                 ║" -ForegroundColor Blue
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Blue

try {
    & ".\update-module-04-s3.ps1"
    if ($LASTEXITCODE -ne 0) {
        throw "S3 update failed"
    }
    Write-Host "`n✓ S3 stack updated successfully" -ForegroundColor Green
} catch {
    Write-Host "`n✗ S3 update failed: $_" -ForegroundColor Red
    Write-Host "`nYou can retry with: .\update-module-04-s3.ps1" -ForegroundColor Yellow
    exit 1
}

# ============================================================================
# Step 2: Update CloudFront Function
# ============================================================================
Write-Host "`n`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Blue
Write-Host "║  STEP 2/3: Updating CloudFront Function                        ║" -ForegroundColor Blue
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Blue

try {
    & ".\update-module-05a-cloudfront-function.ps1"
    if ($LASTEXITCODE -ne 0) {
        throw "CloudFront Function update failed"
    }
    Write-Host "`n✓ CloudFront Function updated successfully" -ForegroundColor Green
} catch {
    Write-Host "`n✗ CloudFront Function update failed: $_" -ForegroundColor Red
    Write-Host "`nYou can retry with: .\update-module-05a-cloudfront-function.ps1" -ForegroundColor Yellow
    exit 1
}

# ============================================================================
# Step 3: Update CloudFront Distribution
# ============================================================================
Write-Host "`n`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Blue
Write-Host "║  STEP 3/3: Updating CloudFront Distribution                    ║" -ForegroundColor Blue
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Blue

try {
    & ".\update-module-05b-cloudfront-distribution.ps1"
    if ($LASTEXITCODE -ne 0) {
        throw "CloudFront Distribution update failed"
    }
    Write-Host "`n✓ CloudFront Distribution updated successfully" -ForegroundColor Green
} catch {
    Write-Host "`n✗ CloudFront Distribution update failed: $_" -ForegroundColor Red
    Write-Host "`nYou can retry with: .\update-module-05b-cloudfront-distribution.ps1" -ForegroundColor Yellow
    exit 1
}

# ============================================================================
# Summary
# ============================================================================
$totalDuration = [math]::Round(((Get-Date) - $totalStartTime).TotalMinutes, 1)

Write-Host "`n`n╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "║  ALL UPDATES COMPLETED SUCCESSFULLY!                           ║" -ForegroundColor Green
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Green

Write-Host "`nTotal time: $totalDuration minutes" -ForegroundColor Cyan

Write-Host "`nUpdates Applied:" -ForegroundColor Cyan
Write-Host "  ✓ S3 frontend bucket: Public access blocked" -ForegroundColor Green
Write-Host "  ✓ CloudFront Function: /en-US/ localization enabled" -ForegroundColor Green
Write-Host "  ✓ CloudFront Distribution: OAC enabled" -ForegroundColor Green
Write-Host "  ✓ CloudFront Distribution: SPA error handling (400, 403)" -ForegroundColor Green
Write-Host "  ✓ CloudFront Distribution: Methods restricted to GET, HEAD" -ForegroundColor Green
Write-Host "  ✓ S3 Bucket Policy: CloudFront-only access via OAC" -ForegroundColor Green

Write-Host "`nSecurity Improvements:" -ForegroundColor Cyan
Write-Host "  ✓ S3 bucket is no longer publicly accessible" -ForegroundColor Green
Write-Host "  ✓ All access must go through CloudFront" -ForegroundColor Green
Write-Host "  ✓ Origin Access Control (OAC) replaces legacy OAI" -ForegroundColor Green

Write-Host "`nVerification Steps:" -ForegroundColor Cyan
Write-Host "  1. Test your domain: https://adaptscaletechnologies.com" -ForegroundColor White
Write-Host "  2. Verify SPA routing: Navigate to a route and refresh the page" -ForegroundColor White
Write-Host "  3. Confirm S3 direct access is blocked:" -ForegroundColor White
Write-Host "     https://adaptscaletechnologies.com.s3.amazonaws.com/index.html" -ForegroundColor White
Write-Host "     (Should return Access Denied)" -ForegroundColor White

Write-Host "`n"
