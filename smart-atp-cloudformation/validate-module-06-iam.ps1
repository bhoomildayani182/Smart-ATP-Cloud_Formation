# ============================================================================
# Module 06: IAM Roles Validation Script
# ============================================================================
# Validates that all IAM roles were created correctly
# ============================================================================

# Set variables
$CLIENT_NAME = "adaptscaletechnologies"
$DOMAIN_NAME = "adaptscaletechnologies.com"
$REGION = "us-east-1"

# Disable AWS CLI pager
$env:AWS_PAGER = ""

Write-Host "`n========================================" -ForegroundColor Blue
Write-Host "Module 06: IAM Roles Validation" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

$STACK_NAME = "smart-atp-$CLIENT_NAME-iam"

# ============================================================================
# Check Stack Status
# ============================================================================
Write-Host "`n[1/3] Checking stack status..." -ForegroundColor Cyan

$stackStatus = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --region $REGION `
    --query "Stacks[0].StackStatus" `
    --output text 2>$null

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Stack not found: $STACK_NAME" -ForegroundColor Red
    exit 1
}

if ($stackStatus -eq "CREATE_COMPLETE" -or $stackStatus -eq "UPDATE_COMPLETE") {
    Write-Host "SUCCESS: Stack Status: $stackStatus" -ForegroundColor Green
} else {
    Write-Host "WARNING: Stack Status: $stackStatus" -ForegroundColor Yellow
    Write-Host "Expected: CREATE_COMPLETE or UPDATE_COMPLETE" -ForegroundColor Yellow
}

# ============================================================================
# Validate IAM Roles
# ============================================================================
Write-Host "`n[2/3] Validating IAM roles..." -ForegroundColor Cyan

$expectedRoles = @(
    "ecs-smart-atp-$CLIENT_NAME-task-execution-role",
    "ecs-smart-atp-$CLIENT_NAME-task-role",
    "ecs-smart-atp-$CLIENT_NAME-codepipeline-role",
    "ecs-smart-atp-$CLIENT_NAME-eventbridge-role"
)

$allRolesExist = $true

foreach ($roleName in $expectedRoles) {
    $roleArn = aws iam get-role `
        --role-name $roleName `
        --query "Role.Arn" `
        --output text 2>$null
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  ✓ Role exists: $roleName" -ForegroundColor Green
    } else {
        Write-Host "  ✗ Role not found: $roleName" -ForegroundColor Red
        $allRolesExist = $false
    }
}

if (-not $allRolesExist) {
    Write-Host "`nERROR: Some IAM roles are missing!" -ForegroundColor Red
    exit 1
}

Write-Host ""

# ============================================================================
# Display Stack Outputs
# ============================================================================
Write-Host "`n[3/3] Stack outputs:" -ForegroundColor Cyan

aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --region $REGION `
    --query "Stacks[0].Outputs" `
    --output table

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "✓ Module 06 Validation Successful!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host "`nAll IAM roles are properly configured and ready for use." -ForegroundColor White
Write-Host ""
