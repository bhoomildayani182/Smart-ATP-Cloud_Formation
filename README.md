# Smart ATP - Cloud Infrastructure

This repository contains the infrastructure-as-code (IaC) for **Smart ATP**, a production-grade AWS environment orchestrated by **CloudFormation**. Deployment is split into two phases: **Infrastructure** (Networking/Security) and **Application** (ECS/Services).

## 1️⃣ Project Overview

**Smart ATP** is a containerized microservices architecture utilizing ECS Fargate, RDS MySQL, and serverless components.

### High-Level Architecture
*   **Networking:** VPC with public/private subnets, NAT Gateways, and strict Security Groups.
*   **Compute:** ECS Fargate Cluster running API, Report, and Worker services.
*   **Database:** RDS MySQL (Single-AZ or Multi-AZ) with Secrets Manager for credentials.
*   **Load Balancing:**
    *   **ALB:** HTTPS traffic for API and Admin services.
    *   **NLB:** WebSocket traffic for real-time updates.
*   **Frontend:** S3 + CloudFront (SPA hosting).
*   **CI/CD:** CodePipeline + CodeBuild + ECR for automated container deployments.
*   **Events:** EventBridge rules for scheduled tasks and triggers.

---

## 2️⃣ Prerequisites

1.  **AWS Account:** Administrator access required.
2.  **Region:** `us-east-1` (Virginia) is mandatory due to ACM Certificate requirements for CloudFront.
3.  **Domain Name:** Registered domain (e.g., `smartatp.com`) with a Route53 Hosted Zone.
4.  **PowerShell Core (pwsh):** Required to run deployment scripts.
5.  **AWS CLI v2:** Installed and configured with appropriate credentials.
6.  **Docker:** Running locally (if building images).

---

## 3️⃣ Folder & Stack Structure

The project uses nested stacks for modularity.

### Naming Conventions
*   **Stacks:** `smart-atp-{clientname}-{stacktype}`
*   **S3 Buckets:** `smart-atp-{clientname}-cfn-templates` / `pipeline-imagedefinitions-{clientname}`
*   **ECR Repos:** `ecs-smart-atp-{clientname}`, `...-report`, `...-worker`
*   **ECS Cluster:** `ecs-smart-atp-{clientname}-cluster`

### Structural Layout
*   `infrastructure-stack.yaml` (Parent - Phase 1)
    *   `01-networking/vpc.yaml`
    *   `02-dns-acm/acm-certificate.yaml`
    *   `03-ecr/repositories.yaml`
    *   `04-s3/buckets.yaml`
    *   `05-cloudfront/distribution.yaml`
    *   `06-iam/roles-policies.yaml`
    *   `07-secrets/secrets-manager.yaml`
    *   `10-load-balancing/*` (ALB, NLB)
*   `application-stack.yaml` (Parent - Phase 2)
    *   `08-database/rds.yaml`
    *   `09-ecs/*` (Cluster, Task Definitions)
    *   `11-services/*` (API, Report, Worker)
    *   `12-apigateway/websocket.yaml`
    *   `02-dns-acm/dns-records-phase2.yaml`
    *   `13-pipeline/*` (CodePipeline)
    *   `14-eventbridge/*` (Rules, APIs)

---

## 4️⃣ Pre-Deployment Checklist ✅

Ensure these conditions are met **before** running any scripts:

- [ ] **Hosted Zone:** A public Hosted Zone for your domain exists in Route53. Note the `HostedZoneId`.
- [ ] **Client Name:** Choose a unique, lowercase client identifier (e.g., `athlox`).
- [ ] **Region:** Ensure your AWS CLI/Profile defaults to `us-east-1`.
- [ ] **Service Quotas:** Ensure your account has sufficient VPC/EIP/ECS quota.

---

## 5️⃣ Deployment Flow (Step-by-Step)

Deployment is strictly ordered: **Upload -> Infrastructure -> Build Images -> Application.**

### A. CloudFormation-Managed Steps

