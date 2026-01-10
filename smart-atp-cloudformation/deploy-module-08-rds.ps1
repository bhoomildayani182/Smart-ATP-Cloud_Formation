# ============================================================================
# Smart ATP - Module 08: RDS Database Deployment Script
# ============================================================================
# This script deploys the RDS module along with all required dependencies:
#   1. Networking (VPC, Subnets, Security Groups)
#   2. Secrets Manager (DB Password)
#   3. Parameter Group
#   4. RDS MySQL Instance
#
# Usage: .\deploy-module-08-rds.ps1 -ClientName "gujaratyoga" [-Profile "myprofile"]
# ============================================================================

param(
    [Parameter(Mandatory=$true)]
    [string]$ClientName,
    
    [Parameter(Mandatory=$false)]
    [string]$Profile = "smart",
    
    [Parameter(Mandatory=$false)]
    [string]$VpcCIDR = "10.0.0.0/16",
    
    [Parameter(Mandatory=$false)]
    [string]$DBInstanceClass = "db.t3.micro",
    
    [Parameter(Mandatory=$false)]
    [string]$DBAllocatedStorage = "20",
    
    [Parameter(Mandatory=$false)]
    [string]$EnableMultiAZ = "false",
    
    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",
    
    [switch]$SkipNetworking,
    [switch]$SkipSecrets,
    [switch]$SkipParameterGroup
)

$ClientName = $ClientName.Trim().ToLower()
Write-Host "ClientName: $ClientName" -ForegroundColor Green
if ($ClientName -notmatch '^[a-z0-9-]+$') {
    Write-Host "❌ Invalid ClientName: '$ClientName'" -ForegroundColor Red
    exit 1
}

$ErrorActionPreference = "Stop"

# AWS Configuration
if ($Profile) { $env:AWS_PROFILE = $Profile }

# Stack names
$NetworkingStackName = "smart-atp-$ClientName-networking"
$SecretsStackName = "smart-atp-$ClientName-secrets"
$ParamGroupStackName = "smart-atp-$ClientName-db-params"
$RdsStackName = "smart-atp-$ClientName-rds"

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
    
    # Start Deployment in Background Job
    $job = Start-Job -ScriptBlock {
        param($StackName, $TemplateFile, $ParamString, $Region, $Capabilities)
        $ErrorActionPreference = "Stop"
        
        $capArgs = @()
        if ($Capabilities) {
            $capArgs = @("--capabilities", "CAPABILITY_IAM", "CAPABILITY_NAMED_IAM")
        }
        
        $Params = $ParamString -split " "
        
        # Use aws cloudformation deploy (idempotent)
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
    
    # Check status
    $stackStatus = aws cloudformation describe-stacks --stack-name $StackName --region $Region --query "Stacks[0].StackStatus" --output text 2>$null
    
    if ($stackStatus -in "CREATE_COMPLETE", "UPDATE_COMPLETE", "IMPORT_COMPLETE") {
        Write-Host "✅ $StackName deployed successfully." -ForegroundColor Green
        return $true
    } else {
        Write-Host "❌ $StackName deployment FAILED. Status: $stackStatus" -ForegroundColor Red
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

function Assert-NotEmpty {
    param($Name, $Value)
    if (-not $Value) {
        throw "❌ Required value '$Name' is empty. Ensure the dependent stack exists and outputs are correct."
    }
}

# ============================================================================
# Execution Flow
# ============================================================================

# 1. Networking
if (-not (Deploy-StackWithLogging -StackName $NetworkingStackName -TemplateFile "01-networking/vpc.yaml" -ParameterOverrides "ClientName=$ClientName", "VpcCIDR=$VpcCIDR" -Region $Region)) { exit 1 }

$VpcId = Get-StackOutput $NetworkingStackName "VpcId" $Region
$PrivateSubnet1 = Get-StackOutput $NetworkingStackName "PrivateSubnet1" $Region
$PrivateSubnet2 = Get-StackOutput $NetworkingStackName "PrivateSubnet2" $Region
$RdsSecurityGroup = Get-StackOutput $NetworkingStackName "RdsSecurityGroup" $Region

Assert-NotEmpty "VpcId" $VpcId
Assert-NotEmpty "PrivateSubnet1" $PrivateSubnet1
Assert-NotEmpty "PrivateSubnet2" $PrivateSubnet2
Assert-NotEmpty "RdsSecurityGroup" $RdsSecurityGroup

# 2. Secrets Manager
if (-not (Deploy-StackWithLogging -StackName $SecretsStackName -TemplateFile "07-secrets/secrets-manager.yaml" -ParameterOverrides "ClientName=$ClientName" -Region $Region)) { exit 1 }

$SecretArn = Get-StackOutput $SecretsStackName "SecretArn" $Region
Assert-NotEmpty "SecretArn" $SecretArn

# 3. Parameter Group
if (-not (Deploy-StackWithLogging -StackName $ParamGroupStackName -TemplateFile "08-database/parameter-group.yaml" -ParameterOverrides "ClientName=$ClientName" -Region $Region)) { exit 1 }

$ParameterGroupName = Get-StackOutput $ParamGroupStackName "ParameterGroupName" $Region
Assert-NotEmpty "ParameterGroupName" $ParameterGroupName

# 4. RDS Instance
# Retrieve Credentials from Secrets Manager for passing to RDS Stack (Required pattern)
$SecretValue = aws secretsmanager get-secret-value --secret-id $SecretArn --region $Region --query "SecretString" --output text | ConvertFrom-Json
$MasterPassword = $SecretValue.DB_PASSWORD
$MasterUsername = $SecretValue.DB_USER

Write-Host "Gathered Dependencies:" -ForegroundColor Gray
Write-Host "  Network: $VpcId" -ForegroundColor Gray
Write-Host "  Secret: $SecretArn" -ForegroundColor Gray
Write-Host "  ParamGroup: $ParameterGroupName" -ForegroundColor Gray
Write-Host "  User: $MasterUsername" -ForegroundColor Gray
Write-Host "`nWarning: Deploying RDS instance takes 10-15 minutes..." -ForegroundColor Yellow

# Ensure boolean strings are lowercase for CloudFormation
$MultiAZParam = $EnableMultiAZ.ToString().ToLower()

if (-not (Deploy-StackWithLogging -StackName $RdsStackName -TemplateFile "08-database/rds.yaml" `
    -ParameterOverrides "ClientName=$ClientName", "Environment=production", "DBInstanceClass=$DBInstanceClass", "DBAllocatedStorage=$DBAllocatedStorage", "EnableMultiAZ=$MultiAZParam", "VpcId=$VpcId", "PrivateSubnet1=$PrivateSubnet1", "PrivateSubnet2=$PrivateSubnet2", "RdsSecurityGroup=$RdsSecurityGroup", "ParameterGroupName=$ParameterGroupName", "MasterPassword=$MasterPassword", "MasterUsername=$MasterUsername" `
    -Region $Region)) { exit 1 }

# Show Outputs
$RdsEndpoint = Get-StackOutput $RdsStackName "RdsEndpoint" $Region
Write-Host "`n✅ RDS Deployment Complete!" -ForegroundColor Green
Write-Host "  Endpoint: $RdsEndpoint" -ForegroundColor White
