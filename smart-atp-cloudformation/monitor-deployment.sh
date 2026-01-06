#!/bin/bash

# Smart ATP - Monitor Stack Deployment
# Usage: ./monitor-deployment.sh <stack-name>

STACK_NAME=${1:-smart-atp-ruhof-networking}

echo "========================================="
echo "Monitoring CloudFormation Stack"
echo "Stack: $STACK_NAME"
echo "========================================="

# Check if stack exists
STACK_STATUS=$(aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --query "Stacks[0].StackStatus" \
  --output text 2>/dev/null)

if [ -z "$STACK_STATUS" ] || [ "$STACK_STATUS" == "None" ]; then
    echo "❌ Stack not found: $STACK_NAME"
    exit 1
fi

echo "Current Status: $STACK_STATUS"
echo ""

# Show recent events
echo "Recent Events:"
echo "========================================="
aws cloudformation describe-stack-events \
  --stack-name "$STACK_NAME" \
  --max-items 10 \
  --query "StackEvents[].[Timestamp,ResourceStatus,ResourceType,LogicalResourceId]" \
  --output table

echo ""
echo "========================================="

# Check if stack is still in progress
if [[ "$STACK_STATUS" == *"IN_PROGRESS"* ]]; then
    echo "⏳ Stack is still being created..."
    echo ""
    echo "To wait for completion, run:"
    echo "  aws cloudformation wait stack-create-complete --stack-name $STACK_NAME"
    echo ""
    echo "To monitor in real-time, run:"
    echo "  watch -n 5 'aws cloudformation describe-stack-events --stack-name $STACK_NAME --max-items 5'"
elif [[ "$STACK_STATUS" == "CREATE_COMPLETE" ]]; then
    echo "✅ Stack creation completed successfully!"
    echo ""
    echo "Run validation script to verify resources:"
    echo "  bash check-module-deployment.sh"
elif [[ "$STACK_STATUS" == *"FAILED"* ]] || [[ "$STACK_STATUS" == *"ROLLBACK"* ]]; then
    echo "❌ Stack creation failed!"
    echo ""
    echo "Check failed resources:"
    aws cloudformation describe-stack-events \
      --stack-name "$STACK_NAME" \
      --query "StackEvents[?ResourceStatus=='CREATE_FAILED'].[ResourceType,LogicalResourceId,ResourceStatusReason]" \
      --output table
fi

echo "========================================="
