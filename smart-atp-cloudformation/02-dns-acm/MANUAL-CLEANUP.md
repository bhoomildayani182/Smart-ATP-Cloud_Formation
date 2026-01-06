# Module 2: Manual Cleanup & Deploy (GUARANTEED TO WORK)

## ⚠️ The Problem

The CNAME validation record `_2e452aa40837f80d3722d68d281d19d6.gujaratyoga.com` keeps existing from previous failed attempts, causing new deployments to fail.

## ✅ SOLUTION: Manual Cleanup via AWS Console

### Step 1: Delete Hosted Zone Manually

1. Go to **AWS Console** → **Route 53** → **Hosted zones**
2. Find `gujaratyoga.com` hosted zone
3. Click on it
4. **Delete ALL records** except NS and SOA:
   - Look for CNAME record starting with `_2e452aa40837f80d3722d68d281d19d6`
   - Delete it
   - Delete any other CNAME records
5. Go back to hosted zones list
6. **Delete the hosted zone** completely

### Step 2: Delete Failed CloudFormation Stacks

```powershell
# Delete all failed stacks
aws cloudformation delete-stack --stack-name smart-atp-gujaratyoga-dns
aws cloudformation delete-stack --stack-name smart-atp-gujaratyoga-certificate

# Wait for deletion
Start-Sleep -Seconds 30
```

### Step 3: Verify Everything is Clean

```powershell
# Check hosted zones (should be empty)
aws route53 list-hosted-zones --query "HostedZones[?Name=='gujaratyoga.com.']"

# Check certificates (should be empty)
aws acm list-certificates --query "CertificateSummaryList[?contains(DomainName,'gujaratyoga')]"
```

Both should return empty results.

### Step 4: Deploy Fresh

```powershell
aws cloudformation create-stack `
  --stack-name smart-atp-gujaratyoga-dns `
  --template-body file://02-dns-acm/certificate.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=gujaratyoga.com `
  --region us-east-1
```

### Step 5: Monitor

```powershell
# Watch status
aws cloudformation describe-stacks --stack-name smart-atp-gujaratyoga-dns --query "Stacks[0].StackStatus" --output text

# If it fails again, check events
aws cloudformation describe-stack-events --stack-name smart-atp-gujaratyoga-dns --max-items 10
```

---

## 🎯 Alternative: Skip CloudFormation for Certificate

Since CloudFormation keeps having issues with DNS validation, you can:

1. **Use CloudFormation for Hosted Zone only**
2. **Create certificate manually via AWS Console**

This is actually simpler and avoids all the CNAME conflicts!

### Simplified Approach:

```powershell
# 1. Create hosted zone only (no certificate)
# Edit certificate.yaml to remove Certificate resource

# 2. Deploy just hosted zone
aws cloudformation create-stack ...

# 3. Go to AWS Console → ACM
# 4. Request certificate manually
# 5. Click "Create records in Route53" button
# 6. Done!
```

---

**Recommendation**: Use the manual AWS Console approach for the certificate. It's much simpler and avoids all these CloudFormation conflicts.
