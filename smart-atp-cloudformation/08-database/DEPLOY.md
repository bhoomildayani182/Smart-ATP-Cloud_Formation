# Module 08: RDS Database - Deploy & Validate

## 📋 What This Creates

**4 Stacks (with dependencies):**

1. **Networking** - `smart-atp-{client}-networking`
   - VPC with public/private subnets
   - NAT Gateway
   - Security Groups (ALB, ECS, RDS)

2. **Secrets** - `smart-atp-{client}-secrets`
   - Auto-generated DB password
   - JWT secret
   - API key secret

3. **Parameter Group** - `smart-atp-{client}-db-params`
   - MySQL 8.0 parameter group
   - `lower_case_table_names=1`

4. **RDS Instance** - `smart-atp-{client}-rds`
   - MySQL 8.0.35
   - Private subnets (not publicly accessible)
   - Encryption at rest
   - 7-day backup retention
   - Storage autoscaling (up to 100GB)

---

## 🚀 Quick Deploy (One Command)

```powershell
# Deploy everything
.\deploy-module-08-rds.ps1 -ClientName "gujaratyoga"

# With custom settings
.\deploy-module-08-rds.ps1 `
  -ClientName "gujaratyoga" `
  -DBInstanceClass "db.t3.small" `
  -DBAllocatedStorage 50 `
  -EnableMultiAZ "true"
```

### Available Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `-ClientName` | Required | Client identifier (e.g., `gujaratyoga`) |
| `-VpcCIDR` | `10.0.0.0/16` | VPC CIDR block |
| `-DBInstanceClass` | `db.t3.micro` | RDS instance size |
| `-DBAllocatedStorage` | `20` | Initial storage in GB |
| `-EnableMultiAZ` | `false` | Multi-AZ for high availability |
| `-Region` | `us-east-1` | AWS region |
| `-SkipNetworking` | - | Use existing networking stack |
| `-SkipSecrets` | - | Use existing secrets stack |
| `-SkipParameterGroup` | - | Use existing param group |

---

## ⏱️ Expected Timeline

| Stack | Time |
|-------|------|
| Networking | 3-5 min |
| Secrets | 1-2 min |
| Parameter Group | 1 min |
| **RDS** | **10-20 min** |
| **Total** | **~20-30 min** |

---

## ✅ Verify Deployment

### Check All Stacks

```powershell
# List stacks
aws cloudformation list-stacks `
  --stack-status-filter CREATE_COMPLETE `
  --query "StackSummaries[?contains(StackName,'gujaratyoga')].[StackName,StackStatus]" `
  --output table
```

### Check RDS Status

```powershell
# RDS instance status
aws rds describe-db-instances `
  --db-instance-identifier ecssmartatpgujaratyogaprod `
  --query "DBInstances[0].[DBInstanceStatus,Endpoint.Address,Endpoint.Port]" `
  --output table
```

**Expected:** `available`

### Get Connection Details

```powershell
# Get endpoint
aws cloudformation describe-stacks `
  --stack-name smart-atp-gujaratyoga-rds `
  --query "Stacks[0].Outputs" `
  --output table

# Get password
aws secretsmanager get-secret-value `
  --secret-id prod/SmartATP/gujaratyoga `
  --query "SecretString" `
  --output text
```

---

## 🧪 Test Connection (Optional)

### From EC2 Bastion (if you have one)

```bash
mysql -h <rds-endpoint> -u admin -p smartatp
```

### Using CloudWatch Logs

```powershell
# Check RDS logs
aws rds describe-db-log-files `
  --db-instance-identifier ecssmartatpgujaratyogaprod `
  --output table
```

---

## 🗑️ Cleanup All Resources

```powershell
# Delete everything (with confirmation)
.\cleanup-module-08-rds.ps1 -ClientName "gujaratyoga"

# Force delete (no confirmation)
.\cleanup-module-08-rds.ps1 -ClientName "gujaratyoga" -Force

# Keep networking for other tests
.\cleanup-module-08-rds.ps1 -ClientName "gujaratyoga" -KeepNetworking

# Keep secrets (preserve passwords)
.\cleanup-module-08-rds.ps1 -ClientName "gujaratyoga" -KeepSecrets
```

### Cleanup Order
The cleanup script automatically handles:
1. Disables RDS deletion protection
2. Deletes RDS stack (~10-15 min)
3. Deletes Parameter Group stack
4. Force-deletes secrets (no recovery window)
5. Deletes networking stack

---

## 📊 Cost Estimation (Monthly)

| Resource | Estimated Cost |
|----------|---------------|
| `db.t3.micro` (Single-AZ) | ~$15-20 |
| `db.t3.small` (Single-AZ) | ~$25-35 |
| `db.t3.micro` (Multi-AZ) | ~$30-40 |
| NAT Gateway | ~$32 |
| Storage (20GB) | ~$2 |
| **Total (testing)** | **~$50-75/month** |

> 💡 **Tip:** Delete resources after testing to avoid charges!

---

## 🔧 Troubleshooting

### RDS Creation Stuck

```powershell
# Check events
aws cloudformation describe-stack-events `
  --stack-name smart-atp-gujaratyoga-rds `
  --query "StackEvents[0:5].[Timestamp,ResourceStatus,LogicalResourceId,ResourceStatusReason]" `
  --output table
```

### Stack Deletion Failed

If RDS stack won't delete:
1. Manually disable deletion protection in AWS Console
2. Delete any manual snapshots if created
3. Retry deletion

```powershell
aws rds modify-db-instance `
  --db-instance-identifier ecssmartatpgujaratyogaprod `
  --no-deletion-protection `
  --apply-immediately
```

### Secrets Already Exist

If secrets from previous deployment exist:
```powershell
aws secretsmanager delete-secret `
  --secret-id prod/SmartATP/gujaratyoga `
  --force-delete-without-recovery
```

---

## 📝 Summary

| Script | Purpose |
|--------|---------|
| `deploy-module-08-rds.ps1` | Deploy RDS with all dependencies |
| `cleanup-module-08-rds.ps1` | Clean up all resources safely |

---

**Ready to deploy!** 🚀
