# Smart ATP CloudFormation Infrastructure

## Overview

This project provides a complete, production-ready CloudFormation infrastructure for Smart ATP using a nested stack architecture. It automates the deployment of the entire AWS infrastructure for multiple clients using parameters only.

## Architecture

The infrastructure consists of:

- **Frontend**: Static website hosted on S3, served via CloudFront with custom domain
- **Backend API**: ECS Fargate service behind Application Load Balancer
- **Report Service**: ECS Fargate service behind Network Load Balancer (TCP-based)
- **Worker Service**: ECS Fargate service for background jobs
- **Database**: RDS MySQL with encryption and automated backups
- **WebSocket**: API Gateway WebSocket for real-time communication
- **CI/CD**: CodePipeline for automated deployments
- **Event-Driven**: EventBridge for scheduled and event-driven workflows

## Prerequisites

Before deploying this infrastructure, ensure you have:

1. **AWS Account** with admin access
2. **AWS CLI** installed and configured
3. **Route53 Hosted Zone** for your domain (e.g., `smartatp.com`)
4. **Domain registered** and pointing to Route53
5. **Azure DevOps pipelines** configured (external to CloudFormation)
6. **S3 bucket** for storing CloudFormation templates (for nested stacks)

## Project Structure

```
smart-atp-cloudformation/
├── root.yaml                          # Root orchestration stack
├── parameters/                        # Parameter files for each client
│   ├── ruhof.json
│   ├── staging.json
│   └── pctest.json
├── 01-networking/                     # VPC, subnets, security groups
├── 02-dns-acm/                        # SSL certificates and DNS records
├── 03-ecr/                            # Container registries
├── 04-s3/                             # S3 buckets
├── 05-cloudfront/                     # CloudFront distribution
├── 06-iam/                            # IAM roles and policies
├── 07-secrets/                        # Secrets Manager
├── 08-database/                       # RDS MySQL
├── 09-ecs/                            # ECS cluster and task definitions
├── 10-load-balancing/                 # ALB and NLB
├── 11-services/                       # ECS services
├── 12-apigateway/                     # WebSocket API
├── 13-pipeline/                       # CodePipelines
└── 14-eventbridge/                    # EventBridge rules and destinations
```

## Deployment Steps

### Step 1: Upload Templates to S3

First, create an S3 bucket to host your CloudFormation templates:

```bash
# Create S3 bucket for templates
aws s3 mb s3://smart-atp-cloudformation-templates

# Upload all nested templates
aws s3 sync . s3://smart-atp-cloudformation-templates/ \
  --exclude "*.md" \
  --exclude "*.json" \
  --exclude ".git/*"
```

### Step 2: Update Root Template

Edit `root.yaml` and update the `TemplateURL` properties to point to your S3 bucket:

```yaml
TemplateURL: !Sub 'https://s3.amazonaws.com/smart-atp-cloudformation-templates/01-networking/vpc.yaml'
```

Replace `smart-atp-cloudformation-templates` with your bucket name.

### Step 3: Customize Parameters

Edit the parameter files in `parameters/` directory for your specific deployment:

- `parameters/ruhof.json` - Production deployment for ruhof client
- `parameters/staging.json` - Staging environment
- `parameters/pctest.json` - Production deployment for pctest client

### Step 4: Validate Templates

Validate all templates before deployment:

```bash
# Validate root template
aws cloudformation validate-template \
  --template-body file://root.yaml

# Validate nested templates (example)
aws cloudformation validate-template \
  --template-body file://01-networking/vpc.yaml
```

### Step 5: Deploy the Stack

Deploy the root stack with your chosen parameters:

```bash
# Deploy for ruhof client
aws cloudformation create-stack \
  --stack-name smart-atp-ruhof \
  --template-body file://root.yaml \
  --parameters file://parameters/ruhof.json \
  --capabilities CAPABILITY_NAMED_IAM \
  --region us-east-1

# Monitor deployment
aws cloudformation describe-stacks \
  --stack-name smart-atp-ruhof \
  --query 'Stacks[0].StackStatus'

# Watch events
aws cloudformation describe-stack-events \
  --stack-name smart-atp-ruhof \
  --max-items 10
```

### Step 6: Wait for Completion

The deployment will take approximately 30-45 minutes. Monitor progress:

```bash
# Wait for stack creation
aws cloudformation wait stack-create-complete \
  --stack-name smart-atp-ruhof
```

### Step 7: Retrieve Outputs

