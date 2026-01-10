# Smart ATP - ECS Module

This module orchestrates the **Elastic Container Service (ECS)** infrastructure for Smart ATP. It deploys the ECS Cluster and the Fargate Task Definitions for the backend services (API, Report, Worker).

## Components

| File | Description |
|------|-------------|
| `cluster.yaml` | Defines the ECS Cluster with Container Insights and Capacity Providers (Fargate/Fargate Spot). |
| `task-definitions.yaml` | Defines the Fargate Task Definitions for API, Report, and Worker services, including container images, environment variables, secrets, and logging. |

## Prerequisites

This module is the **final layer** of the infrastructure and depends on **ALL** other modules being deployed first:
*   **01-networking**: VPC and Subnets.
*   **03-ecr**: Container Repositories (must contain images tagged `latest`).
*   **04-s3**: Artifact and Storage buckets.
*   **06-iam**: Execution and Task Roles.
*   **07-secrets**: Database credentials.
*   **08-database**: RDS Instance.

## Deployment

We have provided automated scripts in the project root to handle validation and deployment.

### 1. Validation
Validate the CloudFormation templates for syntax errors:
```powershell
pwsh ./validate-module-09-ecs.ps1
```

### 2. Deployment
Use the automation script to deploy the ECS module.
**Note**: This script attempts to auto-detect and deploy *all* missing dependencies (Networking, IAM, etc.) before deploying ECS.

```powershell
# Deploy to staging (default)
pwsh ./deploy-module-09-ecs.ps1 -ClientName staging

# Deploy to specific client
pwsh ./deploy-module-09-ecs.ps1 -ClientName adaptscaletechnologies
```

### Important Notes
*   **Images Required**: The ECS Services will fail to stabilize if Docker images are not present in ECR. Ensure you have pushed images to the `api`, `report`, and `worker` repositories before deploying valid services (though this module only deploys Task Definitions, the Service deployment usually follows).
*   **Secrets**: The container definitions reference secret ARNs. Ensure the `SecretsStack` is healthy.
*   **Logging**: The script provides real-time terminal icons (`⏳`, `✅`, `❌`) to track the deployment progress.
