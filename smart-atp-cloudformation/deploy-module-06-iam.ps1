# ============================================================================
# Smart ATP - Module 06: IAM Roles and Policies Deployment
# ============================================================================
# Deploys IAM roles required for ECS, CodePipeline, and EventBridge
# Requires: Module 04 (S3) to be deployed first
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "smart"
)

$ErrorActionPreference = "Stop"

# AWS Configuration
if ($Profile) { $env:AWS_PROFILE = $Profile }

# Stack Names
$S3StackName     = "smart-atp-$ClientName-s3"
$IamStackName    = "smart-atp-$ClientName-iam"

# ============================================================================
# Helper Functions
# ============================================================================

function Assert-NotEmpty {
    param($Name, $Value)
    if (-not $Value) {
        throw "❌ Required value '$Name' is empty. Ensure the dependent stack exists and outputs are correct."
    }
}

function Get-StackOutput {
    param($StackName, $OutputKey, $Region)
    $val = aws cloudformation describe-stacks --stack-name $StackName --region $Region --query "Stacks[0].Outputs[?OutputKey=='$OutputKey'].OutputValue" --output text
    return $val
}

function Deploy-StackWithLogging {
    param(
        [string]$StackName,
        [string]$TemplateFile,
        [string[]]$ParameterOverrides,
        [string]$Region,
        [bool]$Capabilities = $false
    )

    Write-Host "`nDeploying $StackName..." -ForegroundColor Cyan

    $paramString = $ParameterOverrides -join " "
    
    # Start Deployment in Background Job
    $job = Start-Job -ScriptBlock {
        param($StackName, $TemplateFile, $ParamString, $Region, $Capabilities)
        $ErrorActionPreference = "Stop"
        
        $capArgs = @()
        if ($Capabilities) {
            $capArgs = @("--capabilities", "CAPABILITY_IAM", "CAPABILITY_NAMED_IAM")
        }
        
        $Params = $ParamString -split " "
        
        aws cloudformation deploy `
            --stack-name $StackName `
            --template-file $TemplateFile `
            --parameter-overrides @Params `
            --region $Region `
            --no-fail-on-empty-changeset `
            @capArgs
            
    } -ArgumentList $StackName, $TemplateFile, $paramString, $Region, $Capabilities

    # Poll for events
    $seenEvents = @{}
    
    while ($job.State -eq "Running") {
        $events = aws cloudformation describe-stack-events --stack-name $StackName --region $Region --output json 2>$null | ConvertFrom-Json
        
        if ($events -and $events.StackEvents) {
            $newEvents = $events.StackEvents | Sort-Object Timestamp
            foreach ($event in $newEvents) {
                if (-not $seenEvents.ContainsKey($event.EventId)) {
                    $seenEvents[$event.EventId] = $true
                    
                    $status = $event.ResourceStatus
                    $resource = $event.LogicalResourceId
                    $reason = if ($event.ResourceStatusReason) { " - $($event.ResourceStatusReason)" } else { "" }
                    
                    $icon = switch -Wildcard ($status) {
                        "*COMPLETE" { "✅" }
                        "*IN_PROGRESS" { "⏳" }
                        "*FAILED" { "❌" }
                        default { "ℹ️" }
                    }
                    
                    $color = switch -Wildcard ($status) {
                        "*COMPLETE" { "Green" }
                        "*IN_PROGRESS" { "Yellow" }
                        "*FAILED" { "Red" }
                        default { "Gray" }
                    }
                    
                    Write-Host "  $icon [$status] $resource $reason" -ForegroundColor $color
                }
            }
        }
        Start-Sleep -Seconds 3
    }

    $result = Receive-Job $job
    Remove-Job $job
    
    $stackStatus = aws cloudformation describe-stacks --stack-name $StackName --region $Region --query "Stacks[0].StackStatus" --output text 2>$null
    
    if ($stackStatus -in "CREATE_COMPLETE", "UPDATE_COMPLETE", "IMPORT_COMPLETE") {
        Write-Host "✅ $StackName deployed successfully." -ForegroundColor Green
        return $true
    } else {
        Write-Host "❌ $StackName deployment FAILED. Status: $stackStatus" -ForegroundColor Red
        return $false
    }
}

Write-Host "========================================" -ForegroundColor Blue
Write-Host "Module 06: IAM Roles and Policies" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

# ============================================================================
# Step 1: Retrieve Dependencies
# ============================================================================
Write-Host "`n[1/3] Retrieving parameters from Module 04 (S3)..." -ForegroundColor Cyan

$FileBucketArn = Get-StackOutput $S3StackName "FileStorageBucketArn" $Region
$PipelineBucket = Get-StackOutput $S3StackName "PipelineArtifactsBucketName" $Region

Assert-NotEmpty "FileStorageBucketArn" $FileBucketArn
Assert-NotEmpty "PipelineArtifactsBucket" $PipelineBucket

Write-Host "  File Storage: $FileBucketArn" -ForegroundColor Gray
Write-Host "  Pipeline Bucket: $PipelineBucket" -ForegroundColor Gray

# ============================================================================
# Step 2: Deploy IAM Stack
# ============================================================================
Write-Host "`n[2/3] Deploying IAM Stack..." -ForegroundColor Cyan

if (-not (Deploy-StackWithLogging -StackName $IamStackName -TemplateFile "06-iam/roles-policies.yaml" `
    -ParameterOverrides "ClientName=$ClientName", "FileStorageBucketArn=$FileBucketArn", "PipelineArtifactsBucketName=$PipelineBucket" `
    -Region $Region -Capabilities $true)) { exit 1 }

# ============================================================================
# Step 3: Display Outputs
# ============================================================================
Write-Host "`n[3/3] Retrieving stack outputs..." -ForegroundColor Cyan

$TaskExecRole = Get-StackOutput $IamStackName "TaskExecutionRoleArn" $Region
$TaskRole = Get-StackOutput $IamStackName "TaskRoleArn" $Region
$CodePipelineRole = Get-StackOutput $IamStackName "CodePipelineRoleArn" $Region
$EventBridgeRole = Get-StackOutput $IamStackName "EventBridgeRoleArn" $Region

Write-Host "`nIAM Roles Deployed:" -ForegroundColor Green
Write-Host "  Task Exec Role: $TaskExecRole" -ForegroundColor White
Write-Host "  Task Role: $TaskRole" -ForegroundColor White
Write-Host "  Pipeline Role: $CodePipelineRole" -ForegroundColor White
Write-Host "  EventBridge Role: $EventBridgeRole" -ForegroundColor White

Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Deploy Module 07 (Secrets Manager)" -ForegroundColor White
Write-Host "  2. Deploy Module 08 (RDS Database)" -ForegroundColor White
Write-Host "  3. Deploy Module 09 (ECS Cluster)" -ForegroundColor White
