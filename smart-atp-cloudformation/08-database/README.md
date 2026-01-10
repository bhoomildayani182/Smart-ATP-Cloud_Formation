# Smart ATP - RDS Database Module
This module provides a production-ready MySQL RDS database configuration for Smart ATP. It uses a nested stack architecture to manage dependencies like networking, secrets, and parameter groups.

## Components

| File | Description |
|------|-------------|
| `module.yaml` | **Orchestration Template**. The main entry point that deploys networking, secrets, and the database in the correct order using Nested Stacks. |
| `rds.yaml` | **Database Stack**. Defines the RDS MySQL instance, subnet group, and security settings. |
| `parameter-group.yaml` | **Configuration**. Defines custom MySQL parameters (e.g., `lower_case_table_names`). |
| `DEPLOY.md` | **Deployment Guide**. Detailed step-by-step instructions for deploying this module. |

## Quick Start (Local Development)

For local development without uploading templates to S3, use the PowerShell script:

```powershell
# Deploy everything (Networking + Secrets + RDS)
pwsh ./deploy-module-08-rds.ps1 -ClientName "staging"
```

## Production Deployment

For production, verify templates are in the `smart-atp-cfn-templates` S3 bucket and use the orchestration template:

```bash
aws cloudformation create-stack \
  --stack-name smart-atp-staging-rds-module \
  --template-body file://08-database/module.yaml \
  --parameters file://parameters/rds-module.json \
  --capabilities CAPABILITY_IAM CAPABILITY_NAMED_IAM
```

## Deployment Checklist & Important Notes

Before deploying, ensure the following:

*   **Secret Naming Constraint**: Secrets are named `prod/SmartATP/${ClientName}/...`.
    *   **YAML Escaping**: In `secrets-manager.yaml`, `ExcludeCharacters` MUST use double backslash (`"\\"` or `'\'`) or single quotes without backslash to prevent YAML parsing errors (e.g., `ExcludeCharacters: '"@/\\'`). A trailing backslash escapes the closing quote!
*   **Parameter Casing**:
    *   `EnableMultiAZ` MUST be lowercase `"true"` or `"false"`. Mixed case like `"False"` will cause CloudFormation validation errors.
    *   `ClientName` MUST be lowercase alphanumeric with hyphens (e.g., `adaptscaletechnologies`).
*   **Stack Status Handling**:
    *   The deployment script `deploy-module-08-rds.ps1` now automatically handles failed stacks. It detects states like `ROLLBACK_COMPLETE` and deletes the stack before re-creating it.
*   **Engine Version**: The default MySQL engine version is now `8.0.43` (previously `8.0.35`). ensure your parameter group family matches.
*   **S3 Templates**: For nested stack deployment (`module.yaml`), all child templates (`vpc.yaml`, `secrets-manager.yaml`, `rds.yaml`, etc.) MUST be uploaded to the `TemplatesBucketName` S3 bucket first.

## Changelog / Recent Updates

### Automation Script (`deploy-module-08-rds.ps1`)
*   **Auto-Cleanup**: Added `Get-StackStatusOrCleanup` function to auto-delete stacks in `ROLLBACK_COMPLETE` or failed states.
*   **Type Safety**: Fixed `EnableMultiAZ` parameter passing by explicitly converting to lowercase string (`.ToString().ToLower()`) to match allowed values.
*   **Parameter Files**: Updated to support loading parameters from JSON files (e.g., `parameters/secret.json`).

### Templates
*   **Secrets Manager (`secrets-manager.yaml`)**:
    *   Updated secret naming convention to `prod/SmartATP/${ClientName}/app`, `/jwt`, and `/apikey`.
    *   Fixed `ExcludeCharacters` YAML escaping bug that caused "Invalid Name" errors.
*   **RDS (`rds.yaml`)**:
    *   Updated default `EngineVersion` to `8.0.43`.
    *   Added explicit `Default: "false"` for `EnableMultiAZ` parameter.
    *   **Added `DeletionPolicy: Retain`** to `DBSubnetGroup` to prevent accidental loss of network configuration.
    *   **Updated Schedules**:
        *   Backup Window: `19:00-20:00` UTC
        *   Maintenance Window: `sun:20:00-sun:21:00` UTC
*   **Parameter Group (`parameter-group.yaml`)**:
    *   **Added `DeletionPolicy: Retain`** to prevent accidental deletion of custom DB parameters.
*   **CloudFront (`distribution.yaml`)**:
    *   Migrated from OAI to **Origin Access Control (OAC)** for better S3 security.
    *   Added `CachePolicyId` and `OriginRequestPolicyId` (Managed Policies).
    *   Updated `HttpVersion` to `http2and3`.
*   **CloudFront Function (`function.yaml`)**:
    *   Updated URL rewrite logic to handle paths without extensions or trailing slashes correctly for SPA routing.

See [DEPLOY.md](DEPLOY.md) for full documentation.
