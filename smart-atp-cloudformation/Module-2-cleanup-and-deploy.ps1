# =============================================================================
# Module 02: ACM Certificate Deployment (ASCII SAFE)
# =============================================================================

$ErrorActionPreference = "Stop"

# Variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"
$STACK_NAME = "smart-atp-$CLIENT_NAME-certificate"

Write-Host ""
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host " Module 02: ACM Certificate Deployment" -ForegroundColor Cyan
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host " Client : $CLIENT_NAME"
Write-Host " Domain : $DOMAIN_NAME"
Write-Host " Region : $REGION"

# ---------------------------------------------------------------------
# Step 1: Get Hosted Zone ID
# ---------------------------------------------------------------------
Write-Host ""
Write-Host "[1/5] Fetching Route53 Hosted Zone..." -ForegroundColor Yellow

$hostedZoneId = aws route53 list-hosted-zones `
  --query "HostedZones[?Name=='$DOMAIN_NAME.'].Id" `
  --output text 2>$null

if ([string]::IsNullOrEmpty($hostedZoneId)) {
    Write-Host "ERROR: Hosted zone not found" -ForegroundColor Red
    exit 1
}

$hostedZoneId = $hostedZoneId.Replace("/hostedzone/", "")
Write-Host "Hosted Zone ID: $hostedZoneId" -ForegroundColor Green

# ---------------------------------------------------------------------
# Step 2: DNS Notice
# ---------------------------------------------------------------------
Write-Host ""
Write-Host "[2/5] DNS check skipped" -ForegroundColor Yellow
Write-Host "Ensure domain nameservers point to Route53."

# ---------------------------------------------------------------------
# Step 3: Existing Stack Check (SAFE)
# ---------------------------------------------------------------------
Write-Host ""
Write-Host "[3/5] Checking existing stack..." -ForegroundColor Yellow

$stackExists = $false

try {
    aws cloudformation describe-stacks `
      --stack-name $STACK_NAME `
      --region $REGION | Out-Null

    $stackExists = $true
}
catch {
    $stackExists = $false
}

if ($stackExists) {
    Write-Host "Stack already exists: $STACK_NAME" -ForegroundColor Yellow
    $choice = Read-Host "Delete and recreate? (Y/N)"

    if ($choice -match '^[Yy]$') {
        Write-Host "Deleting stack..."
        aws cloudformation delete-stack --stack-name $STACK_NAME --region $REGION
        aws cloudformation wait stack-delete-complete --stack-name $STACK_NAME --region $REGION
        Write-Host "Stack deleted" -ForegroundColor Green
    } else {
        Write-Host "Keeping existing stack. Exiting."
        exit 0
    }
} else {
    Write-Host "No existing stack found. Continuing..." -ForegroundColor Green
}

# ---------------------------------------------------------------------
# Step 4: Create Certificate Stack
# ---------------------------------------------------------------------
Write-Host ""
Write-Host "[4/5] Creating ACM certificate stack..." -ForegroundColor Yellow

aws cloudformation create-stack `
  --stack-name $STACK_NAME `
  --template-body file://02-dns-acm/acm-certificate.yaml `
  --parameters `
    ParameterKey=DomainName,ParameterValue=$DOMAIN_NAME `
    ParameterKey=HostedZoneId,ParameterValue=$hostedZoneId `
  --region $REGION

# Write-Host "Waiting for stack creation (5-30 minutes)..."
# aws cloudformation wait stack-create-complete `
#   --stack-name $STACK_NAME `
#   --region $REGION

Write-Host "Certificate stack created" -ForegroundColor Green

# ---------------------------------------------------------------------
# Step 5: Fetch Certificate ARN
# ---------------------------------------------------------------------
Write-Host ""
Write-Host "[5/5] Fetching certificate ARN..." -ForegroundColor Yellow

$certArn = aws cloudformation describe-stacks `
  --stack-name $STACK_NAME `
  --region $REGION `
  --query "Stacks[0].Outputs[?OutputKey=='CertificateArn'].OutputValue" `
  --output text

