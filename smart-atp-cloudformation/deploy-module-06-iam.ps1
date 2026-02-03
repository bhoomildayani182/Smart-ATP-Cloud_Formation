# =============================================================================
# Smart ATP - Module 06: IAM Roles and Policies Deployment
# =============================================================================
# Requires: Module 04 (S3) to be deployed first
# =============================================================================

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region     = "us-east-1",
    [string]$Profile    = ""   # empty = default AWS profile
)

$ErrorActionPreference = "Stop"

# -----------------------------------------------------------------------------
# AWS Profile (default)
# -----------------------------------------------------------------------------
if ($Profile -ne "") {
    $env:AWS_PROFILE = $Profile
}

# -----------------------------------------------------------------------------
# Stack names
# -----------------------------------------------------------------------------
$S3StackName  = "smart-atp-$ClientName-s3"
$IamStackName = "smart-atp-$ClientName-iam"

Write-Host ""
Write-Host "========================================" -ForegroundColor Blue
Write-Host "Module 06: IAM Roles and Policies" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
function Get-StackOutput {
    param(
        [string]$StackName,
        [string]$OutputKey,
        [string]$Region
    )

    try {
        $val = aws cloudformation describe-stacks `
            --stack-name $StackName `
            --region $Region `
            --query "Stacks[0].Outputs[?OutputKey=='$OutputKey'].OutputValue" `
            --output text 2>$null

        if ([string]::IsNullOrEmpty($val)) { return $null }
        return $val
    }
    catch {
        return $null
    }
}

function Assert-NotEmpty {
    param($Name, $Value)
    if (-not $Value) {
        throw "ERROR: Required value '$Name' is empty. Ensure dependent stack exists and outputs are correct."
    }
}

# -----------------------------------------------------------------------------
# Step 1: Read S3 stack outputs
# -----------------------------------------------------------------------------
Write-Host ""
Write-Host "[1/3] Reading outputs from Module 04 (S3)..." -ForegroundColor Cyan

# 🔁 IMPORTANT:
# If your S3 template uses different output names, change them here to match
$FileBucketArn   = Get-StackOutput $S3StackName "FileStorageBucketArn" $Region
$PipelineBucket  = Get-StackOutput $S3StackName "PipelineArtifactsBucketName" $Region

Assert-NotEmpty "FileStorageBucketArn" $FileBucketArn
Assert-NotEmpty "PipelineArtifactsBucketName" $PipelineBucket

Write-Host "S3 dependency validated:" -ForegroundColor Green
Write-Host "  File bucket ARN : $FileBucketArn"
Write-Host "  Pipeline bucket : $PipelineBucket"

# -----------------------------------------------------------------------------
# Step 2: Deploy IAM stack
# -----------------------------------------------------------------------------
Write-Host ""
Write-Host "[2/3] Deploying IAM stack..." -ForegroundColor Cyan

aws cloudformation deploy `
  --stack-name $IamStackName `
  --template-file "06-iam/roles-policies.yaml" `
  --parameter-overrides `
    ClientName=$ClientName `
    FileStorageBucketArn=$FileBucketArn `
    PipelineArtifactsBucketName=$PipelineBucket `
  --capabilities CAPABILITY_IAM CAPABILITY_NAMED_IAM `
  --region $Region `
  --no-fail-on-empty-changeset

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: IAM stack deployment failed." -ForegroundColor Red
    exit 1
}

Write-Host "IAM stack deployment completed." -ForegroundColor Green

# -----------------------------------------------------------------------------
# Step 3: Show IAM outputs
# -----------------------------------------------------------------------------
Write-Host ""
Write-Host "[3/3] Fetching IAM role ARNs..." -ForegroundColor Cyan

$TaskExecRoleArn = Get-StackOutput $IamStackName "TaskExecutionRoleArn" $Region
$TaskRoleArn     = Get-StackOutput $IamStackName "TaskRoleArn" $Region
$PipelineRoleArn = Get-StackOutput $IamStackName "CodePipelineRoleArn" $Region
$EventBridgeArn  = Get-StackOutput $IamStackName "EventBridgeRoleArn" $Region

Write-Host ""
Write-Host "IAM Roles Created Successfully:" -ForegroundColor Green
Write-Host "  Task Execution Role : $TaskExecRoleArn"
Write-Host "  Task Role           : $TaskRoleArn"
Write-Host "  Pipeline Role       : $PipelineRoleArn"
Write-Host "  EventBridge Role    : $EventBridgeArn"

Write-Host ""
Write-Host "Next Steps:" -ForegroundColor Cyan
Write-Host "  1. Deploy Module 07 (Secrets Manager)"
Write-Host "  2. Deploy Module 08 (RDS Database)"
Write-Host "  3. Deploy Module 09 (ECS Cluster)"
