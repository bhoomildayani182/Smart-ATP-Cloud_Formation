# Upload Templates to S3 - Usage Guide

## Quick Start

```powershell
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies
```

## With Custom Region

```powershell
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies -Region us-west-2
```

## What It Does

1. **Creates S3 bucket** (if doesn't exist):
   - Bucket name: `smart-atp-{clientname}-cfn-templates`
   - Example: `smart-atp-adaptscaletechnologies-cfn-templates`

2. **Enables versioning** on the bucket

3. **Uploads all YAML files** from the current directory and subdirectories

4. **Preserves directory structure** in S3

## Parameters

| Parameter | Required | Default | Description |
|-----------|----------|---------|-------------|
| `ClientName` | ✅ Yes | - | Client name (lowercase, alphanumeric + hyphens) |
| `Region` | ❌ No | `us-east-1` | AWS region for bucket |

## Examples

### For Different Clients

```powershell
# Client: adaptscaletechnologies
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies

# Client: acme-corp
.\upload-templates-to-s3.ps1 -ClientName acme-corp

# Client: example-inc
.\upload-templates-to-s3.ps1 -ClientName example-inc
```

### Different Regions

```powershell
# US East (default)
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies -Region us-east-1

# US West
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies -Region us-west-2

# EU
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies -Region eu-west-1

# Asia Pacific
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies -Region ap-southeast-1
```

## Using Templates in CloudFormation

After upload, reference templates using:

```yaml
# In nested stack or StackSet
TemplateURL: https://smart-atp-adaptscaletechnologies-cfn-templates.s3.us-east-1.amazonaws.com/01-networking/vpc.yaml
```

Or via AWS CLI:

```powershell
aws cloudformation create-stack `
  --stack-name my-stack `
  --template-url https://smart-atp-adaptscaletechnologies-cfn-templates.s3.us-east-1.amazonaws.com/01-networking/vpc.yaml `
  --region us-east-1
```

## Bucket Structure

```
smart-atp-adaptscaletechnologies-cfn-templates/
├── 01-networking/
│   └── vpc.yaml
├── 03-ecr/
│   └── repositories.yaml
├── 04-s3/
│   ├── file-storage.yaml
│   └── pipeline-artifacts.yaml
├── 05-cloudfront/
│   └── distribution.yaml
├── 06-iam/
│   └── roles-policies.yaml
├── 07-secrets/
│   └── secrets-manager.yaml
├── 08-database/
│   ├── parameter-group.yaml
│   └── rds.yaml
└── ...
```

## Verification

Check uploaded templates:

```powershell
aws s3 ls s3://smart-atp-adaptscaletechnologies-cfn-templates/ --recursive --region us-east-1
```

Download a specific template:

```powershell
aws s3 cp s3://smart-atp-adaptscaletechnologies-cfn-templates/01-networking/vpc.yaml . --region us-east-1
```

## Troubleshooting

### Bucket already exists (owned by someone else)

```
Error: BucketAlreadyExists
```

**Solution**: Use a different client name or add a suffix:
```powershell
.\upload-templates-to-s3.ps1 -ClientName adaptscaletechnologies-prod
```

### Permission denied

```
Error: Access Denied
```

**Solution**: Ensure your AWS credentials have S3 permissions:
- `s3:CreateBucket`
- `s3:PutObject`
- `s3:PutBucketVersioning`

### Invalid client name

```
ERROR: Invalid ClientName: 'AdaptScale Technologies'
```

**Solution**: Use lowercase alphanumeric with hyphens only:
```powershell
.\upload-templates-to-s3.ps1 -ClientName adaptscale-technologies
```

## Cleanup

To delete the bucket and all templates:

```powershell
# Delete all objects first
aws s3 rm s3://smart-atp-adaptscaletechnologies-cfn-templates/ --recursive --region us-east-1

# Delete bucket
aws s3api delete-bucket --bucket smart-atp-adaptscaletechnologies-cfn-templates --region us-east-1
```
