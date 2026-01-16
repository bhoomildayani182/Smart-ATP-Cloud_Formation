# ============================================================================
# Smart ATP - Module 11: ECS Services Deployment
# ============================================================================
# Deploys API, Report, and Worker ECS Services
# Requires: Networking (01), Cluster (09), Task Definitions (09), Load Balancing (10)
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$LbClientName,

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "smart"
)

$ErrorActionPreference = "Stop"

# Default LbClientName to ClientName if not provided
if ([string]::IsNullOrEmpty($LbClientName)) {
    $LbClientName = $ClientName
}

# AWS Configuration
if ($Profile) { $env:AWS_PROFILE = $Profile }

# Stack Names
$NetworkingStackName = "smart-atp-$ClientName-networking"
$ClusterStackName    = "smart-atp-$ClientName-ecs-cluster"
$TaskDefStackName    = "smart-atp-$ClientName-ecs-task-definitions"
$AlbStackName        = "smart-atp-$ClientName-alb"
$NlbStackName        = "smart-atp-$ClientName-nlb"

$ApiServiceStackName    = "smart-atp-$ClientName-api-service"
$ReportServiceStackName = "smart-atp-$ClientName-report-service"
$WorkerServiceStackName = "smart-atp-$ClientName-worker-service"

# ============================================================================
# Helper Functions
# ============================================================================

function Display-DebugInfo {
    param($StackName, $TemplateFile, $ParameterOverrides)
    Write-Host "  DEBUG: StackName = $StackName" -ForegroundColor DarkGray
    foreach ($p in $ParameterOverrides) {
        if ($p -like "ClientName=*") {
            Write-Host "  DEBUG: Parameter $p" -ForegroundColor Magenta
        }
    }
}

function Assert-NotEmpty {
    param($Name, $Value)
    if (-not $Value) {
        throw "❌ Required value '$Name' is empty. Ensure the dependent stack exists and outputs are correct."
    }
}

function Get-StackOutput {
    param($StackName, $OutputKey, $Region)
    $val = aws cloudformation describe-stacks --stack-name $StackName --region $Region --query "Stacks[0].Outputs[?OutputKey=='$OutputKey'].OutputValue" --output text 2>$null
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
    Display-DebugInfo $StackName $TemplateFile $ParameterOverrides

    # Start Deployment in Background Job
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
Write-Host "Module 11: ECS Services Deployment" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

# ============================================================================
# Step 1: Retrieve Dependencies
# ============================================================================
Write-Host "`n[1/4] Retrieving dependencies..." -ForegroundColor Cyan

# Networking
$PrivateSubnet1 = Get-StackOutput $NetworkingStackName "PrivateSubnet1" $Region
$PrivateSubnet2 = Get-StackOutput $NetworkingStackName "PrivateSubnet2" $Region
$EcsSecurityGroup = Get-StackOutput $NetworkingStackName "EcsSecurityGroup" $Region

# Cluster
$ClusterArn = Get-StackOutput $ClusterStackName "ClusterArn" $Region

# Task Definitions
$ApiTaskDefinitionArn = Get-StackOutput $TaskDefStackName "ApiTaskDefinitionArn" $Region
$ReportTaskDefinitionArn = Get-StackOutput $TaskDefStackName "ReportTaskDefinitionArn" $Region
$WorkerTaskDefinitionArn = Get-StackOutput $TaskDefStackName "WorkerTaskDefinitionArn" $Region

# Load Balancing
$AlbTargetGroupArn = Get-StackOutput $AlbStackName "TargetGroupArn" $Region
$NlbTargetGroupArn = Get-StackOutput $NlbStackName "ReportTargetGroupArn" $Region

Assert-NotEmpty "PrivateSubnet1" $PrivateSubnet1
Assert-NotEmpty "PrivateSubnet2" $PrivateSubnet2
Assert-NotEmpty "EcsSecurityGroup" $EcsSecurityGroup
Assert-NotEmpty "ClusterArn" $ClusterArn
Assert-NotEmpty "ApiTaskDefinitionArn" $ApiTaskDefinitionArn
Assert-NotEmpty "ReportTaskDefinitionArn" $ReportTaskDefinitionArn
Assert-NotEmpty "WorkerTaskDefinitionArn" $WorkerTaskDefinitionArn
Assert-NotEmpty "AlbTargetGroupArn" $AlbTargetGroupArn
Assert-NotEmpty "NlbTargetGroupArn" $NlbTargetGroupArn

Write-Host "  Cluster: $ClusterArn" -ForegroundColor Gray
Write-Host "  Security Group: $EcsSecurityGroup" -ForegroundColor Gray

# ============================================================================
# Step 2: Deploy API Service
# ============================================================================
Write-Host "`n[2/4] Deploying API Service..." -ForegroundColor Cyan

if (-not (Deploy-StackWithLogging -StackName $ApiServiceStackName -TemplateFile "11-services/api-service.yaml" `
    -ParameterOverrides "ClientName=$ClientName", "ClusterArn=$ClusterArn", "TaskDefinitionArn=$ApiTaskDefinitionArn", "DesiredCount=1", "PrivateSubnet1=$PrivateSubnet1", "PrivateSubnet2=$PrivateSubnet2", "EcsSecurityGroup=$EcsSecurityGroup", "TargetGroupArn=$AlbTargetGroupArn" `
    -Region $Region)) { exit 1 }

# ============================================================================
# Step 3: Deploy Report Service
# ============================================================================
Write-Host "`n[3/4] Deploying Report Service..." -ForegroundColor Cyan

if (-not (Deploy-StackWithLogging -StackName $ReportServiceStackName -TemplateFile "11-services/report-service.yaml" `
    -ParameterOverrides "ClientName=$ClientName", "ClusterArn=$ClusterArn", "TaskDefinitionArn=$ReportTaskDefinitionArn", "PrivateSubnet1=$PrivateSubnet1", "PrivateSubnet2=$PrivateSubnet2", "EcsSecurityGroup=$EcsSecurityGroup", "TargetGroupArn=$NlbTargetGroupArn" `
    -Region $Region)) { exit 1 }

# ============================================================================
# Step 4: Deploy Worker Service
# ============================================================================
Write-Host "`n[4/4] Deploying Worker Service..." -ForegroundColor Cyan

if (-not (Deploy-StackWithLogging -StackName $WorkerServiceStackName -TemplateFile "11-services/worker-service.yaml" `
    -ParameterOverrides "ClientName=$ClientName", "ClusterArn=$ClusterArn", "TaskDefinitionArn=$WorkerTaskDefinitionArn", "PrivateSubnet1=$PrivateSubnet1", "PrivateSubnet2=$PrivateSubnet2", "EcsSecurityGroup=$EcsSecurityGroup" `
    -Region $Region)) { exit 1 }

Write-Host "`n✅ ECS Services Deployment Complete!" -ForegroundColor Green
Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Verify service connectivity" -ForegroundColor White
Write-Host "  2. Monitor auto-scaling events in AWS Console" -ForegroundColor White
