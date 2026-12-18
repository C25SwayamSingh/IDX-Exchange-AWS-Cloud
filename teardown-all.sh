#!/bin/bash
# Final cleanup: removes every leftover from the labs that can still bill. Safe to run more than once:
# anything that's already gone is skipped.
# How to run it from the repo folder:  bash teardown-all.sh
export AWS_PAGER=""
cd "$(dirname "$0")"
run() { echo "+ $*"; if "$@" >/dev/null 2>&1; then echo "  done"; else echo "  skipped (already gone)"; fi; }

echo "== Week 12 capstone"
if [ -d capstone/.terraform ]; then bash capstone/down.sh; else echo "  skipped (never built)"; fi

echo "== Week 11 resources made from the CLI"
run aws cloudwatch delete-dashboards --dashboard-names training-dashboard
run aws cloudwatch delete-alarms --alarm-names high-cpu-property-api
TOPIC=$(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':training-alerts')].TopicArn | [0]" --output text 2>/dev/null)
if [ -n "$TOPIC" ] && [ "$TOPIC" != "None" ]; then run aws sns delete-topic --topic-arn "$TOPIC"; fi

echo "== Week 7 serverless"
API_ID=$(aws apigatewayv2 get-apis --query "Items[?Name=='property-api-http'].ApiId | [0]" --output text 2>/dev/null)
if [ -n "$API_ID" ] && [ "$API_ID" != "None" ]; then run aws apigatewayv2 delete-api --api-id "$API_ID"; fi
run aws lambda delete-function --function-name get-property
run aws logs delete-log-group --log-group-name /aws/lambda/get-property
run aws iam delete-role-policy --role-name get-property-role --policy-name read-properties-table
run aws iam detach-role-policy --role-name get-property-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
run aws iam delete-role --role-name get-property-role
for Q in property-queue property-dlq; do
  URL=$(aws sqs get-queue-url --queue-name "$Q" --query QueueUrl --output text 2>/dev/null)
  if [ -n "$URL" ]; then run aws sqs delete-queue --queue-url "$URL"; fi
done
run aws dynamodb delete-table --table-name Properties

echo "== Week 9 image repository"
run aws ecr delete-repository --repository-name property-api --force

echo "== Week 6 leftovers (the Auto Scaling group and load balancer were already deleted)"
TG=$(aws elbv2 describe-target-groups --names property-api-tg --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null)
if [ -n "$TG" ] && [ "$TG" != "None" ]; then run aws elbv2 delete-target-group --target-group-arn "$TG"; fi
run aws ec2 delete-launch-template --launch-template-name property-api-template

echo "== Elastic IPs that aren't attached to anything (each one bills by the hour)"
for A in $(aws ec2 describe-addresses --query 'Addresses[?AssociationId==null].AllocationId' --output text 2>/dev/null); do
  run aws ec2 release-address --allocation-id "$A"
done

echo
echo "== Anything still running that bills by the hour? Each line below should be empty."
echo "EC2 instances:  $(aws ec2 describe-instances --filters Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text)"
echo "NAT gateways:   $(aws ec2 describe-nat-gateways --filter Name=state,Values=pending,available --query 'NatGateways[].NatGatewayId' --output text)"
echo "Load balancers: $(aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName' --output text)"
echo "ECS clusters:   $(aws ecs list-clusters --query 'clusterArns' --output text)"
echo "Elastic IPs:    $(aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text)"
