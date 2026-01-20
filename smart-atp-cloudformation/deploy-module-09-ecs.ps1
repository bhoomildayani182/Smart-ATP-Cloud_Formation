# deploy-module-09-ecs.ps1
# Deploys ECS Module and ALL dependencies (Networking, ECR, S3, IAM, Secrets, RDS)
# Uses 'aws cloudformation deploy' for auto-updates (idempotency)

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "default",

    [Parameter(Mandatory=$false)]
    [string]$DomainName = "adaptscaletechnologies.com"
)

$ErrorActionPreference = "Stop"

# AWS Configuration
if ($Profile) { $env:AWS_PROFILE = $Profile }

# Stack Names
$NetworkingStackName = "smart-atp-$ClientName-networking"
$EcrStackName        = "smart-atp-$ClientName-ecr"
$S3StackName         = "smart-atp-$ClientName-s3"
$IamStackName        = "smart-atp-$ClientName-iam"
$SecretsStackName    = "smart-atp-$ClientName-secrets"
$RdsStackName        = "smart-atp-$ClientName-rds" 
$ClusterStackName    = "smart-atp-$ClientName-ecs-cluster"
$TaskDefStackName    = "smart-atp-$ClientName-ecs-task-definitions"

function Assert-NotEmpty {
    param($Name, $Value)
    if (-not $Value) {
        throw "ERROR: Required value '$Name' is empty. Ensure the dependent stack exists and outputs are correct."
    }
}

function Wait-ForECSReady {
    param(
        [string]$Region,
        [int]$TimeoutSeconds = 120
    )

    Write-Host "Waiting for ECS service to become ready..." -ForegroundColor Yellow

    $start = Get-Date
    while ((Get-Date) -lt $start.AddSeconds($TimeoutSeconds)) {
        try {
            aws ecs list-clusters --region $Region | Out-Null
            Write-Host "ECS is ready." -ForegroundColor Green
            return
        } catch {
            Start-Sleep -Seconds 5
        }
    }

    throw "ERROR: ECS did not become ready within $TimeoutSeconds seconds"
}


# ============================================================================
# Helper: Deploy Stack with Live Logging
# ============================================================================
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
    $capArg = if ($Capabilities) { "--capabilities CAPABILITY_IAM CAPABILITY_NAMED_IAM" } else { "" }
    
    $job = Start-Job -ScriptBlock {
        param($StackName, $TemplateFile, $ParameterOverrides, $Region, $Capabilities)

        $ErrorActionPreference = "Stop"

        $capArgs = @()
        if ($Capabilities) {
            $capArgs = @("--capabilities", "CAPABILITY_IAM", "CAPABILITY_NAMED_IAM")
        }

        aws cloudformation deploy `
            --stack-name $StackName `
            --template-file $TemplateFile `
            --parameter-overrides @ParameterOverrides `
            --region $Region `
            --no-fail-on-empty-changeset `
            @capArgs
    } -ArgumentList $StackName, $TemplateFile, $ParameterOverrides, $Region, $Capabilities


    # Poll for events
    $seenEvents = @{}
    
    while ($job.State -eq "Running") {
        # Get recent events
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
                        "*COMPLETE" { "[OK]" }
                        "*IN_PROGRESS" { "[...]" }
                        "*FAILED" { "[X]" }
                        default { "[i]" }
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
    
    # Check if failed (aws deploy returns non-zero on failure)
    $stackStatus = aws cloudformation describe-stacks --stack-name $StackName --region $Region --query "Stacks[0].StackStatus" --output text 2>$null
    
    if ($stackStatus -in "CREATE_COMPLETE", "UPDATE_COMPLETE", "IMPORT_COMPLETE") {
        Write-Host "SUCCESS: $StackName deployed successfully." -ForegroundColor Green
        return $true
    } else {
        Write-Host "FAILED: $StackName deployment FAILED. Status: $stackStatus" -ForegroundColor Red
        return $false
    }
}

# ============================================================================
# Helper: Get Output
# ============================================================================
function Get-StackOutput {
    param($StackName, $OutputKey, $Region)
    $val = aws cloudformation describe-stacks --stack-name $StackName --region $Region --query "Stacks[0].Outputs[?OutputKey=='$OutputKey'].OutputValue" --output text
    return $val
}

# ============================================================================
# Execution Flow
# ============================================================================

