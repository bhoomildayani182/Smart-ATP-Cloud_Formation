# Module 06 - IAM Roles and Policies

## Overview
Creates 4 critical IAM roles that control access permissions for the entire Smart ATP infrastructure.

## IAM Roles Created

| Role Name | Purpose | Used By |
|-----------|---------|---------|
| `ecs-smart-atp-{client}-task-execution-role` | Pulls Docker images from ECR, retrieves secrets from Secrets Manager | ECS Service (startup) |
| `ecs-smart-atp-{client}-task-role` | Runtime permissions for containers (S3, SES, EventBridge, API Gateway, CloudWatch) | Running ECS containers |
| `ecs-smart-atp-{client}-codepipeline-role` | Deploys code, updates ECS services, manages pipeline artifacts | CI/CD Pipeline |
| `ecs-smart-atp-{client}-eventbridge-role` | Triggers scheduled tasks and event-driven workflows | EventBridge Rules |

## Dependencies

### Required (Must Deploy First)
- ✅ **Module 04 (S3)** - Provides File Storage Bucket ARN and Pipeline Artifacts Bucket Name

### Required By (Deploy After This Module)
- Module 07 (Secrets Manager)
- Module 08 (RDS Database)
- Module 09 (ECS Cluster)
- Module 13 (CodePipeline)
- Module 14 (EventBridge)

## Configuration

Edit the variables at the top of the deployment script:

```powershell
# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"
```

## Deployment Commands

### 1. Deploy IAM Stack

```powershell
# Navigate to the IAM module directory
cd d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation\06-iam

# Run the deployment script
.\deploy-module-06-iam.ps1
```

**Expected Duration:** 2-5 minutes

### 2. Validate Deployment

```powershell
# Run the validation script
.\validate-module-06-iam.ps1
```

## What the Deployment Script Does

1. **Validates Template** - Ensures CloudFormation template is syntactically correct
2. **Retrieves Parameters** - Gets S3 bucket ARNs from Module 04 stack
3. **Checks Stack Status** - Determines if stack exists (create vs update)
4. **Deploys Stack** - Creates or updates IAM roles with proper permissions
5. **Displays Outputs** - Shows all created role ARNs

## Important Notes

### CAPABILITY_NAMED_IAM Required
The script automatically includes `--capabilities CAPABILITY_NAMED_IAM` because we're creating named IAM roles. This is a CloudFormation requirement.

### Idempotent Deployment
You can run the deployment script multiple times:
- First run: Creates the stack
- Subsequent runs: Updates the stack if changes are detected

### Error Handling
If deployment fails, the script automatically shows recent CloudFormation events to help debug the issue.

## Stack Outputs

After successful deployment, you'll receive these outputs:

```
TaskExecutionRoleArn:
  arn:aws:iam::123456789012:role/ecs-smart-atp-{client}-task-execution-role

TaskRoleArn:
  arn:aws:iam::123456789012:role/ecs-smart-atp-{client}-task-role

CodePipelineRoleArn:
  arn:aws:iam::123456789012:role/ecs-smart-atp-{client}-codepipeline-role

EventBridgeRoleArn:
  arn:aws:iam::123456789012:role/ecs-smart-atp-{client}-eventbridge-role
```

## Permissions Granted

### Task Execution Role
- Pull Docker images from ECR
- Retrieve secrets from Secrets Manager
- Write logs to CloudWatch

### Task Role (Runtime Permissions)
- **S3:** Read/write/delete objects in file storage bucket
- **SES:** Send emails
- **EventBridge:** Publish events
- **API Gateway:** Invoke API endpoints and manage WebSocket connections
- **CloudWatch:** Create log groups and write logs
- **Secrets Manager:** 
    - `GetSecretValue`, `DescribeSecret`
    - `GetResourcePolicy` (Newly Added)
    - `ListSecretVersionIds` (Newly Added)
    - *Scope*: `arn:aws:secretsmanager:REGION:ACCOUNT:secret:prod/SmartATP/${ClientName}-*` (Synced with Secrets Manager naming)

### CodePipeline Role
- **S3:** Access pipeline artifacts bucket
- **ECS:** Describe and update services, register task definitions
- **IAM:** Pass Task Execution and Task Roles to ECS
- **CloudWatch:** Write pipeline logs

### EventBridge Role
- **ECS:** Run tasks
- **IAM:** Pass Task Execution and Task Roles to ECS
- **EventBridge:** Invoke API destinations

## Troubleshooting

### Error: "FileStorageBucketArn not found"
**Solution:** Deploy Module 04 (S3) first:
```powershell
cd ..\04-s3
.\deploy-module-04-s3.ps1
```

### Script Updates
The deployment script `deploy-module-06-iam.ps1` has been refactored to use `aws cloudformation deploy`. This ensures:
- **Idempotency**: Safely handles create vs update automatically.
- **Consistent Logging**: Uses the same live-icon logging system as RDS/ECS scripts.
- **Robustness**: Automatically waits for stack events in a background job.

### Error: "Insufficient permissions to create IAM roles"
**Solution:** Ensure your AWS credentials have IAM permissions:
- `iam:CreateRole`
- `iam:PutRolePolicy`
- `iam:AttachRolePolicy`
- `iam:PassRole`

## Next Steps

After successful deployment:

1. ✅ Deploy **Module 07 (Secrets Manager)**
   ```powershell
   cd ..\07-secrets
   .\deploy-module-07-secrets.ps1
   ```

2. ✅ Deploy **Module 08 (RDS Database)**
   ```powershell
   cd ..\08-database
   .\deploy-module-08-database.ps1
   ```

3. ✅ Deploy **Module 09 (ECS Cluster)**
   ```powershell
   cd ..\09-ecs
   .\deploy-module-09-ecs.ps1
   ```

## Files in This Module

- `roles-policies.yaml` - CloudFormation template defining all IAM roles
- `deploy-module-06-iam.ps1` - Deployment script
- `validate-module-06-iam.ps1` - Validation script
- `README.md` - This file
