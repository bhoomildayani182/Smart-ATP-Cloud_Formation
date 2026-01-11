# ============================================================================
# Smart ATP - Module 10: Load Balancing Deployment
# ============================================================================
# Deploys Application Load Balancer (ALB) and Network Load Balancer (NLB)
# Requires: Module 01 (Networking) and Module 02 (DNS/ACM)
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$ClientName = "adaptscaletechnologies",

    [Parameter(Mandatory=$false)]
    [string]$Region = "us-east-1",

    [Parameter(Mandatory=$false)]
    [string]$Profile = "smart",

    [Parameter(Mandatory=$false)]
    [string]$LbClientName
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
$CertStackName       = "smart-atp-$ClientName-certificate"
$AlbStackName        = "smart-atp-$ClientName-alb"
$NlbStackName        = "smart-atp-$ClientName-nlb"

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
Write-Host "Module 10: Load Balancing Deployment" -ForegroundColor Blue
Write-Host "========================================" -ForegroundColor Blue

# ============================================================================
# Step 1: Retrieve Dependencies
# ============================================================================
Write-Host "`n[1/3] Retrieving dependencies..." -ForegroundColor Cyan

# Networking
$VpcId = Get-StackOutput $NetworkingStackName "VpcId" $Region
$PublicSubnet1 = Get-StackOutput $NetworkingStackName "PublicSubnet1" $Region
$PublicSubnet2 = Get-StackOutput $NetworkingStackName "PublicSubnet2" $Region
$AlbSecurityGroup = Get-StackOutput $NetworkingStackName "AlbSecurityGroup" $Region

# ACM Certificate
$CertificateArn = Get-StackOutput $CertStackName "CertificateArn" $Region

Assert-NotEmpty "VpcId" $VpcId
Assert-NotEmpty "PublicSubnet1" $PublicSubnet1
Assert-NotEmpty "PublicSubnet2" $PublicSubnet2
Assert-NotEmpty "AlbSecurityGroup" $AlbSecurityGroup
Assert-NotEmpty "CertificateArn" $CertificateArn

Write-Host "  VPC: $VpcId" -ForegroundColor Gray
Write-Host "  Subnets: $PublicSubnet1, $PublicSubnet2" -ForegroundColor Gray
Write-Host "  ALB SG: $AlbSecurityGroup" -ForegroundColor Gray
Write-Host "  Certificate: $CertificateArn" -ForegroundColor Gray

# ============================================================================
# Step 2: Deploy ALB
# ============================================================================
Write-Host "`n[2/3] Deploying Application Load Balancer..." -ForegroundColor Cyan

if (-not (Deploy-StackWithLogging -StackName $AlbStackName -TemplateFile "10-load-balancing/alb.yaml" `
    -ParameterOverrides "ClientName=$LbClientName", "VpcId=$VpcId", "PublicSubnet1=$PublicSubnet1", "PublicSubnet2=$PublicSubnet2", "AlbSecurityGroup=$AlbSecurityGroup", "CertificateArn=$CertificateArn" `
    -Region $Region)) { exit 1 }

# ============================================================================
# Step 3: Deploy NLB
# ============================================================================
Write-Host "`n[3/3] Deploying Network Load Balancer..." -ForegroundColor Cyan

if (-not (Deploy-StackWithLogging -StackName $NlbStackName -TemplateFile "10-load-balancing/nlb.yaml" `
    -ParameterOverrides "ClientName=$LbClientName", "VpcId=$VpcId", "PublicSubnet1=$PublicSubnet1", "PublicSubnet2=$PublicSubnet2" `
    -Region $Region)) { exit 1 }

# ============================================================================
# Display Outputs
# ============================================================================
Write-Host "`nRetrieving Load Balancer details..." -ForegroundColor Cyan

$AlbDns = Get-StackOutput $AlbStackName "AlbDnsName" $Region
$NlbDns = Get-StackOutput $NlbStackName "NlbDnsName" $Region

Write-Host "`n✅ Load Balancing Deployment Complete!" -ForegroundColor Green
Write-Host "  ALB DNS: $AlbDns" -ForegroundColor White
Write-Host "  NLB DNS: $NlbDns" -ForegroundColor White
Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "  1. Update DNS records (CNAME) to point to these load balancers" -ForegroundColor White
Write-Host "  2. Deploy ECS Services (Module 09)" -ForegroundColor White
