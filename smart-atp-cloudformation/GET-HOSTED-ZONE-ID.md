# Get Hosted Zone ID Helper Script

## Quick Command

Run this to get your Hosted Zone ID:

```powershell
# For adaptscaletechnologies.com
$domain = "adaptscaletechnologies.com"
$hostedZoneId = aws route53 list-hosted-zones --query "HostedZones[?Name=='$domain.'].Id" --output text
$hostedZoneId = $hostedZoneId.Replace('/hostedzone/', '')
Write-Host "Hosted Zone ID: $hostedZoneId"
```

## Update Parameter File

Once you have the Hosted Zone ID, update your parameter file:

```powershell
# Edit the parameter file
notepad parameters\adaptscaletechnologies.json

# Replace this line:
"ParameterValue": "REPLACE_WITH_YOUR_HOSTED_ZONE_ID"

# With your actual Hosted Zone ID (example):
"ParameterValue": "Z0123456789ABC"
```

## For All Clients

```powershell
# Ruhof
$domain = "ruhof.smartatp.com"
$hostedZoneId = aws route53 list-hosted-zones --query "HostedZones[?Name=='$domain.'].Id" --output text
$hostedZoneId = $hostedZoneId.Replace('/hostedzone/', '')
Write-Host "Ruhof Hosted Zone ID: $hostedZoneId"

# Staging
$domain = "staging.smartatp.com"
$hostedZoneId = aws route53 list-hosted-zones --query "HostedZones[?Name=='$domain.'].Id" --output text
$hostedZoneId = $hostedZoneId.Replace('/hostedzone/', '')
Write-Host "Staging Hosted Zone ID: $hostedZoneId"
```

## Automated Script

```powershell
# get-hosted-zone-id.ps1
param(
    [Parameter(Mandatory=$true)]
    [string]$DomainName
)

$hostedZoneId = aws route53 list-hosted-zones --query "HostedZones[?Name=='$DomainName.'].Id" --output text

if ([string]::IsNullOrEmpty($hostedZoneId)) {
    Write-Host "ERROR: Hosted zone not found for $DomainName" -ForegroundColor Red
    Write-Host "Please create the hosted zone first in Route53" -ForegroundColor Yellow
    exit 1
}

# Remove /hostedzone/ prefix
$hostedZoneId = $hostedZoneId.Replace('/hostedzone/', '')

Write-Host "Hosted Zone ID for $DomainName: $hostedZoneId" -ForegroundColor Green
Write-Host "`nCopy this value to your parameter file:" -ForegroundColor Cyan
Write-Host "  `"ParameterValue`": `"$hostedZoneId`"" -ForegroundColor White
```

Usage:
```powershell
.\get-hosted-zone-id.ps1 -DomainName "adaptscaletechnologies.com"
```