Once deployment is complete, retrieve the stack outputs:

```bash
aws cloudformation describe-stacks \
  --stack-name smart-atp-ruhof \
  --query 'Stacks[0].Outputs'
```

Key outputs include:
- `FrontendUrl` - Frontend website URL
- `AdminUrl` - Admin panel URL
- `ApiUrl` - API endpoint URL
- `ReportUrl` - Report service URL
- `WebSocketUrl` - WebSocket connection URL
- `DatabaseEndpoint` - RDS endpoint
- `SecretName` - Secrets Manager secret name

## Post-Deployment Configuration

### 1. Push Docker Images to ECR

After deployment, push your Docker images to the ECR repositories:

```bash
# Get ECR login
aws ecr get-login-password --region us-east-1 | \
  docker login --username AWS --password-stdin <account-id>.dkr.ecr.us-east-1.amazonaws.com

# Tag and push API image
docker tag smart-atp-api:latest <account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-ruhof:latest
docker push <account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-ruhof:latest

# Tag and push Report image
docker tag smart-atp-report:latest <account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-ruhof-report:latest
docker push <account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-ruhof-report:latest

# Tag and push Worker image
docker tag smart-atp-worker:latest <account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-ruhof-worker:latest
docker push <account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-ruhof-worker:latest
```

### 2. Update Secrets Manager

Add additional secrets to Secrets Manager:

```bash
# Update the secret with additional values
aws secretsmanager update-secret \
  --secret-id prod/SmartATP/ruhof \
  --secret-string '{
    "DB_HOST": "your-rds-endpoint",
    "DB_USER": "admin",
    "DB_PASSWORD": "auto-generated-password",
    "DB_NAME": "smartatp",
    "JWT_SECRET": "your-jwt-secret",
    "API_KEY": "your-api-key",
    "SMTP_HOST": "email-smtp.us-east-1.amazonaws.com",
    "SMTP_USER": "your-smtp-user",
    "SMTP_PASSWORD": "your-smtp-password"
  }'
```

### 3. Upload Frontend to S3

Upload your frontend build to the S3 bucket:

```bash
# Build frontend
cd frontend
npm run build

# Upload to S3
aws s3 sync dist/ s3://ruhof.smartatp.com/ --delete

# Invalidate CloudFront cache
aws cloudfront create-invalidation \
  --distribution-id <distribution-id> \
  --paths "/*"
```

### 4. Configure CodePipeline

Upload `imagedefinitions.json` files to the pipeline artifacts bucket:

```bash
# Create imagedefinitions.json for API
echo '[
  {
    "name": "ecs-smart-atp-ruhof-container",
    "imageUri": "<account-id>.dkr.ecr.us-east-1.amazonaws.com/ecs-smart-atp-ruhof:latest"
  }
]' > imagedefinitions.json

# Zip and upload
zip imagedefinitions.zip imagedefinitions.json
aws s3 cp imagedefinitions.zip s3://pipeline-imagedefinitions-ruhof/

# Repeat for Report and Worker services
```

### 5. Initialize Database

Connect to RDS and initialize the database schema:

```bash
# Get database credentials from Secrets Manager
aws secretsmanager get-secret-value \
  --secret-id prod/SmartATP/ruhof \
  --query SecretString --output text

# Connect to RDS (from EC2 instance or via bastion host)
mysql -h <rds-endpoint> -u admin -p smartatp < schema.sql
```

## Updating the Stack

To update an existing stack:

```bash
# Update stack
aws cloudformation update-stack \
  --stack-name smart-atp-ruhof \
  --template-body file://root.yaml \
  --parameters file://parameters/ruhof.json \
  --capabilities CAPABILITY_NAMED_IAM

# Monitor update
aws cloudformation wait stack-update-complete \
  --stack-name smart-atp-ruhof
```

## Rollback Procedures

If deployment fails or you need to rollback:

```bash
# Rollback to previous version
aws cloudformation cancel-update-stack \
  --stack-name smart-atp-ruhof

# Or delete and recreate (WARNING: This will delete all resources)
aws cloudformation delete-stack \
  --stack-name smart-atp-ruhof

# Wait for deletion
aws cloudformation wait stack-delete-complete \
  --stack-name smart-atp-ruhof
```

## Multi-Client Deployment

To deploy for multiple clients, simply deploy the root stack multiple times with different parameters:

