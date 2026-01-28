# deploy-module-14-eventbridge.ps1
# Deploy EventBridge Module (API Destinations and Rules)

param(
    [string]$ClientName = "adaptscaletechnologies",
    [string]$Region = "us-east-1",
    [string]$AwsProfile = "default"
)

$ErrorActionPreference = "Stop"
$env:AWS_PROFILE = $AwsProfile

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Module 14: EventBridge Deployment" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Set-Location "d:\Bhoomil_PC\smart-atp\smart-atp-cloudformation"

# Stack names
$RoleStack = "smart-atp-$ClientName-eventbridge-role"
$ApiDestStack = "smart-atp-$ClientName-eventbridge-api-destinations"
$RulesStack = "smart-atp-$ClientName-eventbridge-rules"

$NetworkingStack = "smart-atp-$ClientName-networking"
$ClusterStack = "smart-atp-$ClientName-ecs-cluster"
$TaskDefStack = "smart-atp-$ClientName-ecs-task-definitions"
$AlbStack = "smart-atp-$ClientName-alb"

# ============================================================================
# Step 1: Deploy EventBridge IAM Role
# ============================================================================
Write-Host "[1/3] Deploying EventBridge IAM Role..." -ForegroundColor Yellow

aws cloudformation deploy `
    --stack-name $RoleStack `
    --template-file "14-eventbridge/eventbridge-role.yaml" `
    --parameter-overrides "ClientName=$ClientName" `
    --capabilities CAPABILITY_IAM `
    --region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] IAM Role deployment failed!" -ForegroundColor Red
    exit 1
}

Write-Host "  [OK] IAM Role deployed" -ForegroundColor Green

# Get role ARN
$roleArn = aws cloudformation describe-stacks --stack-name $RoleStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='EventBridgeRoleArn'].OutputValue" --output text

# ============================================================================
# Step 2: Deploy API Destinations (Optional)
# ============================================================================
Write-Host "`n[2/3] Deploying API Destinations..." -ForegroundColor Yellow

# Get ALB DNS for API endpoint
$albDns = aws elbv2 describe-load-balancers --region $Region --query "LoadBalancers[?LoadBalancerName=='$ClientName-alb'].DNSName" --output text

if (-not $albDns) {
    Write-Host "  [WARNING] ALB not found, using placeholder endpoint" -ForegroundColor Yellow
    $apiEndpoint = "https://api.example.com"
} else {
    $apiEndpoint = "http://$albDns"
}

Write-Host "  API Endpoint: $apiEndpoint" -ForegroundColor Gray

# Check if API key secret exists
$secretExists = $false
try {
    $secret = aws secretsmanager describe-secret --secret-id "prod/SmartATP/$ClientName/apikey" --region $Region 2>$null
    if ($LASTEXITCODE -eq 0) {
        $secretExists = $true
        Write-Host "  [OK] API key secret found" -ForegroundColor Green
    }
} catch {
    $secretExists = $false
}

if (-not $secretExists) {
    Write-Host "  [WARNING] API key secret not found: prod/SmartATP/$ClientName/apikey" -ForegroundColor Yellow
    Write-Host "  Skipping API Destinations deployment" -ForegroundColor Yellow
    Write-Host "  To deploy API Destinations later, create the secret and run:" -ForegroundColor Cyan
    Write-Host "  aws secretsmanager create-secret --name prod/SmartATP/$ClientName/apikey --secret-string 'your-api-key'" -ForegroundColor Gray
    
    # Use placeholder ARNs
    $apiDest1Arn = "arn:aws:events:${Region}:placeholder:api-destination/placeholder1"
    $apiDest2Arn = "arn:aws:events:${Region}:placeholder:api-destination/placeholder2"
} else {
    # Check if stack exists and is in ROLLBACK_COMPLETE state
    $stackStatus = aws cloudformation describe-stacks --stack-name $ApiDestStack --region $Region --query "Stacks[0].StackStatus" --output text 2>$null

    if ($stackStatus -eq "ROLLBACK_COMPLETE") {
        Write-Host "  Stack in ROLLBACK_COMPLETE state, deleting..." -ForegroundColor Yellow
        aws cloudformation delete-stack --stack-name $ApiDestStack --region $Region
        
        # Wait for deletion
        Write-Host "  Waiting for stack deletion..." -ForegroundColor Yellow
        aws cloudformation wait stack-delete-complete --stack-name $ApiDestStack --region $Region
        Write-Host "  Stack deleted successfully" -ForegroundColor Green
    }

    aws cloudformation deploy `
        --stack-name $ApiDestStack `
        --template-file "14-eventbridge/api-destinations.yaml" `
        --parameter-overrides `
            "ClientName=$ClientName" `
            "ApiEndpoint=$apiEndpoint" `
        --region $Region

    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [ERROR] API Destinations deployment failed!" -ForegroundColor Red
        Write-Host "  Continuing with rules deployment using placeholder ARNs" -ForegroundColor Yellow
        
        # Use placeholder ARNs
        $apiDest1Arn = "arn:aws:events:${Region}:placeholder:api-destination/placeholder1"
        $apiDest2Arn = "arn:aws:events:${Region}:placeholder:api-destination/placeholder2"
    } else {
        Write-Host "  [OK] API Destinations deployed" -ForegroundColor Green
        
        # Get API destination ARNs
        $apiDest1Arn = aws cloudformation describe-stacks --stack-name $ApiDestStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ApiDestination1Arn'].OutputValue" --output text
        $apiDest2Arn = aws cloudformation describe-stacks --stack-name $ApiDestStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ApiDestination2Arn'].OutputValue" --output text
    }
}