# 1. Networking (Get Output even if skipped)
# if (-not (Deploy-StackWithLogging -StackName $NetworkingStackName -TemplateFile "01-networking/vpc.yaml" -ParameterOverrides "ClientName=$ClientName", "VpcCIDR=10.0.0.0/16" -Region $Region)) { exit 1 }
$VpcId = Get-StackOutput $NetworkingStackName "VpcId" $Region
# ... other networking outputs if needed ...

# 2. ECR (Get Output from existing stack)
# if (-not (Deploy-StackWithLogging -StackName $EcrStackName -TemplateFile "03-ecr/repositories.yaml" -ParameterOverrides "ClientName=$ClientName" -Region $Region)) { exit 1 }
$ApiRepo = Get-StackOutput $EcrStackName "ApiRepositoryUri" $Region
$ReportRepo = Get-StackOutput $EcrStackName "ReportRepositoryUri" $Region
$WorkerRepo = Get-StackOutput $EcrStackName "WorkerRepositoryUri" $Region

# 3. S3 (Get Output from existing stack)
# if (-not (Deploy-StackWithLogging -StackName $S3StackName -TemplateFile "04-s3/buckets.yaml" -ParameterOverrides "ClientName=$ClientName", "DomainName=$DomainName" -Region $Region)) { exit 1 }
# $FileBucketArn = Get-StackOutput $S3StackName "FileStorageBucketArn" $Region
# $PipelineBucket = Get-StackOutput $S3StackName "PipelineArtifactsBucketName" $Region

# 4. IAM (Get Output from existing stack)
# if (-not (Deploy-StackWithLogging -StackName $IamStackName -TemplateFile "06-iam/roles-policies.yaml" -ParameterOverrides "ClientName=$ClientName", "FileStorageBucketArn=$FileBucketArn", "PipelineArtifactsBucketName=$PipelineBucket" -Region $Region -Capabilities $true)) { exit 1 }
$TaskExecRole = Get-StackOutput $IamStackName "TaskExecutionRoleArn" $Region
$TaskRole = Get-StackOutput $IamStackName "TaskRoleArn" $Region

# 5. Secrets (Get Output from existing stack)
# if (-not (Deploy-StackWithLogging -StackName $SecretsStackName -TemplateFile "07-secrets/secrets-manager.yaml" -ParameterOverrides "ClientName=$ClientName" -Region $Region)) { exit 1 }
$SecretArn = Get-StackOutput $SecretsStackName "SecretArn" $Region
$SecretName = Get-StackOutput $SecretsStackName "SecretName" $Region

Assert-NotEmpty "ApiRepo" $ApiRepo
Assert-NotEmpty "ReportRepo" $ReportRepo
Assert-NotEmpty "WorkerRepo" $WorkerRepo
Assert-NotEmpty "TaskExecRole" $TaskExecRole
Assert-NotEmpty "TaskRole" $TaskRole
Assert-NotEmpty "SecretArn" $SecretArn
Assert-NotEmpty "SecretName" $SecretName


# 6. RDS (Get Output)
$DbHost = Get-StackOutput $RdsStackName "RdsEndpoint" $Region
Assert-NotEmpty "DbHost" $DbHost

Wait-ForECSReady -Region $Region

# 7. ECS Cluster
if (-not (Deploy-StackWithLogging -StackName $ClusterStackName -TemplateFile "09-ecs/cluster.yaml" -ParameterOverrides "ClientName=$ClientName" -Region $Region)) { exit 1 }
$ClusterArn = Get-StackOutput $ClusterStackName "ClusterArn" $Region

# 8. ECS Task Definitions
# Parameters: ClientName, ContainerCPU, ContainerMemory, ApiRepositoryUri, ReportRepositoryUri, WorkerRepositoryUri, TaskExecutionRoleArn, TaskRoleArn, SecretArn, SecretName, DbHost
if (-not (Deploy-StackWithLogging -StackName $TaskDefStackName -TemplateFile "09-ecs/task-definitions.yaml" `
    -ParameterOverrides "ClientName=$ClientName", "ContainerCPU=512", "ContainerMemory=1024", "ApiRepositoryUri=$ApiRepo", "ReportRepositoryUri=$ReportRepo", "WorkerRepositoryUri=$WorkerRepo", "TaskExecutionRoleArn=$TaskExecRole", "TaskRoleArn=$TaskRole", "SecretArn=$SecretArn", "SecretName=$SecretName", "DbHost=$DbHost" `
    -Region $Region)) { exit 1 }

Write-Host ""
Write-Host "SUCCESS: All ECS modules deployed successfully!" -ForegroundColor Green