```bash
# Deploy for ruhof
aws cloudformation create-stack \
  --stack-name smart-atp-ruhof \
  --template-body file://root.yaml \
  --parameters file://parameters/ruhof.json \
  --capabilities CAPABILITY_NAMED_IAM

# Deploy for staging
aws cloudformation create-stack \
  --stack-name smart-atp-staging \
  --template-body file://root.yaml \
  --parameters file://parameters/staging.json \
  --capabilities CAPABILITY_NAMED_IAM

# Deploy for pctest
aws cloudformation create-stack \
  --stack-name smart-atp-pctest \
  --template-body file://root.yaml \
  --parameters file://parameters/pctest.json \
  --capabilities CAPABILITY_NAMED_IAM
```

Each deployment creates a completely isolated environment.

## Monitoring and Logging

### CloudWatch Logs

View ECS task logs:

```bash
# API logs
aws logs tail /ecs/smart-atp-ruhof-api --follow

# Report logs
aws logs tail /ecs/smart-atp-ruhof-report --follow

# Worker logs
aws logs tail /ecs/smart-atp-ruhof-worker --follow
```

### CloudWatch Metrics

Monitor ECS services:

```bash
# Get service metrics
aws cloudwatch get-metric-statistics \
  --namespace AWS/ECS \
  --metric-name CPUUtilization \
  --dimensions Name=ServiceName,Value=ecs-smart-atp-ruhof-service \
               Name=ClusterName,Value=ecs-smart-atp-ruhof-cluster \
  --start-time 2024-01-01T00:00:00Z \
  --end-time 2024-01-01T23:59:59Z \
  --period 3600 \
  --statistics Average
```

## Troubleshooting

### Stack Creation Failed

1. Check CloudFormation events:
   ```bash
   aws cloudformation describe-stack-events \
     --stack-name smart-atp-ruhof \
     --max-items 20
   ```

2. Look for `CREATE_FAILED` or `ROLLBACK_IN_PROGRESS` events
3. Check the `ResourceStatusReason` for error details

### ECS Tasks Not Starting

1. Check ECS service events:
   ```bash
   aws ecs describe-services \
     --cluster ecs-smart-atp-ruhof-cluster \
     --services ecs-smart-atp-ruhof-service
   ```

2. Check task logs in CloudWatch
3. Verify ECR images exist and are accessible
4. Check IAM role permissions

### Database Connection Issues

1. Verify security group rules allow traffic from ECS tasks
2. Check RDS instance status
3. Verify Secrets Manager contains correct credentials
4. Test connection from ECS task

### CloudFront Not Serving Content

1. Verify S3 bucket has content
2. Check CloudFront distribution status
3. Verify DNS records point to CloudFront
4. Check Origin Access Identity permissions

## Cost Estimation

Approximate monthly costs for production deployment:

- **ECS Fargate**: $50-150 (depending on task count and size)
- **RDS MySQL**: $30-100 (depending on instance class)
- **ALB/NLB**: $20-40
- **CloudFront**: $10-50 (depending on traffic)
- **S3**: $5-20
- **NAT Gateway**: $30-50
- **Data Transfer**: Variable

**Total**: ~$150-400/month per client

For staging environments with smaller instances, costs can be reduced to ~$50-100/month.

## Security Best Practices

1. **Secrets Management**: All sensitive data stored in Secrets Manager
2. **Encryption**: RDS encryption at rest, HTTPS everywhere
3. **Network Isolation**: Private subnets for ECS tasks and RDS
4. **IAM Least Privilege**: Minimal permissions for all roles
5. **Deletion Protection**: Enabled for RDS and ALB
6. **Backup**: Automated RDS backups with 7-day retention
7. **Monitoring**: CloudWatch Logs and Container Insights enabled

## Support and Maintenance

### Regular Maintenance Tasks

1. **Update Docker images** via Azure DevOps pipelines
2. **Monitor CloudWatch** metrics and logs
3. **Review RDS backups** and test restore procedures
4. **Update SSL certificates** (auto-renewed by ACM)
5. **Review and rotate secrets** periodically
6. **Update ECS task definitions** for security patches

### Backup and Disaster Recovery

1. **RDS Automated Backups**: 7-day retention
2. **RDS Manual Snapshots**: Create before major changes
3. **S3 Versioning**: Enabled for file storage bucket
4. **CloudFormation Templates**: Version controlled in Git
5. **Multi-AZ**: Enabled for production RDS instances

## License

This CloudFormation infrastructure is proprietary to Smart ATP.

## Contact

For issues or questions, contact the DevOps team.
