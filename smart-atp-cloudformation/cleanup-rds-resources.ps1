# Check and Clean RDS Resources

$Region = "us-east-1"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  RDS Resources Cleanup" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# Check DB Parameter Groups
Write-Host "[1/2] Checking DB Parameter Groups..." -ForegroundColor Yellow

$paramGroups = aws rds describe-db-parameter-groups --region $Region 2>$null | ConvertFrom-Json

if ($paramGroups.DBParameterGroups) {
    $smartAtpGroups = $paramGroups.DBParameterGroups | Where-Object { 
        $_.DBParameterGroupName -like "*smart-atp*" -or 
        $_.DBParameterGroupName -like "*adaptscaletechnologies*" 
    }
    
    if ($smartAtpGroups) {
        Write-Host "  Found existing parameter groups:" -ForegroundColor Red
        foreach ($group in $smartAtpGroups) {
            Write-Host "    - $($group.DBParameterGroupName)" -ForegroundColor White
            
            # Try to delete
            Write-Host "      Deleting..." -ForegroundColor Yellow
            aws rds delete-db-parameter-group --db-parameter-group-name $group.DBParameterGroupName --region $Region 2>$null
            
            if ($LASTEXITCODE -eq 0) {
                Write-Host "      ✅ Deleted" -ForegroundColor Green
            } else {
                Write-Host "      ❌ Failed to delete (may be in use)" -ForegroundColor Red
            }
        }
    } else {
        Write-Host "  ✅ No Smart ATP parameter groups found" -ForegroundColor Green
    }
} else {
    Write-Host "  ✅ No parameter groups found" -ForegroundColor Green
}

# Check DB Subnet Groups
Write-Host "`n[2/2] Checking DB Subnet Groups..." -ForegroundColor Yellow

$subnetGroups = aws rds describe-db-subnet-groups --region $Region 2>$null | ConvertFrom-Json

if ($subnetGroups.DBSubnetGroups) {
    $smartAtpSubnetGroups = $subnetGroups.DBSubnetGroups | Where-Object { 
        $_.DBSubnetGroupName -like "*smart-atp*" -or 
        $_.DBSubnetGroupName -like "*adaptscaletechnologies*" 
    }
    
    if ($smartAtpSubnetGroups) {
        Write-Host "  Found existing subnet groups:" -ForegroundColor Red
        foreach ($group in $smartAtpSubnetGroups) {
            Write-Host "    - $($group.DBSubnetGroupName)" -ForegroundColor White
            
            # Try to delete
            Write-Host "      Deleting..." -ForegroundColor Yellow
            aws rds delete-db-subnet-group --db-subnet-group-name $group.DBSubnetGroupName --region $Region 2>$null
            
            if ($LASTEXITCODE -eq 0) {
                Write-Host "      ✅ Deleted" -ForegroundColor Green
            } else {
                Write-Host "      ❌ Failed to delete (may be in use)" -ForegroundColor Red
            }
        }
    } else {
        Write-Host "  ✅ No Smart ATP subnet groups found" -ForegroundColor Green
    }
} else {
    Write-Host "  ✅ No subnet groups found" -ForegroundColor Green
}

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "  Cleanup Complete" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Green
