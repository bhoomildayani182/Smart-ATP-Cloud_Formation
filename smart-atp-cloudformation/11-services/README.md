# Smart ATP - ECS Services Module

This module deploys the ECS services for the Smart ATP platform, including the API, Report, and Worker services.

## Components

| File | Description |
|------|-------------|
| `api-service.yaml` | **API Service**. High-level API and Admin service connected to the ALB. |
| `report-service.yaml` | **Report Service**. TCP-based reporting service connected to the NLB. |
| `worker-service.yaml` | **Worker Service**. Background job processor (no load balancer). |

## Key Features

### Auto Scaling
All three services are configured with **Target Tracking Scaling Policies**:
- **CPU Scaling**: Targets 70% average CPU utilization.
- **Memory Scaling**: Targets 80% average memory utilization.
- **Capacity**: Scale from 1 to 10 tasks automatically.

### Dependencies & Ordering
Explicit `DependsOn` constraints are added to ensure:
1.  The ECS Service is created before the Auto Scaling Target.
2.  The Scalable Target exists before Scaling Policies are applied.
3.  (In `alb.yaml`/`nlb.yaml`) Listeners are created after the Load Balancer and Target Groups are ready.

## Deployment Considerations

### ⚠️ Client Naming
This module uses the `${ClientName}` for Service naming, but utilizes `${LbClientName}` for identifying load balancer resources (Target Groups) to avoid AWS's 32-character limit on those specific resources.

### Prerequisites
Before deploying this module, ensure the following are deployed:
1.  **Networking (01)**: Subnets and Security Groups.
2.  **ECS Infrastructure (09)**: Cluster and Task Definitions.
3.  **Load Balancing (10)**: ALB and NLB (Required for API and Report services).

## Usage

### Automation Script
Use the provided PowerShell script for a robust deployment with live status tracking:

```powershell
pwsh ./deploy-module-11-services.ps1 `
    -ClientName "adaptscaletechnologies" `
    -LbClientName "adapt" `
    -Region "us-east-1"
```

The script automatically retrieves all required ARNs and IDs from the existing stacks.
