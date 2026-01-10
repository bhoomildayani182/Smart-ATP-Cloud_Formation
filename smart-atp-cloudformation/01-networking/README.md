# Smart ATP - Networking Module

This module deploys the foundational networking infrastructure for Smart ATP, including the VPC, Subnets, Gateways, and Security Groups.

## Components

| File | Description |
|------|-------------|
| `vpc.yaml` | Defines the VPC, Public/Private Subnets, IGW, NAT Gateway, Route Tables, and Security Groups. |

## Changelog / Recent Updates

### vpc.yaml
*   **Added `DependsOn` Attributes**: Added explicit dependencies for Subnets, Gateways, and Routes to strictly enforce creation order.
*   **Security Groups**:
    *   **Added `DeletionPolicy: Retain`** to `RdsSecurityGroup`.
        *   *Reason*: Ensures the database security barrier persists even if the networking stack is modified or deleted, maintaining a secure posture for any lingering database resources.
    *   **Enforced Strict Inbound Rules**:
        *   **ECS SG**: Only allows HTTP/HTTPS from the **ALB SG**.
        *   **RDS SG**: Only allows MySQL (3306) from the **ECS SG**.
        *   *Note*: Bypassing these chains (e.g., allowing 0.0.0.0/0 on RDS) is explicitly discouraged and not implemented.
