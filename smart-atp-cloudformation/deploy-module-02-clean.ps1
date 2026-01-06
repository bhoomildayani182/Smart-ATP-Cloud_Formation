# Complete Cleanup and Deploy for Module 2
# This script will clean EVERYTHING and deploy fresh

param(
    [Parameter(Mandatory=$true)]
    [string]$DomainName
)

$ClientName = $DomainName.Split('.')[0]
$StackName = "smart-atp-$ClientName-dns"

Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "Complete Cleanup & Deploy" -ForegroundColor Cyan
Write-Host "Domain: $DomainName" -ForegroundColor White
Write-Host "=========================================" -ForegroundColor Cyan

# Step 1: Delete all CloudFormation stacks
Write-Host "`n[1/5] Deleting CloudFormation stacks..." -ForegroundColor Yellow
$stacks = @("smart-atp-$ClientName-dns", "smart-atp-$ClientName-certificate")
foreach ($stack in $stacks) {
    Write-Host "  Deleting stack: $stack" -ForegroundColor Gray
    aws cloudformation delete-stack --stack-name $stack --region us-east-1 2>$null
}

Write-Host "  Waiting for stacks to delete..." -ForegroundColor Gray
Start-Sleep -Seconds 10

# Step 2: Delete all hosted zones for the domain
Write-Host "`n[2/5] Deleting hosted zones..." -ForegroundColor Yellow
$zones = aws route53 list-hosted-zones --query "HostedZones[?Name=='$DomainName.'].Id" --output text

if ($zones -and $zones -ne "None") {
    foreach ($zone in $zones.Split()) {
        if ($zone) {
            $zoneId = $zone.Split('/')[2]
            Write-Host "  Found hosted zone: $zoneId" -ForegroundColor Gray
            
            # Get all records except NS and SOA
            $records = aws route53 list-resource-record-sets --hosted-zone-id $zoneId --output json | ConvertFrom-Json
            
            # Delete all CNAME records (validation records)
            foreach ($record in $records.ResourceRecordSets) {
                if ($record.Type -eq "CNAME") {
                    Write-Host "    Deleting CNAME record: $($record.Name)" -ForegroundColor Gray
                    
                    $changeBatch = @{
                        Changes = @(
                            @{
                                Action = "DELETE"
                                ResourceRecordSet = $record
                            }
                        )
                    } | ConvertTo-Json -Depth 10 -Compress
                    
                    aws route53 change-resource-record-sets --hosted-zone-id $zoneId --change-batch $changeBatch 2>$null
                }
            }
            
            # Delete the hosted zone
            Write-Host "    Deleting hosted zone: $zoneId" -ForegroundColor Gray
            aws route53 delete-hosted-zone --id $zoneId 2>$null
        }
    }
    Write-Host "  ✅ Hosted zones deleted" -ForegroundColor Green
} else {
    Write-Host "  No hosted zones found" -ForegroundColor Gray
}

# Step 3: Delete all certificates
Write-Host "`n[3/5] Deleting certificates..." -ForegroundColor Yellow
$certs = aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'$ClientName')].CertificateArn" --output text

if ($certs -and $certs -ne "None") {
    foreach ($cert in $certs.Split()) {
        if ($cert) {
            Write-Host "  Deleting certificate: $cert" -ForegroundColor Gray
            aws acm delete-certificate --certificate-arn $cert 2>$null
        }
    }
    Write-Host "  ✅ Certificates deleted" -ForegroundColor Green
} else {
    Write-Host "  No certificates found" -ForegroundColor Gray
}

Write-Host "`n✅ Cleanup complete!" -ForegroundColor Green
Write-Host "`nWaiting 10 seconds before deployment..." -ForegroundColor Yellow
Start-Sleep -Seconds 10

# Step 4: Deploy fresh stack
Write-Host "`n[4/5] Deploying fresh stack..." -ForegroundColor Yellow
$result = aws cloudformation create-stack `
  --stack-name $StackName `
  --template-body file://02-dns-acm/certificate.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=$DomainName `
  --region us-east-1 2>&1

if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Stack creation failed!" -ForegroundColor Red
    Write-Host $result
    exit 1
}

Write-Host "✅ Stack creation initiated" -ForegroundColor Green

# Step 5: Monitor deployment
Write-Host "`n[5/5] Monitoring deployment..." -ForegroundColor Yellow
$attempt = 0
$maxAttempts = 60  # 30 minutes max

while ($attempt -lt $maxAttempts) {
    $attempt++
    $status = aws cloudformation describe-stacks --stack-name $StackName --query "Stacks[0].StackStatus" --output text 2>$null
    
    Write-Host "  [$attempt/$maxAttempts] Status: $status" -ForegroundColor Gray
    
    if ($status -eq "CREATE_COMPLETE") {
        Write-Host "`n✅ Stack created successfully!" -ForegroundColor Green
        break
    } elseif ($status -like "*FAILED*" -or $status -like "*ROLLBACK*") {
        Write-Host "`n❌ Stack creation failed!" -ForegroundColor Red
        Write-Host "`nError details:" -ForegroundColor Yellow
        aws cloudformation describe-stack-events --stack-name $StackName --max-items 10 --query "StackEvents[?ResourceStatus=='CREATE_FAILED'].[LogicalResourceId,ResourceStatusReason]" --output table
        exit 1
    }
    
    Start-Sleep -Seconds 30
}

if ($attempt -ge $maxAttempts) {
    Write-Host "`n⚠️  Deployment timed out after 30 minutes" -ForegroundColor Yellow
    Write-Host "Check status manually with: aws cloudformation describe-stacks --stack-name $StackName" -ForegroundColor Gray
    exit 1
}

# Get outputs
Write-Host "`n=========================================" -ForegroundColor Cyan
Write-Host "Deployment Complete!" -ForegroundColor Green
Write-Host "=========================================" -ForegroundColor Cyan

$zoneId = aws cloudformation describe-stacks --stack-name $StackName --query "Stacks[0].Outputs[?OutputKey=='HostedZoneId'].OutputValue" --output text

Write-Host "`nHosted Zone ID: $zoneId" -ForegroundColor White

Write-Host "`nNameservers:" -ForegroundColor Yellow
aws route53 get-hosted-zone --id $zoneId --query "DelegationSet.NameServers" --output table

Write-Host "`nCertificate:" -ForegroundColor Yellow
aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'$ClientName')].[DomainName,Status]" --output table

Write-Host "`n=========================================" -ForegroundColor Cyan
Write-Host "✅ Module 2 deployed successfully!" -ForegroundColor Green
Write-Host "=========================================" -ForegroundColor Cyan

Write-Host "`nNote: Certificate may be PENDING_VALIDATION." -ForegroundColor Yellow
Write-Host "It will auto-validate once DNS propagates (5-30 minutes)." -ForegroundColor Yellow