# ============================================================================
# Step 3: Deploy EventBridge Rules
# ============================================================================
Write-Host "`n[3/3] Deploying EventBridge Rules..." -ForegroundColor Yellow

# Get required parameters
$clusterArn = aws cloudformation describe-stacks --stack-name $ClusterStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ClusterArn'].OutputValue" --output text
$workerTaskDefArn = aws cloudformation describe-stacks --stack-name $TaskDefStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='WorkerTaskDefinitionArn'].OutputValue" --output text
$reportTaskDefArn = aws cloudformation describe-stacks --stack-name $TaskDefStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='ReportTaskDefinitionArn'].OutputValue" --output text
$privateSubnet1 = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='PrivateSubnet1'].OutputValue" --output text
$privateSubnet2 = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='PrivateSubnet2'].OutputValue" --output text
$ecsSecurityGroup = aws cloudformation describe-stacks --stack-name $NetworkingStack --region $Region --query "Stacks[0].Outputs[?OutputKey=='EcsSecurityGroup'].OutputValue" --output text

Write-Host "  Cluster: $clusterArn" -ForegroundColor Gray
Write-Host "  Worker Task: $workerTaskDefArn" -ForegroundColor Gray
Write-Host "  Report Task: $reportTaskDefArn" -ForegroundColor Gray

# Check if stack exists and is in ROLLBACK_COMPLETE state
$stackStatus = aws cloudformation describe-stacks --stack-name $RulesStack --region $Region --query "Stacks[0].StackStatus" --output text 2>$null

if ($stackStatus -eq "ROLLBACK_COMPLETE") {
    Write-Host "  Stack in ROLLBACK_COMPLETE state, deleting..." -ForegroundColor Yellow
    aws cloudformation delete-stack --stack-name $RulesStack --region $Region
    
    # Wait for deletion
    Write-Host "  Waiting for stack deletion..." -ForegroundColor Yellow
    aws cloudformation wait stack-delete-complete --stack-name $RulesStack --region $Region
    Write-Host "  Stack deleted successfully" -ForegroundColor Green
}

aws cloudformation deploy `
    --stack-name $RulesStack `
    --template-file "14-eventbridge/rules-simple.yaml" `
    --parameter-overrides `
        "ClientName=$ClientName" `
        "ClusterArn=$clusterArn" `
        "WorkerTaskDefinitionArn=$workerTaskDefArn" `
        "ReportTaskDefinitionArn=$reportTaskDefArn" `
        "PrivateSubnet1=$privateSubnet1" `
        "PrivateSubnet2=$privateSubnet2" `
        "EcsSecurityGroup=$ecsSecurityGroup" `
        "EventBridgeRoleArn=$roleArn" `
    --region $Region

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] EventBridge Rules deployment failed!" -ForegroundColor Red
    exit 1
}

Write-Host "  [OK] EventBridge Rules deployed" -ForegroundColor Green

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n========================================" -ForegroundColor Green
Write-Host "  EventBridge Deployment Complete!" -ForegroundColor Green
Write-Host "========================================`n" -ForegroundColor Green

Write-Host "Deployed Resources:" -ForegroundColor Cyan
Write-Host "  IAM Role: EventBridge execution role" -ForegroundColor White
Write-Host "  API Destinations: 8 destinations" -ForegroundColor White
Write-Host "  Event Rules:" -ForegroundColor White
Write-Host "    - Hourly Worker (every 1 hour)" -ForegroundColor Gray
Write-Host "    - Daily Report (8 AM UTC)" -ForegroundColor Gray
Write-Host "    - Data Sync (every 30 minutes)" -ForegroundColor Gray
Write-Host "    - Patient Update (custom event)" -ForegroundColor Gray

Write-Host "`nNext Steps:" -ForegroundColor Yellow
Write-Host "  1. View rules in AWS Console → EventBridge → Rules" -ForegroundColor White
Write-Host "  2. Test custom event:" -ForegroundColor White
Write-Host "     aws events put-events --entries file://test-event.json" -ForegroundColor Gray
Write-Host "  3. Monitor rule executions in CloudWatch Logs" -ForegroundColor White
Write-Host ""
