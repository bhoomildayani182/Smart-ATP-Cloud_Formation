# =============================================================================
# Deployment Utility Functions
# =============================================================================
# Shared utilities for CloudFormation deployment scripts
# =============================================================================

# -----------------------------------------------------------------------------
# Logging Functions
# -----------------------------------------------------------------------------

function Write-DeploymentLog {
    param(
        [string]$Message,
        [ValidateSet('Info', 'Success', 'Warning', 'Error')]
        [string]$Level = 'Info'
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $color = switch ($Level) {
        'Info'    { 'Cyan' }
        'Success' { 'Green' }
        'Warning' { 'Yellow' }
        'Error'   { 'Red' }
    }
    
    Write-Host "[$timestamp] $Message" -ForegroundColor $color
}

function Write-SectionHeader {
    param([string]$Title)
    
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Blue
    Write-Host " $Title" -ForegroundColor Blue
    Write-Host "========================================" -ForegroundColor Blue
}

function Write-StepHeader {
    param(
        [string]$Step,
        [string]$Description
    )
    
    Write-Host ""
    Write-Host "[$Step] $Description" -ForegroundColor Cyan
}

# -----------------------------------------------------------------------------
# Stack Management Functions
# -----------------------------------------------------------------------------

function Test-StackExists {
    param(
        [string]$StackName,
        [string]$Region
    )
    
    try {
        $null = aws cloudformation describe-stacks `
            --stack-name $StackName `
            --region $Region 2>$null
        return $true
    }
    catch {
        return $false
    }
}

function Get-StackStatus {
    param(
        [string]$StackName,
        [string]$Region
    )
    
    try {
        $status = aws cloudformation describe-stacks `
            --stack-name $StackName `
            --region $Region `
            --query "Stacks[0].StackStatus" `
            --output text 2>$null
        return $status
    }
    catch {
        return $null
    }
}

function Get-StackOutput {
    param(
        [string]$StackName,
        [string]$OutputKey,
        [string]$Region
    )
    
    try {
        $output = aws cloudformation describe-stacks `
            --stack-name $StackName `
            --region $Region `
            --query "Stacks[0].Outputs[?OutputKey=='$OutputKey'].OutputValue" `
            --output text 2>$null
        
        if ([string]::IsNullOrEmpty($output)) {
            Write-DeploymentLog "Warning: Output '$OutputKey' not found in stack '$StackName'" -Level Warning
            return $null
        }
        
        return $output
    }
    catch {
        Write-DeploymentLog "Error getting output '$OutputKey' from stack '$StackName': $_" -Level Error
        return $null
    }
}

function Wait-StackCompletion {
    param(
        [string]$StackName,
        [string]$Region,
        [ValidateSet('create', 'update', 'delete')]
        [string]$Operation = 'create',
        [int]$TimeoutMinutes = 60
    )
    
    $waitCommand = switch ($Operation) {
        'create' { 'stack-create-complete' }
        'update' { 'stack-update-complete' }
        'delete' { 'stack-delete-complete' }
    }
    
    Write-DeploymentLog "Waiting for stack $Operation to complete (timeout: $TimeoutMinutes min)..." -Level Info
    
    $startTime = Get-Date
    
    try {
        # Start the wait process
        aws cloudformation wait $waitCommand `
            --stack-name $StackName `
            --region $Region
        
        if ($LASTEXITCODE -eq 0) {
            $duration = [math]::Round(((Get-Date) - $startTime).TotalMinutes, 1)
            Write-DeploymentLog "Stack $Operation completed successfully in $duration minutes" -Level Success
            return $true
        }
        else {
            Write-DeploymentLog "Stack $Operation failed or timed out" -Level Error
            Get-StackEvents -StackName $StackName -Region $Region -MaxEvents 10
            return $false
        }
    }
    catch {
        Write-DeploymentLog "Error waiting for stack: $_" -Level Error
        Get-StackEvents -StackName $StackName -Region $Region -MaxEvents 10
        return $false
    }
}

function Get-StackEvents {
    param(
        [string]$StackName,
        [string]$Region,
        [int]$MaxEvents = 20
    )
    
    Write-DeploymentLog "Recent stack events:" -Level Info
    
    try {
        $events = aws cloudformation describe-stack-events `
            --stack-name $StackName `
            --region $Region `
            --max-items $MaxEvents `
            --output json | ConvertFrom-Json
        
        $failed = $events.StackEvents | Where-Object { 
            $_.ResourceStatus -like '*FAILED*' 
        } | Select-Object -First 5
        
        if ($failed) {
            foreach ($event in $failed) {
                Write-Host "  Resource: $($event.LogicalResourceId)" -ForegroundColor Yellow
                Write-Host "  Type: $($event.ResourceType)" -ForegroundColor Cyan
                Write-Host "  Status: $($event.ResourceStatus)" -ForegroundColor Red
                Write-Host "  Reason: $($event.ResourceStatusReason)" -ForegroundColor Red
                Write-Host ""
            }
        }
    }
    catch {
        Write-DeploymentLog "Could not retrieve stack events: $_" -Level Warning
    }
}

function Remove-StackSafely {
    param(
        [string]$StackName,
        [string]$Region,
        [bool]$Force = $false
    )
    
    if (-not (Test-StackExists -StackName $StackName -Region $Region)) {
        Write-DeploymentLog "Stack '$StackName' does not exist, skipping deletion" -Level Info
        return $true
    }
    
    if (-not $Force) {
        $confirm = Read-Host "Delete stack '$StackName'? (Y/N)"
        if ($confirm -notmatch '^[Yy]$') {
            Write-DeploymentLog "Stack deletion cancelled" -Level Warning
            return $false
        }
    }
    
    Write-DeploymentLog "Deleting stack '$StackName'..." -Level Warning
    
    try {
        aws cloudformation delete-stack `
            --stack-name $StackName `
            --region $Region
        
        if ($LASTEXITCODE -eq 0) {
            $success = Wait-StackCompletion -StackName $StackName -Region $Region -Operation delete -TimeoutMinutes 30
            return $success
        }
        else {
            Write-DeploymentLog "Failed to initiate stack deletion" -Level Error
            return $false
        }
    }
    catch {
        Write-DeploymentLog "Error deleting stack: $_" -Level Error
        return $false
    }
}

# -----------------------------------------------------------------------------
# Validation Functions
# -----------------------------------------------------------------------------

function Test-StackHealth {
    param(
        [string]$StackName,
        [string]$Region
    )
    
    $status = Get-StackStatus -StackName $StackName -Region $Region
    
    if ($null -eq $status) {
        Write-DeploymentLog "Stack '$StackName' does not exist" -Level Error
        return $false
    }
    
    $healthyStatuses = @('CREATE_COMPLETE', 'UPDATE_COMPLETE')
    
    if ($status -in $healthyStatuses) {
        Write-DeploymentLog "Stack '$StackName' is healthy (Status: $status)" -Level Success
        return $true
    }
    else {
        Write-DeploymentLog "Stack '$StackName' is not healthy (Status: $status)" -Level Warning
        return $false
    }
}

function Test-RequiredParameters {
    param(
        [hashtable]$Parameters
    )
    
    $allValid = $true
    
    foreach ($key in $Parameters.Keys) {
        $value = $Parameters[$key]
        if ([string]::IsNullOrEmpty($value)) {
            Write-DeploymentLog "Required parameter '$key' is missing or empty" -Level Error
            $allValid = $false
        }
    }
    
    return $allValid
}

# -----------------------------------------------------------------------------
# Deployment Helper Functions
# -----------------------------------------------------------------------------

function Deploy-CloudFormationStack {
    param(
        [string]$StackName,
        [string]$TemplatePath,
        [hashtable]$Parameters,
        [string]$Region,
        [bool]$WaitForCompletion = $true,
        [int]$TimeoutMinutes = 30
    )
    
    Write-DeploymentLog "Deploying stack: $StackName" -Level Info
    Write-DeploymentLog "Template: $TemplatePath" -Level Info
    
    # Build parameter string
    $paramString = ""
    foreach ($key in $Parameters.Keys) {
        $value = $Parameters[$key]
        $paramString += "ParameterKey=$key,ParameterValue=$value "
    }
    
    # Check if stack exists
    $stackExists = Test-StackExists -StackName $StackName -Region $Region
    
    if ($stackExists) {
        $status = Get-StackStatus -StackName $StackName -Region $Region
        Write-DeploymentLog "Stack already exists with status: $status" -Level Warning
        
        $choice = Read-Host "Options: [S]kip, [U]pdate, [R]ecreate? (S/U/R)"
        
        switch ($choice.ToUpper()) {
            'S' {
                Write-DeploymentLog "Skipping stack deployment" -Level Info
                return $true
            }
            'U' {
                Write-DeploymentLog "Updating existing stack..." -Level Info
                # Update logic would go here
                Write-DeploymentLog "Update not implemented yet, skipping" -Level Warning
                return $true
            }
            'R' {
                $deleted = Remove-StackSafely -StackName $StackName -Region $Region -Force $false
                if (-not $deleted) {
                    return $false
                }
            }
            default {
                Write-DeploymentLog "Invalid choice, skipping deployment" -Level Warning
                return $false
            }
        }
    }
    
    # Create stack
    Write-DeploymentLog "Creating stack..." -Level Info
    
    $createCmd = "aws cloudformation create-stack " +
                 "--stack-name $StackName " +
                 "--template-body file://$TemplatePath " +
                 "--parameters $paramString " +
                 "--region $Region"
    
    Invoke-Expression $createCmd
    
    if ($LASTEXITCODE -ne 0) {
        Write-DeploymentLog "Failed to create stack" -Level Error
        return $false
    }
    
    Write-DeploymentLog "Stack creation initiated" -Level Success
    
    if ($WaitForCompletion) {
        return Wait-StackCompletion -StackName $StackName -Region $Region -Operation create -TimeoutMinutes $TimeoutMinutes
    }
    
    return $true
}

