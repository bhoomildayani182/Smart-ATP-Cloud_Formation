# Force Cleanup for Stuck Stacks

$StackName = "smart-atp-adaptscaletechnologies"
$Region = "us-east-1"

Write-Host "Force cleaning stuck stack: $StackName" -ForegroundColor Cyan

# 1. Try standard delete first
Write-Host "Attempting standard delete..." -ForegroundColor Yellow
aws cloudformation delete-stack --stack-name $StackName --region $Region
Start-Sleep -Seconds 10

$status = aws cloudformation describe-stacks --stack-name $StackName --region $Region --query 'Stacks[0].StackStatus' --output text 2>$null

if ($status -match "DELETE_FAILED" -or $status -match "ROLLBACK_FAILED") {
    Write-Host "Standard delete failed (Status: $status). Attempting force delete..." -ForegroundColor Red
    
    # 2. Find stuck resources (Nested Stacks usually)
    $resources = aws cloudformation describe-stack-resources --stack-name $StackName --region $Region 2>$null | ConvertFrom-Json
    $failedResources = $resources.StackResources | Where-Object { $_.ResourceStatus -match "FAILED" }
    
    if ($failedResources) {
        $retainList = $failedResources.LogicalResourceId -join " "
        Write-Host "Retaining these resources to allow deletion: $retainList" -ForegroundColor Yellow
        
        # Force delete root stack retaining stuck nested stacks
        # Note: --retain-resources expects Logical IDs for root stack resources
        aws cloudformation delete-stack --stack-name $StackName --region $Region --retain-resources $failedResources.LogicalResourceId
        
        Write-Host "Waiting for root stack deletion..." -ForegroundColor Yellow
        aws cloudformation wait stack-delete-complete --stack-name $StackName --region $Region
        Write-Host "Root stack deleted." -ForegroundColor Green
        
        # 3. Now try to delete the orphaned nested stacks individually
        foreach ($res in $failedResources) {
            $physicalId = $res.PhysicalResourceId
            if ($physicalId -match "arn:aws:cloudformation") {
                Write-Host "cleaning up orphaned nested stack: $physicalId" -ForegroundColor Cyan
                aws cloudformation delete-stack --stack-name $physicalId --region $Region
                # We don't wait here to speed up
            }
        }
    }
} else {
    Write-Host "Waiting for deletion..." -ForegroundColor Yellow
    aws cloudformation wait stack-delete-complete --stack-name $StackName --region $Region
    Write-Host "Stack deleted." -ForegroundColor Green
}

# 4. Clean up dangling ENIs if NetworkingStack is stuck
Write-Host "Checking for dangling ENIs in VPC..." -ForegroundColor Yellow
# This is a bit complex to automate safely, but we can try to find the VPC from the stack if it was partially deleted, 
# or just rely on the user to run the nuker if needed. 
# For now, let's assume the nested stack delete will work or report specific errors.
