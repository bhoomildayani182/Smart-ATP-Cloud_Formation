# Upload CloudFormation Templates to S3
# Simple version - no profile complications

$BucketName = "smart-atp-cfn-templates"
$Region = "us-east-1"

# Clear AWS_PROFILE
$env:AWS_PROFILE = $null

Write-Host "`nUploading CloudFormation templates to S3..." -ForegroundColor Cyan
Write-Host "Bucket: $BucketName`n" -ForegroundColor Gray

# Create bucket if needed
Write-Host "[1/2] Checking bucket..." -ForegroundColor Yellow
aws s3api head-bucket --bucket $BucketName 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "  Creating bucket..." -ForegroundColor Yellow
    aws s3api create-bucket --bucket $BucketName --region $Region
    aws s3api put-bucket-versioning --bucket $BucketName --versioning-configuration Status=Enabled
    Write-Host "  ✅ Bucket created" -ForegroundColor Green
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
    aws s3 cp $_.FullName "s3://$BucketName/$s3Key" --quiet
    $count++
}

Write-Host "`n✅ Uploaded $count templates to s3://$BucketName" -ForegroundColor Green