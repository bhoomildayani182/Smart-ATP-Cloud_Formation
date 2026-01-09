# ============================================================================
# Smart ATP - Module 08: RDS Cleanup Script
# ============================================================================
# This script cleans up ALL resources deployed for RDS testing:
#   1. RDS MySQL Instance (with deletion protection handling)
#   2. Parameter Group
#   3. Secrets Manager
#   4. Networking (VPC, Subnets, Security Groups)
#
# Usage: .\cleanup-module-08-rds.ps1 -ClientName "gujaratyoga" [-KeepNetworking] [-KeepSecrets]
# ============================================================================

param(
    [Parameter(Mandatory=$true)]
    [string]$ClientName,
    
    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",
    
    [switch]$KeepNetworking,
    [switch]$KeepSecrets,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

# Stack names
$RdsStackName = "smart-atp-$ClientName-rds"
$ParamGroupStackName = "smart-atp-$ClientName-db-params"
$SecretsStackName = "smart-atp-$ClientName-secrets"
$NetworkingStackName = "smart-atp-$ClientName-networking"

Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "Smart ATP - RDS Module Cleanup" -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "Client: $ClientName" -ForegroundColor White
Write-Host "Region: $Region" -ForegroundColor White
Write-Host "=============================================" -ForegroundColor Cyan

# Confirmation
if (-not $Force) {
    Write-Host "`n⚠️  WARNING: This will DELETE the following resources:" -ForegroundColor Yellow
    Write-Host "  - RDS Database Instance (ecssmartatp${ClientName}prod)" -ForegroundColor Red
    Write-Host "  - Parameter Group" -ForegroundColor Red
    if (-not $KeepSecrets) {
        Write-Host "  - Secrets Manager secrets (passwords will be LOST)" -ForegroundColor Red
    }
    if (-not $KeepNetworking) {
        Write-Host "  - VPC, Subnets, Security Groups" -ForegroundColor Red
    }
    
    $confirm = Read-Host "`nAre you sure you want to continue? (yes/no)"
    if ($confirm -ne "yes") {
        Write-Host "Cleanup cancelled." -ForegroundColor Yellow
        exit 0
    }
}

# ============================================================================
# Step 1: Delete RDS Stack
# ============================================================================
Write-Host "`n[1/4] Deleting RDS Stack..." -ForegroundColor Yellow

$rdsStack = aws cloudformation describe-stacks --stack-name $RdsStackName --region $Region 2>$null | ConvertFrom-Json

if ($rdsStack) {
    # First, disable deletion protection on the RDS instance
    $dbInstanceId = "ecssmartatp${ClientName}prod"
    
    Write-Host "  Disabling deletion protection on RDS instance..." -ForegroundColor Gray
    aws rds modify-db-instance `
        --db-instance-identifier $dbInstanceId `
        --no-deletion-protection `
        --apply-immediately `
        --region $Region 2>$null
    
    # Wait for modification to complete
    Write-Host "  Waiting for modification to apply..." -ForegroundColor Gray
    Start-Sleep -Seconds 30
    
    # Delete the CloudFormation stack
    Write-Host "  Deleting RDS CloudFormation stack..." -ForegroundColor Gray
    aws cloudformation delete-stack --stack-name $RdsStackName --region $Region
    
    Write-Host "  Waiting for RDS stack deletion (~10-15 min)..." -ForegroundColor Gray
    aws cloudformation wait stack-delete-complete --stack-name $RdsStackName --region $Region
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  ✅ RDS stack deleted" -ForegroundColor Green
    } else {
        Write-Host "  ⚠️  RDS stack deletion may have issues. Check AWS Console." -ForegroundColor Yellow
    }
} else {
    Write-Host "  Stack not found. Skipping..." -ForegroundColor Gray
}

# ============================================================================
# Step 2: Delete Parameter Group Stack
# ============================================================================
Write-Host "`n[2/4] Deleting Parameter Group Stack..." -ForegroundColor Yellow

$paramStack = aws cloudformation describe-stacks --stack-name $ParamGroupStackName --region $Region 2>$null | ConvertFrom-Json

if ($paramStack) {
    aws cloudformation delete-stack --stack-name $ParamGroupStackName --region $Region
    
    Write-Host "  Waiting for parameter group stack deletion..." -ForegroundColor Gray
    aws cloudformation wait stack-delete-complete --stack-name $ParamGroupStackName --region $Region
    
    Write-Host "  ✅ Parameter Group stack deleted" -ForegroundColor Green
} else {
    Write-Host "  Stack not found. Skipping..." -ForegroundColor Gray
}

