# FINAL SOLUTION: Manual Cleanup First, Then Deploy
# Run this in two steps to ensure complete cleanup

param(
    [Parameter(Mandatory=$true)]
    [string]$DomainName,
    
    [Parameter(Mandatory=$false)]
    [switch]$CleanupOnly,
    
    [Parameter(Mandatory=$false)]
    [switch]$DeployOnly
)

$ClientName = $DomainName.Split('.')[0]
$StackName = "smart-atp-$ClientName-dns"

if (-not $DeployOnly) {
    Write-Host "=========================================" -ForegroundColor Cyan
    Write-Host "STEP 1: COMPLETE CLEANUP" -ForegroundColor Cyan
    Write-Host "=========================================" -ForegroundColor Cyan

    # Delete CloudFormation stacks
    Write-Host "`nDeleting CloudFormation stacks..." -ForegroundColor Yellow
    aws cloudformation delete-stack --stack-name $StackName --region us-east-1 2>$null
    aws cloudformation delete-stack --stack-name "smart-atp-$ClientName-certificate" --region us-east-1 2>$null
    
    Write-Host "Waiting for stack deletion..." -ForegroundColor Gray
    Start-Sleep -Seconds 20

    # Delete ALL hosted zones
    Write-Host "`nDeleting ALL hosted zones for $DomainName..." -ForegroundColor Yellow
    $zones = aws route53 list-hosted-zones --output json | ConvertFrom-Json
    
    foreach ($zone in $zones.HostedZones) {
        if ($zone.Name -eq "$DomainName.") {
            $zoneId = $zone.Id.Split('/')[2]
            Write-Host "  Found zone: $zoneId" -ForegroundColor Gray
            
            # List all records
            $records = aws route53 list-resource-record-sets --hosted-zone-id $zoneId --output json | ConvertFrom-Json
            
            # Delete ALL non-default records
            foreach ($record in $records.ResourceRecordSets) {
                if ($record.Type -ne "NS" -and $record.Type -ne "SOA") {
                    Write-Host "    Deleting $($record.Type) record: $($record.Name)" -ForegroundColor Gray
                    
                    $change = @{
                        Changes = @(
                            @{
                                Action = "DELETE"
                                ResourceRecordSet = $record
                            }
                        )
                    } | ConvertTo-Json -Depth 10 -Compress
                    
                    aws route53 change-resource-record-sets --hosted-zone-id $zoneId --change-batch $change 2>$null
                    Start-Sleep -Seconds 2
                }
            }
            
            # Delete the zone
            Write-Host "    Deleting zone: $zoneId" -ForegroundColor Gray
            aws route53 delete-hosted-zone --id $zoneId 2>$null
            Start-Sleep -Seconds 5
        }
    }

    # Delete certificates
    Write-Host "`nDeleting certificates..." -ForegroundColor Yellow
    $certs = aws acm list-certificates --output json | ConvertFrom-Json
    
    foreach ($cert in $certs.CertificateSummaryList) {
        if ($cert.DomainName -like "*$ClientName*") {
            Write-Host "  Deleting: $($cert.CertificateArn)" -ForegroundColor Gray
            aws acm delete-certificate --certificate-arn $cert.CertificateArn 2>$null
        }
    }

    Write-Host "`n✅ Cleanup complete!" -ForegroundColor Green
    
    # Verify cleanup
    Write-Host "`nVerifying cleanup..." -ForegroundColor Yellow
    $remainingZones = aws route53 list-hosted-zones --query "HostedZones[?Name=='$DomainName.']" --output json | ConvertFrom-Json
    $remainingCerts = aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'$ClientName')]" --output json | ConvertFrom-Json
    
    if ($remainingZones.Count -eq 0 -and $remainingCerts.Count -eq 0) {
        Write-Host "✅ All resources deleted successfully!" -ForegroundColor Green
    } else {
        Write-Host "⚠️  Some resources still exist:" -ForegroundColor Yellow
        if ($remainingZones.Count -gt 0) { Write-Host "  - Hosted zones: $($remainingZones.Count)" }
        if ($remainingCerts.Count -gt 0) { Write-Host "  - Certificates: $($remainingCerts.Count)" }
        Write-Host "`nWait 30 seconds and run cleanup again if needed." -ForegroundColor Yellow
    }
    
    if ($CleanupOnly) {
        Write-Host "`nCleanup-only mode. Exiting." -ForegroundColor Cyan
        exit 0
    }
    
    Write-Host "`nWaiting 30 seconds before deployment..." -ForegroundColor Yellow
    Start-Sleep -Seconds 30
}

if (-not $CleanupOnly) {
    Write-Host "`n=========================================" -ForegroundColor Cyan
    Write-Host "STEP 2: DEPLOY" -ForegroundColor Cyan
    Write-Host "=========================================" -ForegroundColor Cyan

    Write-Host "`nDeploying stack..." -ForegroundColor Yellow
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

    # Monitor
    Write-Host "`nMonitoring deployment..." -ForegroundColor Yellow
    $attempt = 0
    
    while ($attempt -lt 60) {
        $attempt++
        $status = aws cloudformation describe-stacks --stack-name $StackName --query "Stacks[0].StackStatus" --output text 2>$null
        
        Write-Host "  [$attempt/60] Status: $status" -ForegroundColor Gray
        
        if ($status -eq "CREATE_COMPLETE") {
            Write-Host "`n✅ Stack created successfully!" -ForegroundColor Green
            break
        } elseif ($status -like "*FAILED*" -or $status -like "*ROLLBACK*") {
            Write-Host "`n❌ Stack creation failed!" -ForegroundColor Red
            aws cloudformation describe-stack-events --stack-name $StackName --max-items 10 --query "StackEvents[?ResourceStatus=='CREATE_FAILED'].[LogicalResourceId,ResourceStatusReason]" --output table
            
            Write-Host "`n⚠️  The CNAME record still exists. Run cleanup again:" -ForegroundColor Yellow
            Write-Host "  .\deploy-module-02-final.ps1 -DomainName $DomainName -CleanupOnly" -ForegroundColor Cyan
            exit 1
        }
        
        Start-Sleep -Seconds 30
    }

    # Show outputs
    Write-Host "`n=========================================" -ForegroundColor Cyan
    Write-Host "Deployment Complete!" -ForegroundColor Green
    Write-Host "=========================================" -ForegroundColor Cyan

    $zoneId = aws cloudformation describe-stacks --stack-name $StackName --query "Stacks[0].Outputs[?OutputKey=='HostedZoneId'].OutputValue" --output text
    Write-Host "`nHosted Zone ID: $zoneId" -ForegroundColor White

    Write-Host "`nNameservers:" -ForegroundColor Yellow
    aws route53 get-hosted-zone --id $zoneId --query "DelegationSet.NameServers" --output table

    Write-Host "`nCertificate:" -ForegroundColor Yellow
    aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'$ClientName')].[DomainName,Status]" --output table
}
