# Upload CloudFormation Templates to S3
# Uploads all YAML templates to S3 bucket for CloudFormation deployment

param(
    [Parameter(Mandatory=$true)]
    [string]$ClientName,
    
    [Parameter(Mandatory=$true)]
    [string]$Region
)

$ErrorActionPreference = "Stop"

# Normalize ClientName
$ClientName = $ClientName.Trim().ToLower()
Write-Host "ClientName: $ClientName" -ForegroundColor Green

# Normalize Region
$Region = $Region.Trim().ToLower()
Write-Host "Region: $Region" -ForegroundColor Green

# Validate ClientName
if ($ClientName -notmatch '^[a-z0-9-]+$') {
    Write-Host "ERROR: Invalid ClientName: '$ClientName'" -ForegroundColor Red
    Write-Host "ClientName must contain only lowercase letters, numbers, and hyphens" -ForegroundColor Red
    exit 1
}

# Dynamic bucket name
$BucketName = "smart-atp-$ClientName-cfn-templates"

# Clear AWS_PROFILE
$env:AWS_PROFILE = $null

Write-Host "`nUploading CloudFormation templates to S3..." -ForegroundColor Cyan
Write-Host "Bucket: $BucketName" -ForegroundColor White
Write-Host "Region: $Region`n" -ForegroundColor White

# Create bucket if needed
Write-Host "[1/2] Checking bucket..." -ForegroundColor Yellow
aws s3api head-bucket --bucket $BucketName --region $Region 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "  Creating bucket..." -ForegroundColor Yellow
    
    # us-east-1 doesn't need LocationConstraint
    if ($Region -eq "us-east-1") {
        aws s3api create-bucket --bucket $BucketName --region $Region
    } else {
        aws s3api create-bucket --bucket $BucketName --region $Region --create-bucket-configuration LocationConstraint=$Region
    }
    
    # Enable versioning
    aws s3api put-bucket-versioning --bucket $BucketName --region $Region --versioning-configuration Status=Enabled
    
    Write-Host "  ✅ Bucket created and versioning enabled" -ForegroundColor Green
} else {
    Write-Host "  ✅ Bucket exists" -ForegroundColor Green
}

# Upload all templates
Write-Host "`n[2/2] Uploading templates..." -ForegroundColor Yellow

$count = 0
Get-ChildItem -Recurse -Filter "*.yaml" | Where-Object { 
    $_.FullName -notmatch "\\\.git\\" -and $_.FullName -notmatch "\\node_modules\\" 
} | ForEach-Object {
    # Calculate relative path robustly
    $rootDir = (Get-Location).Path
    if ($_.FullName.StartsWith($rootDir)) {
        $relativePath = $_.FullName.Substring($rootDir.Length).TrimStart('/', '\')
    } else {
        $relativePath = $_.Name
    }
    
    # Normalize to forward slashes for S3
    $s3Key = $relativePath -replace '\\', '/'
    
    Write-Host "  $s3Key" -ForegroundColor Gray
    aws s3 cp $_.FullName "s3://$BucketName/$s3Key" --region $Region --quiet
    $count++
}

Write-Host "`n✅ Uploaded $count templates to s3://$BucketName" -ForegroundColor Green
Write-Host "`nUsage in CloudFormation:" -ForegroundColor Cyan
Write-Host "  TemplateURL: https://$BucketName.s3.$Region.amazonaws.com/<template-path>" -ForegroundColor White