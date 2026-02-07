# Dynamic S3 Bucket Naming - Summary

## Changes Made

All CloudFormation templates and deployment scripts now use **dynamic S3 bucket naming** based on client name.

### Bucket Naming Convention

**Pattern**: `smart-atp-{clientname}-cfn-templates`

**Examples**:
- Client: `adaptscaletechnologies` → Bucket: `smart-atp-adaptscaletechnologies-cfn-templates`
- Client: `acme-corp` → Bucket: `smart-atp-acme-corp-cfn-templates`
- Client: `example-inc` → Bucket: `smart-atp-example-inc-cfn-templates`

---

## Files Updated

### 1. Upload Script ✅
**File**: [`upload-templates-to-s3.ps1`](file:///d:/Bhoomil_PC/smart-atp/smart-atp-cloudformation/upload-templates-to-s3.ps1)

**Changes**:
- Added `-ClientName` parameter (required)
- Added `-Region` parameter (optional, default: `us-east-1`)
- Dynamic bucket name: `smart-atp-$ClientName-cfn-templates`
- Handles region-specific bucket creation

**Usage**:
```powershell
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies -Region us-west-2
```

### 2. Infrastructure Stack Template ✅
**File**: [`infrastructure-stack.yaml`](file:///d:/Bhoomil_PC/smart-atp/smart-atp-cloudformation/infrastructure-stack.yaml)

**Changes**:
- Removed default value from `TemplatesBucketName` parameter
- Updated description to show example format
- Now **requires** bucket name to be passed as parameter

### 3. Application Stack Template ✅
**File**: [`application-stack.yaml`](file:///d:/Bhoomil_PC/smart-atp/smart-atp-cloudformation/application-stack.yaml)

**Changes**:
- Removed default value from `TemplatesBucketName` parameter
- Updated description to show example format
- Now **requires** bucket name to be passed as parameter

### 4. Infrastructure Deployment Script ✅
**File**: [`deploy-infrastructure-stack.ps1`](file:///d:/Bhoomil_PC/smart-atp/smart-atp-cloudformation/deploy-infrastructure-stack.ps1)

**Changes**:
- Uses dynamic bucket name: `smart-atp-$ClientName-cfn-templates`
- Passes bucket name to background job
- Automatically constructs bucket name from `ClientName` parameter

### 5. Application Deployment Script ✅
**File**: [`deploy-application-stack.ps1`](file:///d:/Bhoomil_PC/smart-atp/smart-atp-cloudformation/deploy-application-stack.ps1)

**Changes**:
- Uses dynamic bucket name: `smart-atp-$ClientName-cfn-templates`
- Passes bucket name to background job
- Automatically constructs bucket name from `ClientName` parameter

---

## Deployment Workflow

### Step 1: Upload Templates to S3

```powershell
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies
```

This creates bucket: `smart-atp-adaptscaletechnologies-cfn-templates`

### Step 2: Deploy Infrastructure Stack

```powershell
.\deploy-infrastructure-stack.ps1 -ClientName adaptscaletechnologies
```

The script automatically:
1. Constructs bucket name: `smart-atp-adaptscaletechnologies-cfn-templates`
2. Passes it to `aws cloudformation deploy --s3-bucket`
3. Reads parameters from `parameters/adaptscaletechnologies.json`

### Step 3: Deploy Application Stack

```powershell
.\deploy-application-stack.ps1 -ClientName adaptscaletechnologies
```

The script automatically:
1. Constructs bucket name: `smart-atp-adaptscaletechnologies-cfn-templates`
2. Passes it to `aws cloudformation deploy --s3-bucket`
3. Reads parameters from `parameters/adaptscaletechnologies.json`

---

## Parameter Files

Your parameter files (`parameters/{clientname}.json`) should include:

```json
[
  {
    "ParameterKey": "ClientName",
    "ParameterValue": "adaptscaletechnologies"
  },
  {
    "ParameterKey": "TemplatesBucketName",
    "ParameterValue": "smart-atp-adaptscaletechnologies-cfn-templates"
  },
  {
    "ParameterKey": "DomainName",
    "ParameterValue": "adaptscaletechnologies.com"
  },
  {
    "ParameterKey": "HostedZoneId",
    "ParameterValue": "Z..."
  }
]
```

**IMPORTANT**: The `TemplatesBucketName` value must match the bucket created by `upload-templates-to-s3.ps1`.

---

## Verification

### Check Bucket Exists

```powershell
aws s3 ls s3://smart-atp-adaptscaletechnologies-cfn-templates/ --region us-east-1
```

### Check Templates Uploaded

```powershell
aws s3 ls s3://smart-atp-adaptscaletechnologies-cfn-templates/ --recursive --region us-east-1
```

### Check Stack Uses Correct Bucket

```powershell
aws cloudformation describe-stacks `
  --stack-name smart-atp-adaptscaletechnologies-infrastructure `
  --region us-east-1 `
  --query "Stacks[0].Parameters[?ParameterKey=='TemplatesBucketName'].ParameterValue" `
  --output text
```

---

## Multi-Client Support

You can now deploy for multiple clients without conflicts:

```powershell
# Client 1: adaptscaletechnologies
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies
.\deploy-infrastructure-stack.ps1 -ClientName adaptscaletechnologies
.\deploy-application-stack.ps1 -ClientName adaptscaletechnologies

# Client 2: acme-corp
.\upload-templates-to-s3.ps1 -ClientName acme-corp
.\deploy-infrastructure-stack.ps1 -ClientName acme-corp
.\deploy-application-stack.ps1 -ClientName acme-corp

# Client 3: example-inc
.\upload-templates-to-s3.ps1 -ClientName example-inc
.\deploy-infrastructure-stack.ps1 -ClientName example-inc
.\deploy-application-stack.ps1 -ClientName example-inc
```

Each client gets their own:
- ✅ S3 bucket for templates
- ✅ Infrastructure stack
- ✅ Application stack
- ✅ All AWS resources

---

## Benefits

1. **No Conflicts**: Each client has their own template bucket
2. **Consistent Naming**: All resources follow same pattern
3. **Easy Management**: Clear separation between clients
4. **Scalable**: Add new clients without modifying code
5. **Traceable**: Bucket name clearly identifies client

---

## Troubleshooting

### Bucket name mismatch error

```
Error: Template URL references bucket 'smart-atp-cfn-templates' but parameter specifies 'smart-atp-adaptscaletechnologies-cfn-templates'
```

**Solution**: Ensure parameter file has correct `TemplatesBucketName`:
```json
{
  "ParameterKey": "TemplatesBucketName",
  "ParameterValue": "smart-atp-adaptscaletechnologies-cfn-templates"
}
```

### Bucket doesn't exist

```
Error: The specified bucket does not exist
```

**Solution**: Run upload script first:
```powershell
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies
```

### Template not found in bucket

```
Error: Template URL not found
```

**Solution**: Re-upload templates:
```powershell
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies
```
