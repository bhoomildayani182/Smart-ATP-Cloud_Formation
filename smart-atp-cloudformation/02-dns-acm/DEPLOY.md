# Module 2: DNS & ACM Certificate - Complete Deployment

## 🧹 Step 1: Complete Cleanup

```powershell
# Delete all failed stacks
aws cloudformation delete-stack --stack-name smart-atp-gujaratyoga-dns --region us-east-1
aws cloudformation delete-stack --stack-name smart-atp-gujaratyoga-certificate --region us-east-1

# Wait for deletion
Start-Sleep -Seconds 30

# Delete all hosted zones for gujaratyoga.com
$ZONES = aws route53 list-hosted-zones --query "HostedZones[?Name=='gujaratyoga.com.'].Id" --output text
foreach ($ZONE in $ZONES.Split()) {
    if ($ZONE -and $ZONE -ne "None") {
        $ZONE_ID = $ZONE.Split('/')[2]
        Write-Host "Deleting zone: $ZONE_ID"
        aws route53 delete-hosted-zone --id $ZONE_ID 2>$null
    }
}

# Delete all certificates
$CERTS = aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'gujaratyoga')].CertificateArn" --output text
foreach ($CERT in $CERTS.Split()) {
    if ($CERT -and $CERT -ne "None") {
        Write-Host "Deleting certificate: $CERT"
        aws acm delete-certificate --certificate-arn $CERT 2>$null
    }
}

Write-Host "✅ Cleanup complete!"
```

## 🚀 Step 2: Deploy Certificate Stack

```powershell
aws cloudformation create-stack `
  --stack-name smart-atp-gujaratyoga-dns `
  --template-body file://02-dns-acm/certificate-simple.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=gujaratyoga.com `
  --region us-east-1
```

## ⏳ Step 3: Monitor Deployment

```powershell
# Check stack status every 30 seconds
while ($true) {
    $STATUS = aws cloudformation describe-stacks --stack-name smart-atp-gujaratyoga-dns --query "Stacks[0].StackStatus" --output text 2>$null
    Write-Host "Stack Status: $STATUS"
    
    if ($STATUS -eq "CREATE_COMPLETE") {
        Write-Host "✅ Stack created successfully!"
        break
    } elseif ($STATUS -like "*FAILED*" -or $STATUS -like "*ROLLBACK*") {
        Write-Host "❌ Stack creation failed!"
        aws cloudformation describe-stack-events --stack-name smart-atp-gujaratyoga-dns --max-items 5 --query "StackEvents[].[ResourceStatus,LogicalResourceId,ResourceStatusReason]" --output table
        break
    }
    
    Start-Sleep -Seconds 30
}
```

## ✅ Step 4: Verify Deployment

```powershell
# Get all outputs
Write-Host "`n========== Stack Outputs =========="
aws cloudformation describe-stacks --stack-name smart-atp-gujaratyoga-dns --query "Stacks[0].Outputs" --output table

# Get hosted zone details
Write-Host "`n========== Hosted Zone =========="
$ZONE_ID = aws cloudformation describe-stacks --stack-name smart-atp-gujaratyoga-dns --query "Stacks[0].Outputs[?OutputKey=='HostedZoneId'].OutputValue" --output text
aws route53 list-resource-record-sets --hosted-zone-id $ZONE_ID --query "ResourceRecordSets[*].[Name,Type]" --output table

# Get certificate details
Write-Host "`n========== Certificate =========="
aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'gujaratyoga')].[DomainName,Status,CertificateArn]" --output table

# Get nameservers
Write-Host "`n========== Nameservers =========="
aws route53 get-hosted-zone --id $ZONE_ID --query "DelegationSet.NameServers" --output table

Write-Host "`n✅ Verification complete!"
```

## 📋 Step 5: Update Nameservers (If Needed)

Since `gujaratyoga.com` is registered in Route53, check if nameservers match:

```powershell
# Get current nameservers from domain registration
Write-Host "Current domain nameservers:"
aws route53domains get-domain-detail --domain-name gujaratyoga.com --query "Nameservers[*].Name" --output table

# Get new hosted zone nameservers
Write-Host "`nNew hosted zone nameservers:"
$ZONE_ID = aws cloudformation describe-stacks --stack-name smart-atp-gujaratyoga-dns --query "Stacks[0].Outputs[?OutputKey=='HostedZoneId'].OutputValue" --output text
aws route53 get-hosted-zone --id $ZONE_ID --query "DelegationSet.NameServers" --output table
```

If they don't match, update them:

```powershell
# Update nameservers (replace with actual nameservers from above)
aws route53domains update-domain-nameservers `
  --domain-name gujaratyoga.com `
  --nameservers `
    Name=ns-XXXX.awsdns-XX.com `
    Name=ns-XXXX.awsdns-XX.co.uk `
    Name=ns-XXXX.awsdns-XX.org `
    Name=ns-XXXX.awsdns-XX.net
```

## ⏱️ Step 6: Wait for Certificate Validation

```powershell
# Check certificate status (wait for ISSUED)
while ($true) {
    $CERT_STATUS = aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'gujaratyoga')].Status" --output text
    Write-Host "Certificate Status: $CERT_STATUS"
    
    if ($CERT_STATUS -eq "ISSUED") {
        Write-Host "✅ Certificate validated and issued!"
        break
    }
    
    Write-Host "Waiting for DNS propagation..."
    Start-Sleep -Seconds 60
}
```

## ✅ Final Verification

```powershell
# Run validation script
bash check-module-deployment.sh gujaratyoga
```

Expected output:
```
[2/14] Module: DNS & ACM
Template: 02-dns-acm/certificate-simple.yaml
Status: ✅ DEPLOYED
  Certificate Status: ISSUED
  Domain: gujaratyoga.com
```

---

## 🗑️ If Something Goes Wrong

```powershell
# Delete stack and start over
aws cloudformation delete-stack --stack-name smart-atp-gujaratyoga-dns
```

---

**Total Time**: 5-30 minutes (depending on DNS propagation)
