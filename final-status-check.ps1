# Final verification of deployment

$ClientName = "adaptscaletechnologies"
$Region = "us-east-1"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Final Deployment Status" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# 1. ECS Services
Write-Host "[1] ECS Services Status:" -ForegroundColor Yellow

$cluster = "ecs-smart-atp-$ClientName-cluster"
$services = @(
    @{Name="API"; Service="ecs-smart-atp-$ClientName-service"},
    @{Name="Report"; Service="ecs-smart-atp-$ClientName-report-service"},
    @{Name="Worker"; Service="ecs-smart-atp-$ClientName-worker-service"}
)

$allActive = $true
foreach ($svc in $services) {
    $result = aws ecs describe-services --cluster $cluster --services $svc.Service --region $Region 2>&1 | ConvertFrom-Json
    if ($result.services -and $result.services[0].serviceName) {
        $service = $result.services[0]
        $statusColor = if ($service.status -eq "ACTIVE") { "Green" } else { "Red" }
        Write-Host "  $($svc.Name): $($service.status) (Desired: $($service.desiredCount), Running: $($service.runningCount))" -ForegroundColor $statusColor
        if ($service.status -ne "ACTIVE") { $allActive = $false }
    } else {
        Write-Host "  $($svc.Name): NOT FOUND" -ForegroundColor Red
        $allActive = $false
    }
}

# 2. Running Tasks
Write-Host "`n[2] Running Tasks:" -ForegroundColor Yellow
$tasks = aws ecs list-tasks --cluster $cluster --region $Region 2>&1 | ConvertFrom-Json
if ($tasks.taskArns) {
    Write-Host "  Total tasks: $($tasks.taskArns.Count)" -ForegroundColor Green
} else {
    Write-Host "  No tasks running" -ForegroundColor Red
}

# 3. Load Balancer
Write-Host "`n[3] Load Balancer:" -ForegroundColor Yellow
$albDns = aws elbv2 describe-load-balancers --region $Region --query "LoadBalancers[?LoadBalancerName=='smart-atp-$ClientName-alb'].DNSName" --output text 2>$null
if ($albDns) {
    Write-Host "  ALB DNS: $albDns" -ForegroundColor Green
    Write-Host "  Health Check URL: http://$albDns/HealthCheck" -ForegroundColor Cyan
} else {
    Write-Host "  ALB not found" -ForegroundColor Red
}

# 4. Overall Status
Write-Host "`n========================================" -ForegroundColor Cyan
if ($allActive -and $tasks.taskArns) {
    Write-Host "  STATUS: DEPLOYED SUCCESSFULLY" -ForegroundColor Green
    Write-Host "========================================`n" -ForegroundColor Cyan
    Write-Host "Next steps:" -ForegroundColor Yellow
    Write-Host "  1. Wait 2-3 minutes for health checks" -ForegroundColor White
    Write-Host "  2. Test: http://$albDns/HealthCheck" -ForegroundColor Cyan
} else {
    Write-Host "  STATUS: DEPLOYMENT INCOMPLETE" -ForegroundColor Yellow
    Write-Host "========================================`n" -ForegroundColor Cyan
    Write-Host "Some services may still be starting..." -ForegroundColor Yellow
}

Write-Host ""
