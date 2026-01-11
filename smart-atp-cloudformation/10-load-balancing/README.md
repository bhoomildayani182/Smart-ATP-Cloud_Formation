# Smart ATP - Load Balancing Module

This module provides the load balancing infrastructure for Smart ATP, including both Application (ALB) and Network (NLB) Load Balancers.

## Components

| File | Description |
|------|-------------|
| `alb.yaml` | **Application Load Balancer**. Manages HTTP/HTTPS traffic for the API and Admin services. |
| `nlb.yaml` | **Network Load Balancer**. Manages TCP traffic for the Report service. |

## Resources Deployed

### Application Load Balancer (ALB)
- **ALB**: Internet-facing, IPv4.
- **Target Group**: IP-based target group for the API service (Port 80/HTTP).
- **HTTP Listener**: Port 80, configured with a 301 redirect to HTTPS.
- **HTTPS Listener**: Port 443, using an ACM certificate and TLS 1.2 policy.

### Network Load Balancer (NLB)
- **NLB**: Internet-facing, IPv4.
- **Target Group**: IP-based target group for the Report service (Port 80/TCP).
- **TCP Listener**: Port 80, forwarding to the Report Target Group.

## Deployment Considerations

### ⚠️ Naming Constraints (32-Character Limit)
AWS Load Balancer and Target Group names have a strict **32-character limit**. 
- The templates use the pattern: `ecs-smart-atp-${ClientName}-alb` or `ecs-smart-atp-${ClientName}-tg`.
- If your `${ClientName}` is long (e.g., `adaptscaletechnologies`), the resulting name will exceed 32 characters and the deployment will fail.

**Solution:**
Use the `deploy-module-10-loadbalancing.ps1` script, which supports a separate `LbClientName` parameter for internal resource naming while keeping the full `ClientName` for stack references.

### Dependencies
This module requires:
1.  **Networking Stack**: To provide `VpcId`, `PublicSubnets`, and `AlbSecurityGroup`.
2.  **ACM Certificate**: To provide the `CertificateArn` for the ALB's HTTPS listener.

## Usage

### Automation Script
Use the provided PowerShell script for a robust deployment with live status tracking:

```powershell
pwsh ./deploy-module-10-loadbalancing.ps1 `
    -ClientName "adaptscaletechnologies" `
    -LbClientName "adapt" `
    -Region "us-east-1"
```

### Manual Deployment (ALB)
```bash
aws cloudformation deploy \
  --stack-name smart-atp-client-alb \
  --template-file 10-load-balancing/alb.yaml \
  --parameter-overrides \
    ClientName=shortname \
    VpcId=vpc-xxx \
    PublicSubnet1=subnet-xxx \
    PublicSubnet2=subnet-yyy \
    AlbSecurityGroup=sg-xxx \
    CertificateArn=arn:aws:acm:...
```

## Recent Updates / Changelog

### alb.yaml
*   **Health Checks**: Updated `HealthyThresholdCount` to `5` and `HealthCheckPath` periodically to `/HealthCheck` for better reliability.
*   **Deregistration**: Moved `DeregistrationDelay` to `TargetGroupAttributes` (Key: `deregistration_delay.timeout_seconds`).
*   **Dependencies**: Added explicit `DependsOn` attributes to `HttpListener` and `HttpsListener` to ensure the Load Balancer and Target Group are fully ready before listeners are created.

### nlb.yaml
*   **Health Checks**: Increased `HealthyThresholdCount` to `5` to reduce flapping issues.
*   **Deregistration**: Updated to use `TargetGroupAttributes` for `deregistration_delay`.
*   **Dependencies**: Added explicit `DependsOn` to `TcpListener` to enforce strict creation order (Target Group and NLB first).

