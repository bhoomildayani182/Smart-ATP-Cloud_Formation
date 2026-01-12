# DNS Configuration Automation

## Overview

The DNS configuration is now **fully automated** for any client deployment. You no longer need to manually create DNS records!

## How It Works

### Automatic DNS Configuration

When you deploy CloudFront (Module 05), the DNS A record is **automatically created** by the deployment script.

### Manual DNS Configuration

If you need to configure DNS separately (or reconfigure it), use:

```powershell
.\configure-dns-cloudfront.ps1
```

This script:
1. ✅ Automatically fetches the CloudFront distribution domain
2. ✅ Automatically finds the Route53 hosted zone ID
3. ✅ Generates the correct DNS change batch JSON
4. ✅ Creates/updates the A record
5. ✅ Verifies the DNS record was created
6. ✅ Cleans up temporary files

## For Different Clients

### Method 1: Update Variables in Script

Edit `configure-dns-cloudfront.ps1` and change:

```powershell
$CLIENT_NAME = "your-client-name"
$DOMAIN_NAME = "your-domain.com"
```

### Method 2: Use Parameters (Recommended)

Modify the script to accept parameters:

```powershell
param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$DomainName = "adaptscaletechnologies.com"
)
```

Then run:
```powershell
.\configure-dns-cloudfront.ps1 -ClientName "newclient" -DomainName "newclient.com"
```

## What Gets Created

The script creates a Route53 A record (Alias):

```json
{
  "Name": "yourdomain.com",
  "Type": "A",
  "AliasTarget": {
    "HostedZoneId": "Z2FDTNDATAQYW2",  // CloudFront's hosted zone (constant)
    "DNSName": "d3qyf7ftxqrj6t.cloudfront.net",  // Your distribution (dynamic)
    "EvaluateTargetHealth": false
  }
}
```

## Why This Approach?

### ✅ Advantages

1. **Fully Dynamic** - Works for any client without code changes
2. **No Hardcoding** - Fetches all values from AWS automatically
3. **Idempotent** - Can run multiple times safely (uses UPSERT)
4. **Self-Cleaning** - Removes temporary JSON files
5. **Integrated** - Runs automatically after CloudFront deployment

### ❌ Old Approach (Static JSON)

The old `dns-change-batch.json` file was:
- ❌ Hardcoded for one client
- ❌ Required manual editing for each client
- ❌ Easy to forget to update
- ❌ Not reusable

## DNS Propagation

After running the script:

- **Route53**: Immediate (within seconds)
- **Global DNS**: 1-5 minutes
- **Your ISP**: May cache old records for up to 1 hour

## Troubleshooting

### Issue: "CloudFront distribution not found"
**Solution**: Deploy Module 05 (CloudFront) first

### Issue: "Hosted zone not found"
**Solution**: Deploy Module 02 (DNS) first

### Issue: "Domain still not accessible"
**Solution**: Wait 2-5 minutes for DNS propagation

### Issue: "Access Denied" error
**Solution**: Check S3 bucket has files uploaded

## Integration with Deployment

The DNS configuration is now part of the CloudFront deployment:

```
deploy-module-05-cloudfront.ps1
  ├─ Deploy CloudFront Function
  ├─ Deploy CloudFront Distribution
  └─ Run configure-dns-cloudfront.ps1  ← Automatic!
```

## Files

- `configure-dns-cloudfront.ps1` - Main DNS configuration script (dynamic)
- `dns-change-batch.json` - Old static file (can be deleted)
- `dns-change-batch-{client}.json` - Temporary file (auto-deleted)

## Best Practices

1. ✅ Use the automated script instead of manual DNS configuration
2. ✅ Let the deployment script handle DNS automatically
3. ✅ Only run `configure-dns-cloudfront.ps1` manually if needed
4. ✅ Keep the script in version control
5. ✅ Update CLIENT_NAME and DOMAIN_NAME variables for each client

## Example: New Client Deployment

For a new client "newclient" with domain "newclient.com":

1. Update variables in `configure-dns-cloudfront.ps1`:
   ```powershell
   $CLIENT_NAME = "newclient"
   $DOMAIN_NAME = "newclient.com"
   ```

2. Deploy CloudFront:
   ```powershell
   .\deploy-module-05-cloudfront.ps1
   ```

3. DNS is configured automatically! ✅

No manual DNS configuration needed!
