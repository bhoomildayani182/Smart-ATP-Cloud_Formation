# Check for existing DB Subnet Groups

$Region = "us-east-1"

Write-Host "`nChecking for existing DB Subnet Groups...`n" -ForegroundColor Cyan

$groups = aws rds describe-db-subnet-groups --region $Region 2>$null | ConvertFrom-Json

if ($groups.DBSubnetGroups) {
    $smartAtpGroups = $groups.DBSubnetGroups | Where-Object { 
        $_.DBSubnetGroupName -like "*smart-atp*" -or 
        $_.DBSubnetGroupName -like "*adaptscaletechnologies*" 
    }
    
    if ($smartAtpGroups) {
        Write-Host "Found existing DB Subnet Groups:" -ForegroundColor Yellow
        foreach ($group in $smartAtpGroups) {
            Write-Host "  - $($group.DBSubnetGroupName)" -ForegroundColor White
            Write-Host "    Status: $($group.SubnetGroupStatus)" -ForegroundColor Gray
            Write-Host "    Subnets: $($group.Subnets.Count)" -ForegroundColor Gray
            Write-Host ""
        }
        
        Write-Host "These need to be deleted before deployment can succeed." -ForegroundColor Yellow
        Write-Host "`nTo delete:" -ForegroundColor Cyan
        foreach ($group in $smartAtpGroups) {
            Write-Host "  aws rds delete-db-subnet-group --db-subnet-group-name $($group.DBSubnetGroupName) --region $Region" -ForegroundColor Gray
        }
    } else {
        Write-Host "No Smart ATP DB Subnet Groups found" -ForegroundColor Green
    }
} else {
    Write-Host "No DB Subnet Groups found" -ForegroundColor Green
}
