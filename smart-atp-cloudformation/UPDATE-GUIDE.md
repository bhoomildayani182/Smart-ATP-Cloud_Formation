# CloudFront & S3 Stack Update Guide

## Overview

This guide explains how to update your existing deployed CloudFormation stacks with the new CloudFront and S3 configurations that implement:

- **Origin Access Control (OAC)** - Modern replacement for legacy OAI
- **SPA Error Handling** - Proper routing for Single Page Applications
- **Security Hardening** - S3 bucket access restricted to CloudFront only
- **Method Restrictions** - Only GET and HEAD methods allowed

## What Changed

### 1. S3 Bucket Configuration (`04-s3/buckets.yaml`)

**Before:**
- Public access allowed
- Inline bucket policy granting public read access
- Direct S3 access possible

**After:**
- ✅ Block all public access enabled
- ✅ Removed legacy public bucket policy
- ✅ Access only via CloudFront OAC

### 2. CloudFront Function (`05-cloudfront/function.yaml`)

**Current:**
- Path rewriting with `/en-US/` localization
- Appends `index.html` to directory paths
- Handles extensionless URIs

**Status:** ✅ Already configured correctly

### 3. CloudFront Distribution (`05-cloudfront/distribution.yaml`)

**Added:**
- ✅ Origin Access Control (OAC) resource
- ✅ S3 bucket policy allowing CloudFront access via OAC
- ✅ Custom error responses: 400 → `/index.html` (200)
- ✅ Custom error responses: 403 → `/index.html` (200)

**Updated:**
- ✅ Allowed methods: GET, HEAD only (removed OPTIONS)
- ✅ Viewer protocol policy: redirect-to-https (already set)
- ✅ Compression: enabled (already set)
- ✅ Default root object: index.html (already set)

## Update Scripts

Four PowerShell scripts have been created:

### 1. `update-module-04-s3.ps1`
Updates the S3 bucket stack to block public access and remove the legacy bucket policy.

**Estimated time:** 2-3 minutes

### 2. `update-module-05a-cloudfront-function.ps1`
Updates the CloudFront Function with the latest code (if changes were made).

**Estimated time:** 1-2 minutes

### 3. `update-module-05b-cloudfront-distribution.ps1`
Updates the CloudFront Distribution with OAC, SPA error handling, and security improvements.

**Estimated time:** 15-30 minutes (CloudFront propagation)

### 4. `update-all-cloudfront-s3.ps1` ⭐ **RECOMMENDED**
Master script that runs all three updates in sequence with error handling.

**Estimated time:** 20-35 minutes total

## How to Run the Updates

### Option 1: Run All Updates (Recommended)

```powershell
cd d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation
.\update-all-cloudfront-s3.ps1
```

This will:
1. Ask for confirmation
2. Update S3 stack
3. Update CloudFront Function
4. Update CloudFront Distribution
5. Provide a summary of all changes

### Option 2: Run Individual Updates

If you need to run updates separately or retry a failed update:

```powershell
# Update S3 only
.\update-module-04-s3.ps1

# Update CloudFront Function only
.\update-module-05a-cloudfront-function.ps1

# Update CloudFront Distribution only
.\update-module-05b-cloudfront-distribution.ps1
```

## Verification Steps

After the updates complete, verify the changes:

### 1. Test CloudFront Access
```powershell
# Should work - returns your site
curl https://adaptscaletechnologies.com
```

### 2. Test S3 Direct Access (Should Fail)
```powershell
# Should return Access Denied
curl https://adaptscaletechnologies.com.s3.amazonaws.com/index.html
```

### 3. Test SPA Routing
1. Open https://adaptscaletechnologies.com in a browser
2. Navigate to a sub-route (e.g., `/en-US/dashboard`)
3. Refresh the page
4. Should load correctly (not 404)

### 4. Verify CloudFront Configuration

```powershell
# Get distribution ID
$DIST_ID = aws cloudformation describe-stacks `
  --stack-name smart-atp-adaptscaletechnologies-cloudfront `
  --region us-east-1 `
  --query "Stacks[0].Outputs[?OutputKey=='DistributionId'].OutputValue" `
  --output text

# Check distribution config
aws cloudfront get-distribution --id $DIST_ID --region us-east-1
```

Verify:
- ✅ Origin Access Control is attached
- ✅ Custom error responses for 400 and 403
- ✅ Viewer protocol policy: redirect-to-https
- ✅ Compression: true
- ✅ Allowed methods: GET, HEAD

### 5. Verify S3 Bucket Policy

```powershell
aws s3api get-bucket-policy `
  --bucket adaptscaletechnologies.com `
  --region us-east-1 `
  --query Policy `
  --output text | ConvertFrom-Json | ConvertTo-Json -Depth 10
```

Should show:
- Principal: `cloudfront.amazonaws.com`
- Condition: `AWS:SourceArn` matching your CloudFront distribution

## Rollback (If Needed)

If you encounter issues and need to rollback:

### Rollback S3 Changes
```powershell
# Re-enable public access and add public policy
# (Not recommended for security reasons)
```

### Rollback CloudFront Changes
```powershell
aws cloudformation update-stack `
  --stack-name smart-atp-adaptscaletechnologies-cloudfront `
  --use-previous-template `
  --region us-east-1
```

## Troubleshooting

### Issue: "No updates are to be performed"
**Cause:** The stack is already up-to-date with the template.
**Solution:** This is expected if you've already run the update. No action needed.

### Issue: CloudFront update takes too long
**Cause:** CloudFront distributions take 15-30 minutes to update.
**Solution:** Wait patiently. You can monitor progress in the AWS Console.

### Issue: S3 bucket policy conflict
**Cause:** Existing bucket policy conflicts with new OAC policy.
**Solution:** The update script handles this automatically by replacing the policy.

### Issue: 403 errors after update
**Cause:** CloudFront distribution hasn't fully propagated yet.
**Solution:** Wait 5-10 minutes for CloudFront to propagate globally.

## Important Notes

1. **Backup:** CloudFormation maintains version history, so you can rollback if needed.

2. **Downtime:** Updates are performed in-place with minimal downtime. CloudFront continues serving cached content during updates.

3. **Cache Invalidation:** After updates, you may want to invalidate CloudFront cache:
   ```powershell
   aws cloudfront create-invalidation `
     --distribution-id $DIST_ID `
     --paths "/*" `
     --region us-east-1
   ```

4. **DNS:** No DNS changes are required. Your existing Route53 records continue to work.

5. **Certificate:** Your existing ACM certificate is maintained.

## Security Benefits

After these updates:

✅ **S3 bucket is private** - No direct public access
✅ **CloudFront-only access** - All traffic must go through CloudFront
✅ **Modern OAC** - Replaces deprecated Origin Access Identity
✅ **Method restrictions** - Only GET and HEAD allowed
✅ **HTTPS enforced** - All HTTP traffic redirected to HTTPS
✅ **SPA routing** - Proper error handling for client-side routing

## Next Steps

After successful updates:

1. ✅ Test your application thoroughly
2. ✅ Monitor CloudWatch logs for any errors
3. ✅ Update your documentation to reflect the new architecture
4. ✅ Consider enabling CloudFront access logs for security monitoring
5. ✅ Review CloudFront cache behavior and adjust TTLs if needed

## Questions?

If you encounter any issues or have questions, check:
- CloudFormation stack events in AWS Console
- CloudFront distribution settings
- S3 bucket policy and public access settings
