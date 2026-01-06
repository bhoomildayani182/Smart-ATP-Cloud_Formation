# Module 4: S3 Buckets - Deploy & Validate

## 📋 What This Creates

**3 S3 Buckets:**

1. **Frontend Hosting** - `{domain-name}`
   - Static website enabled
   - Public read access
   - CORS: GET, HEAD

2. **File Storage** - `ecs-smart-atp-{client}-file-storage`
   - Private access
   - Encryption enabled
   - Versioning enabled
   - CORS: GET, HEAD (MaxAge: 3600)

3. **Pipeline Artifacts** - `pipeline-imagedefinitions-{client}`
   - Stores imagedefinitions.zip files
   - Private access
   - Encryption enabled

---

## 🚀 Deploy Commands

### Step 1: Validate Template

```powershell
aws cloudformation validate-template --template-body file://04-s3/buckets.yaml
```

### Step 2: Deploy Stack

**Choose your domain:**

```powershell
# Option 1: Using gujaratyoga.com
aws cloudformation create-stack `
  --stack-name smart-atp-gujaratyoga-s3 `
  --template-body file://04-s3/buckets.yaml `
  --parameters `
    ParameterKey=ClientName,ParameterValue=gujaratyoga `
    ParameterKey=DomainName,ParameterValue=gujaratyoga.com `
  --region us-east-1

# Option 2: Using a test domain
aws cloudformation create-stack `
  --stack-name smart-atp-test-s3 `
  --template-body file://04-s3/buckets.yaml `
  --parameters `
    ParameterKey=ClientName,ParameterValue=testclient `
    ParameterKey=DomainName,ParameterValue=testclient.example.com `
  --region us-east-1
```

### Step 3: Wait for Completion

```powershell
# Wait (2-3 minutes)
aws cloudformation wait stack-create-complete --stack-name smart-atp-gujaratyoga-s3
```

---

## ✅ Verify Deployment

### Check Stack Status

```powershell
aws cloudformation describe-stacks `
  --stack-name smart-atp-gujaratyoga-s3 `
  --query "Stacks[0].StackStatus" `
  --output text
```

**Expected:** `CREATE_COMPLETE`

### List Buckets

```powershell
# List all S3 buckets
aws s3 ls | findstr "gujaratyoga"
```

**Expected Output:**
```
gujaratyoga.com
ecs-smart-atp-gujaratyoga-file-storage
pipeline-imagedefinitions-gujaratyoga
```

### Get Stack Outputs

```powershell
aws cloudformation describe-stacks `
  --stack-name smart-atp-gujaratyoga-s3 `
  --query "Stacks[0].Outputs" `
  --output table
```

**Expected:** Shows bucket names, ARNs, and website URL

---

## 🧪 Test Bucket Configurations

### 1. Verify Frontend Bucket (Static Website)

```powershell
# Check website configuration
aws s3api get-bucket-website --bucket gujaratyoga.com

# Check public access
aws s3api get-bucket-policy --bucket gujaratyoga.com
```

**Expected:** 
- Index document: `index.html`
- Public read policy exists

### 2. Verify File Storage Bucket (CORS)

```powershell
# Check CORS configuration
aws s3api get-bucket-cors --bucket ecs-smart-atp-gujaratyoga-file-storage
```

**Expected Output:**
```json
{
    "CORSRules": [
        {
            "AllowedHeaders": ["*"],
            "AllowedMethods": ["GET", "HEAD"],
            "AllowedOrigins": ["*"],
            "MaxAgeSeconds": 3600
        }
    ]
}
```

### 3. Verify Encryption

```powershell
# Check file storage encryption
aws s3api get-bucket-encryption --bucket ecs-smart-atp-gujaratyoga-file-storage

# Check pipeline encryption
aws s3api get-bucket-encryption --bucket pipeline-imagedefinitions-gujaratyoga
```

**Expected:** AES256 encryption enabled

### 4. Verify Versioning

```powershell
# Check file storage versioning
aws s3api get-bucket-versioning --bucket ecs-smart-atp-gujaratyoga-file-storage
```

**Expected:** `Status: Enabled`

---

## 📤 Test Upload (Optional)

### Upload to Pipeline Bucket

```powershell
# Create test zip files
echo "test" > imagedefinitions.json
Compress-Archive -Path imagedefinitions.json -DestinationPath imagedefinitions.zip

# Upload
aws s3 cp imagedefinitions.zip s3://pipeline-imagedefinitions-gujaratyoga/

# Verify
aws s3 ls s3://pipeline-imagedefinitions-gujaratyoga/
```

---

## 🗑️ Delete Stack (If Needed)

```powershell
# Empty buckets first
aws s3 rm s3://gujaratyoga.com --recursive
aws s3 rm s3://ecs-smart-atp-gujaratyoga-file-storage --recursive
aws s3 rm s3://pipeline-imagedefinitions-gujaratyoga --recursive

# Delete stack
aws cloudformation delete-stack --stack-name smart-atp-gujaratyoga-s3
```

---

## 📊 Summary

| Bucket | Name | Purpose | Access |
|--------|------|---------|--------|
| Frontend | `{domain}` | Static website | Public |
| File Storage | `ecs-smart-atp-{client}-file-storage` | User uploads | Private |
| Pipeline | `pipeline-imagedefinitions-{client}` | CI/CD artifacts | Private |

---

## ⏱️ Timeline

- Template validation: Instant
- Stack creation: 2-3 minutes
- **Total: ~3 minutes**

---

**Ready to deploy!** 🚀