# ============================================================================
# Step 3: Delete Secrets Manager Stack
# ============================================================================
if (-not $KeepSecrets) {
    Write-Host "`n[3/4] Deleting Secrets Manager Stack..." -ForegroundColor Yellow
    
    $secretsStack = aws cloudformation describe-stacks --stack-name $SecretsStackName --region $Region 2>$null | ConvertFrom-Json
    
    if ($secretsStack) {
        # Force delete secrets (skip recovery window)
        Write-Host "  Force deleting secrets (no recovery)..." -ForegroundColor Gray
        aws secretsmanager delete-secret --secret-id "prod/SmartATP/$ClientName/app" --force-delete-without-recovery --region $Region 2>$null
        aws secretsmanager delete-secret --secret-id "prod/SmartATP/$ClientName/jwt" --force-delete-without-recovery --region $Region 2>$null
        aws secretsmanager delete-secret --secret-id "prod/SmartATP/$ClientName/apikey" --force-delete-without-recovery --region $Region 2>$null
        
        Start-Sleep -Seconds 5
        
        aws cloudformation delete-stack --stack-name $SecretsStackName --region $Region
        
        Write-Host "  Waiting for secrets stack deletion..." -ForegroundColor Gray
        aws cloudformation wait stack-delete-complete --stack-name $SecretsStackName --region $Region
        
        Write-Host "  ✅ Secrets Manager stack deleted" -ForegroundColor Green
    } else {
        Write-Host "  Stack not found. Skipping..." -ForegroundColor Gray
    }
} else {
    Write-Host "`n[3/4] Secrets Manager - KEPT (as requested)" -ForegroundColor Gray
}

# ============================================================================
# Step 4: Delete Networking Stack
# ============================================================================
if (-not $KeepNetworking) {
    Write-Host "`n[4/4] Deleting Networking Stack..." -ForegroundColor Yellow
    
    $networkStack = aws cloudformation describe-stacks --stack-name $NetworkingStackName --region $Region 2>$null | ConvertFrom-Json
    
    if ($networkStack) {
        aws cloudformation delete-stack --stack-name $NetworkingStackName --region $Region
        
        Write-Host "  Waiting for networking stack deletion (~3-5 min)..." -ForegroundColor Gray
        aws cloudformation wait stack-delete-complete --stack-name $NetworkingStackName --region $Region
        
        Write-Host "  ✅ Networking stack deleted" -ForegroundColor Green
    } else {
        Write-Host "  Stack not found. Skipping..." -ForegroundColor Gray
    }
} else {
    Write-Host "`n[4/4] Networking - KEPT (as requested)" -ForegroundColor Gray
}

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "Cleanup Complete!" -ForegroundColor Green
Write-Host "=============================================" -ForegroundColor Cyan

Write-Host "`nDeleted Stacks:" -ForegroundColor Yellow
Write-Host "  - $RdsStackName" -ForegroundColor White
Write-Host "  - $ParamGroupStackName" -ForegroundColor White
if (-not $KeepSecrets) {
    Write-Host "  - $SecretsStackName" -ForegroundColor White
}
if (-not $KeepNetworking) {
    Write-Host "  - $NetworkingStackName" -ForegroundColor White
}

Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "All RDS test resources have been cleaned up." -ForegroundColor Green
Write-Host "=============================================" -ForegroundColor Cyan


aws cloudformation create-stack `
        --stack-name $RdsStackName `
        --template-body file://08-database/rds.yaml `
        --parameters `
            ParameterKey=ClientName,ParameterValue="adaptscaletechnologies" `
            ParameterKey=Environment,ParameterValue="production" `
            ParameterKey=DBInstanceClass,ParameterValue="db.t3.small" `
            ParameterKey=DBAllocatedStorage,ParameterValue=20 `
            ParameterKey=EnableMultiAZ,ParameterValue="false" `
            ParameterKey=VpcId,ParameterValue="vpc-01451bc6de24024f7" `
            ParameterKey=PrivateSubnet1,ParameterValue="subnet-00f3f01070b13fbbb" `
            ParameterKey=PrivateSubnet2,ParameterValue="subnet-02271d7bf7f5b6c92" `
            ParameterKey=RdsSecurityGroup,ParameterValue="sg-023a03a6790c71ea3" `
            ParameterKey=ParameterGroupName,ParameterValue="smartatpcustomerparametergroup" `
            ParameterKey=MasterPassword,ParameterValue="s4U9*;C1j7lwnj3NoU?Y-t6i|gnZg,mb" `
        --region $Region | Out-Null