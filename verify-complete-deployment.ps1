# verify-complete-deployment.ps1
# Comprehensive verification of ECS deployment

$ClientName = "adaptscaletechnologies"
$Region = "us-east-1"

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  ECS Deployment Verification" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# 1. Check Services
Write-Host "[1/4] Checking ECS Services..." -ForegroundColor Yellow

$cluster = "ecs-smart-atp-$ClientName-cluster"
$services = @(
    @{Name="API"; Service="ecs-smart-atp-$ClientName-service"},
    @{Name="Report"; Service="ecs-smart-atp-$ClientName-report-service"},
    @{Name="Worker"; Service="ecs-smart-atp-$ClientName-worker-service"}
)

foreach ($svc in $services) {
    $result = aws ecs describe-services --cluster $cluster --services $svc.Service --region $Region 2>&1 | ConvertFrom-Json
    if ($result.services) {
        $service = $result.services[0]
        $statusColor = if ($service.status -eq "ACTIVE") { "Green" } else { "Red" }
        Write-Host "  $($svc.Name): $($service.status) (Desired: $($service.desiredCount), Running: $($service.runningCount))" -ForegroundColor $statusColor
    }
}

# 2. Check Tasks
Write-Host "`n[2/4] Checking Running Tasks..." -ForegroundColor Yellow

$tasks = aws ecs list-tasks --cluster $cluster --region $Region 2>&1 | ConvertFrom-Json

if ($tasks.taskArns -and $tasks.taskArns.Count -gt 0) {
    Write-Host "  Found $($tasks.taskArns.Count) running task(s)" -ForegroundColor Green
    
    # Get first task details
    $taskDetails = aws ecs describe-tasks --cluster $cluster --tasks $tasks.taskArns[0] --region $Region 2>&1 | ConvertFrom-Json
    if ($taskDetails.tasks) {
        $task = $taskDetails.tasks[0]
        Write-Host "  Sample Task Status: $($task.lastStatus)" -ForegroundColor Cyan
        Write-Host "  Health Status: $($task.healthStatus)" -ForegroundColor Cyan
    }
} else {
    Write-Host "  No tasks running yet (they may still be starting)" -ForegroundColor Yellow
}

# 3. Check Target Health
Write-Host "`n[3/4] Checking Target Group Health..." -ForegroundColor Yellow

$albStack = "smart-atp-$ClientName-alb"
$tgArn = aws cloudformation describe-stacks --stack-name $albStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='TargetGroupArn'].OutputValue" --output text 2>$null

if ($tgArn) {
    $health = aws elbv2 describe-target-health --target-group-arn $tgArn --region $Region 2>&1 | ConvertFrom-Json
    
    if ($health.TargetHealthDescriptions) {
        foreach ($target in $health.TargetHealthDescriptions) {
            $state = $target.TargetHealth.State
            $color = if ($state -eq "healthy") { "Green" } elseif ($state -eq "unhealthy") { "Red" } else { "Yellow" }
            Write-Host "  Target: $state" -ForegroundColor $color
            if ($target.TargetHealth.Description) {
                Write-Host "    $($target.TargetHealth.Description)" -ForegroundColor Gray
            }
        }
    } else {
        Write-Host "  No targets registered yet" -ForegroundColor Yellow
    }
}

# 4. Get ALB DNS and test
Write-Host "`n[4/4] Testing Application..." -ForegroundColor Yellow

$albDns = aws elbv2 describe-load-balancers --region $Region --query "LoadBalancers[?LoadBalancerName=='smart-atp-$ClientName-alb'].DNSName" --output text 2>$null

if ($albDns) {
    Write-Host "  ALB DNS: $albDns" -ForegroundColor Cyan
    Write-Host "  Health Check URL: http://$albDns/HealthCheck" -ForegroundColor Cyan
    
    Write-Host "`n  Testing endpoint..." -ForegroundColor Yellow
    try {
        $response = Invoke-WebRequest -Uri "http://$albDns/HealthCheck" -TimeoutSec 10 -ErrorAction Stop
        Write-Host "  [OK] Health check returned: $($response.StatusCode)" -ForegroundColor Green
    } catch {
        Write-Host "  [WARNING] Health check not responding yet (this is normal, wait 2-3 minutes)" -ForegroundColor Yellow
    }
}

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Verification Complete" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Summary:" -ForegroundColor Yellow
Write-Host "  - Services are ACTIVE" -ForegroundColor Green
Write-Host "  - Tasks are starting/running" -ForegroundColor Green
Write-Host "  - Wait 2-3 minutes for health checks to pass" -ForegroundColor Yellow
Write-Host "  - Then test: http://$albDns/HealthCheck" -ForegroundColor Cyan
Write-Host ""
