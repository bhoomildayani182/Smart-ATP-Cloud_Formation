# validate-module-09-ecs.ps1
# Validates CloudFormation templates for the ECS module
# Usage: pwsh ./validate-module-09-ecs.ps1

$ErrorActionPreference = "Stop"

Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "Smart ATP - ECS Module Validation" -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan

function Validate-Template {
    param (
        [string]$Path
    )

    $filename = Split-Path $Path -Leaf
    Write-Host "Validating $filename..." -NoNewline -ForegroundColor Gray
    
    if (-not (Test-Path $Path)) {
        Write-Host " NOT FOUND" -ForegroundColor Red
        Write-Host "  ❌ File does not exist: $Path" -ForegroundColor Red
        return $false
    }
    
    try {
        aws cloudformation validate-template --template-body file://$Path 2>&1 | Out-Null
        Write-Host " OK" -ForegroundColor Green
        return $true
    } catch {
        Write-Host " FAILED" -ForegroundColor Red
        Write-Host "  ❌ Validation error:" -ForegroundColor Red
        Write-Host $_.Exception.Message -ForegroundColor Red
        return $false
    }
}

$templates = @(
    "09-ecs/cluster.yaml",
    "09-ecs/task-definitions.yaml"
)

$hasErrors = $false

foreach ($template in $templates) {
    if (-not (Validate-Template -Path $template)) {
        $hasErrors = $true
    }
}

Write-Host "`n=============================================" -ForegroundColor Cyan
if ($hasErrors) {
    Write-Host "❌ Validation FAILED. Please fix errors above." -ForegroundColor Red
    exit 1
} else {
    Write-Host "✅ All templates validated successfully." -ForegroundColor Green
    exit 0
}
