# ============================================================================
# Smart ATP - Upload CloudFormation Templates to S3
# ============================================================================
# This script uploads all nested CloudFormation templates to S3 bucket
# Required for nested stack deployment via root.yaml
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$BucketName = "smart-atp-cfn-templates",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "smart"
)

$ErrorActionPreference = "Stop"

# AWS Configuration
if ($Profile) { $env:AWS_PROFILE = $Profile }

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Upload Templates to S3" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Configuration:" -ForegroundColor Yellow
Write-Host "  Bucket: $BucketName" -ForegroundColor Gray
Write-Host "  Region: $Region" -ForegroundColor Gray
Write-Host "  Profile: $Profile" -ForegroundColor Gray

# ============================================================================
# Step 1: Check if bucket exists, create if not
# ============================================================================
Write-Host "`n[1/4] Checking S3 bucket..." -ForegroundColor Cyan

$bucketExists = aws s3 ls "s3://$BucketName" --region $Region 2>$null
if (-not $bucketExists) {
    Write-Host "  Creating bucket: $BucketName" -ForegroundColor Yellow
    aws s3 mb "s3://$BucketName" --region $Region
    
    # Enable versioning
    Write-Host "  Enabling versioning..." -ForegroundColor Yellow
    aws s3api put-bucket-versioning `
        --bucket $BucketName `
        --versioning-configuration Status=Enabled `
        --region $Region
    
    Write-Host "  ✅ Bucket created and versioning enabled" -ForegroundColor Green
} else {
    Write-Host "  ✅ Bucket exists" -ForegroundColor Green
}

# ============================================================================
# Step 2: Validate all templates
# ============================================================================
Write-Host "`n[2/4] Validating templates..." -ForegroundColor Cyan

$templateFiles = Get-ChildItem -Path . -Recurse -Filter "*.yaml" -File | 
    Where-Object { $_.FullName -notmatch "\\\.git\\" -and $_.FullName -notmatch "\\node_modules\\" }

$validationErrors = @()

foreach ($template in $templateFiles) {
    $relativePath = $template.FullName.Replace((Get-Location).Path + "\", "")
    Write-Host "  Validating: $relativePath" -ForegroundColor Gray
    
    $validation = aws cloudformation validate-template `
        --template-body "file://$($template.FullName)" `
        --region $Region 2>&1
    
    if ($LASTEXITCODE -ne 0) {
        $validationErrors += $relativePath
        Write-Host "    ❌ Validation failed" -ForegroundColor Red
    } else {
        Write-Host "    ✅ Valid" -ForegroundColor Green
    }
}

if ($validationErrors.Count -gt 0) {
    Write-Host "`n❌ Template validation failed for:" -ForegroundColor Red
    $validationErrors | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}

Write-Host "  ✅ All templates validated successfully" -ForegroundColor Green

# ============================================================================
# Step 3: Upload templates to S3
# ============================================================================
Write-Host "`n[3/4] Uploading templates to S3..." -ForegroundColor Cyan

$uploadCount = 0
foreach ($template in $templateFiles) {
    $relativePath = $template.FullName.Replace((Get-Location).Path + "\", "").Replace("\", "/")
    
    Write-Host "  Uploading: $relativePath" -ForegroundColor Gray
    
    aws s3 cp $template.FullName "s3://$BucketName/$relativePath" --region $Region
    
    if ($LASTEXITCODE -eq 0) {
        $uploadCount++
        Write-Host "    ✅ Uploaded" -ForegroundColor Green
    } else {
        Write-Host "    ❌ Upload failed" -ForegroundColor Red
    }
}

Write-Host "  ✅ Uploaded $uploadCount templates" -ForegroundColor Green

# ============================================================================
# Step 4: Verify uploads
# ============================================================================
Write-Host "`n[4/4] Verifying uploads..." -ForegroundColor Cyan

$s3Files = aws s3 ls "s3://$BucketName/" --recursive --region $Region | Measure-Object | Select-Object -ExpandProperty Count

Write-Host "  ✅ Found $s3Files files in S3 bucket" -ForegroundColor Green

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n========================================" -ForegroundColor Green
Write-Host "  Upload Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Green

Write-Host "Summary:" -ForegroundColor Cyan
Write-Host "  Bucket: s3://$BucketName" -ForegroundColor White
Write-Host "  Templates uploaded: $uploadCount" -ForegroundColor White
Write-Host "  Total files in bucket: $s3Files" -ForegroundColor White

Write-Host "`nNext Steps:" -ForegroundColor Yellow
Write-Host "  1. Deploy root stack:" -ForegroundColor White
Write-Host "     .\deploy-root-stack.ps1 -ClientName 'adaptscaletechnologies'" -ForegroundColor Gray
Write-Host ""