#### Step 1: Upload Templates to S3 (Prerequisite)
This script prepares the S3 bucket and uploads all nested templates.
```powershell
pwsh ./upload-templates-to-s3.ps1 -ClientName <client-name> -Region ap-south-1 -Profile <Profile-Name>
# Example: pwsh ./upload-templates-to-s3.ps1 -ClientName athlox
```

#### Step 2: Deploy Infrastructure Stack (Phase 1)
Deploys Networking, ECR, IAM, S3, Secrets, Load Balancers, CloudFront, and Certificates.
```powershell
pwsh ./deploy-infrastructure-stack.ps1 -ClientName <client-name> -Region ap-south-1 -Profile <Profile-Name>
# Monitor the output until "✅ Infrastructure Stack Deployed"
```

#### Step 3: Build & Push Images
Once ECR repositories are created (in Step 2), build and push the initial Docker images. This ensures ECS services (in Step 4) can stabilize immediately.

#### Step 4: Deploy Application Stack (Phase 2)
Deploys Database, ECS Cluster, Services, and Pipelines.
**Note:** If an RDS instance already exists (e.g., from a partial deployment), the stack will safely reuse it without failing.
```powershell
pwsh ./deploy-application-stack.ps1 -ClientName <client-name> -Region ap-south-1 -Profile <Profile-Name>
# This step may take 20-30 minutes (RDS creation)
```

### B. Manual AWS Console Steps

1.  **Nameservers:** After Phase 1, check the Hosted Zone in Route53. If you bought the domain elsewhere, update your registrar's Nameservers to match the Route53 NS records.
2.  **Secrets Update:** The stack creates default secrets. Go to **Secrets Manager**, find the secret for your client, and update `DB_PASSWORD` or other keys if necessary (before Phase 2 if possible, or trigger a service update after).
3.  **CI/CD Integration:** If using external CI/CD (e.g., Azure DevOps), configure it to push to the ECR repositories created in Phase 1.

---

## 6️⃣ CodePipeline & Image Deployment

The pipelines are triggered by an S3 artifact or ECR push.

### Trigger Methods
1.  **Automated (ECR Push):** Pushing a Docker image to `ecs-smart-atp-{client}` repo automatically triggers the corresponding pipeline via EventBridge.
2.  **Manual (S3 Upload):** Uploading a zip file to the `pipeline-imagedefinitions-{client}` bucket.

### `imagedefinitions.json`
The pipeline expects a zip file containing `imagedefinitions.json` with this format:
```json
[
  {
    "name": "ecs-smart-atp-{client}-container",
    "imageUri": "123...dkr.ecr.us-east-1.amazonaws.com/repo:tag"
  }
]
```
*Note: The container name MUST match the Task Definition.*

---

## 7️⃣ Safe Deletion & Teardown Guide 🛑

**WARNING:** Deletion is destructive. Data in RDS and S3 may be lost if not backed up.

### Protected Resources
*   **RDS:** Configured to take a final snapshot. The deployment logic is also designed to reuse an existing RDS instance if found, preventing accidental deletion/recreation cycles during updates.
*   **S3 Buckets:** May fail to delete if not empty.

### Deletion Order
1.  **Empty S3 Buckets:** Manually empty the Artifacts and Frontend buckets.
2.  **Delete Application Stack:**
    ```powershell
    aws cloudformation delete-stack --stack-name smart-atp-{client}-application
    ```
    *Wait for completion.*
3.  **Delete Infrastructure Stack:**
    ```powershell
    aws cloudformation delete-stack --stack-name smart-atp-{client}-infrastructure
    ```
4.  **Final Cleanup:** Check for lingering Volumes, Snapshots, or Log Groups.

---

## 8️⃣ Best Practices & Tips

*   **Immutable Infrastructure:** Avoid manual changes in the AWS Console for resources managed by CloudFormation (SG rules, IAM policies). Update the YAML and re-deploy.
*   **Secrets Management:** Never hardcode passwords in YAML. Always use Secrets Manager references.
*   **Tagging:** All resources are tagged with `ClientName` and `Environment`. Use Cost Explorer to track spend per client.
*   **Rollback:** If a deployment fails, CloudFormation will auto-rollback. Check "Events" tab. Fix the template, test locally (validate), then retry.