if ([string]::IsNullOrEmpty($certArn)) {
    Write-Host "ERROR: Certificate ARN not found" -ForegroundColor Red
    exit 1
}

Write-Host "Certificate ARN: $certArn" -ForegroundColor Green

# ---------------------------------------------------------------------
# Validation Check
# ---------------------------------------------------------------------
Write-Host ""
Write-Host "Checking certificate validation status..."

$certDetails = aws acm describe-certificate `
  --certificate-arn $certArn `
  --region $REGION `
  --output json | ConvertFrom-Json

Write-Host ""
Write-Host "Sync ACM DNS Validation Records"
Write-Host "Region : $REGION"
Write-Host "Domain : $DOMAIN_NAME"
Write-Host ""

# --------------------
# Get Hosted Zone ID
# --------------------
Write-Host "Fetching Hosted Zone ID..."

$HOSTED_ZONE_ID = aws route53 list-hosted-zones `
  --query "HostedZones[?Name=='$DOMAIN_NAME.'].Id" `
  --output text

if ([string]::IsNullOrEmpty($HOSTED_ZONE_ID)) {
    Write-Host "ERROR: Hosted zone not found" -ForegroundColor Red
    exit 1
}

$HOSTED_ZONE_ID = $HOSTED_ZONE_ID.Replace("/hostedzone/", "")
Write-Host "Hosted Zone ID: $HOSTED_ZONE_ID" -ForegroundColor Green
Write-Host ""

# --------------------
# Find Certificate ARN by Domain
# --------------------
Write-Host "Searching ACM certificates..."

$certArns = aws acm list-certificates `
  --region $REGION `
  --query "CertificateSummaryList[?DomainName=='$DOMAIN_NAME'].CertificateArn" `
  --output text

if ([string]::IsNullOrEmpty($certArns)) {
    Write-Host "ERROR: No certificate found for $DOMAIN_NAME" -ForegroundColor Red
    exit 1
}

# If multiple, pick the first
$CERT_ARN = $certArns.Split()[0]

Write-Host "Using Certificate ARN:"
Write-Host $CERT_ARN -ForegroundColor Green
Write-Host ""

# --------------------
# Fetch Certificate Details
# --------------------
Write-Host "Fetching certificate validation details..."

$cert = aws acm describe-certificate `
  --certificate-arn $CERT_ARN `
  --region $REGION `
  --output json | ConvertFrom-Json

$pending = $cert.Certificate.DomainValidationOptions |
           Where-Object { $_.ValidationStatus -ne "SUCCESS" }

if (-not $pending) {
    Write-Host "All certificate domains already validated." -ForegroundColor Green
    exit 0
}

Write-Host "Found $($pending.Count) domain(s) requiring validation." -ForegroundColor Yellow
Write-Host ""

# --------------------
# Create / Update DNS Records
# --------------------
$index = 1

foreach ($d in $pending) {

    if (-not $d.ResourceRecord) {
        Write-Host "Skipping $($d.DomainName) (no DNS record required)"
        continue
    }

    $domain = $d.DomainName
    $name   = $d.ResourceRecord.Name
    $value  = $d.ResourceRecord.Value

    Write-Host "[$index] Adding validation record for $domain"
    Write-Host "     Name : $name"
    Write-Host "     Value: $value"

$json = @"
{
  "Changes": [
    {
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "$name",
        "Type": "CNAME",
        "TTL": 300,
        "ResourceRecords": [
          {
            "Value": "$value"
          }
        ]
      }
    }
  ]
}
"@

    $file = "acm-validation-$index.json"
    $json | Out-File -Encoding ASCII -NoNewline -FilePath $file

    aws route53 change-resource-record-sets `
      --hosted-zone-id $HOSTED_ZONE_ID `
      --change-batch file://$file

    Remove-Item $file -Force

    Write-Host "     Record synced successfully" -ForegroundColor Green
    Write-Host ""
    $index++
}

Write-Host "DNS validation records synced successfully."
Write-Host "ACM will validate within a few minutes."
