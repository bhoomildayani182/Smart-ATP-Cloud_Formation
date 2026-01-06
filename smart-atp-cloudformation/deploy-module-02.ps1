# Module 2: Deploy DNS & Certificate
# Usage: .\deploy-module-02.ps1 -DomainName "gujaratyoga.com"

param(
    [Parameter(Mandatory=$true)]
    [string]$DomainName
)

$ClientName = $DomainName.Split('.')[0]
$StackName = "smart-atp-$ClientName-dns"

Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "Module 2: DNS & ACM Certificate" -ForegroundColor Cyan
Write-Host "Domain: $DomainName" -ForegroundColor White
Write-Host "=========================================" -ForegroundColor Cyan

# Step 1: Deploy stack
Write-Host "`nDeploying stack..." -ForegroundColor Yellow
aws cloudformation create-stack `
  --stack-name $StackName `
  --template-body file://02-dns-acm/certificate.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=$DomainName `
  --region us-east-1

if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Stack creation failed" -ForegroundColor Red
    exit 1
}

Write-Host "✅ Stack creation initiated" -ForegroundColor Green

# Step 2: Monitor deployment
Write-Host "`nMonitoring deployment..." -ForegroundColor Yellow

while ($true) {
    $STATUS = aws cloudformation describe-stacks --stack-name $StackName --query "Stacks[0].StackStatus" --output text 2>$null
    Write-Host "Status: $STATUS" -ForegroundColor Gray
    
    if ($STATUS -eq "CREATE_COMPLETE") {
        Write-Host "✅ Stack created successfully!" -ForegroundColor Green
        break
    } elseif ($STATUS -like "*FAILED*" -or $STATUS -like "*ROLLBACK*") {
        Write-Host "❌ Stack creation failed!" -ForegroundColor Red
        Write-Host "`nError details:" -ForegroundColor Yellow
        aws cloudformation describe-stack-events --stack-name $StackName --max-items 5 --query "StackEvents[].[ResourceStatus,LogicalResourceId,ResourceStatusReason]" --output table
        exit 1
    }
    
    Start-Sleep -Seconds 30
}

# Step 3: Get outputs
Write-Host "`n=========================================" -ForegroundColor Cyan
Write-Host "Deployment Complete!" -ForegroundColor Green
Write-Host "=========================================" -ForegroundColor Cyan

$ZONE_ID = aws cloudformation describe-stacks --stack-name $StackName --query "Stacks[0].Outputs[?OutputKey=='HostedZoneId'].OutputValue" --output text

Write-Host "`nHosted Zone ID: $ZONE_ID" -ForegroundColor White

Write-Host "`nNameservers:" -ForegroundColor Yellow
aws route53 get-hosted-zone --id $ZONE_ID --query "DelegationSet.NameServers" --output table

Write-Host "`nCertificate Status:" -ForegroundColor Yellow
aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'$ClientName')].[DomainName,Status]" --output table

Write-Host "`n=========================================" -ForegroundColor Cyan
Write-Host "✅ Module 2 deployed successfully!" -ForegroundColor Green
Write-Host "=========================================" -ForegroundColor Cyan
