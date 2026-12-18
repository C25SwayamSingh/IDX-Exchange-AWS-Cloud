#!/bin/bash
# Week 11, Lab 11.1: this makes a CloudWatch dashboard, an SNS topic for email alerts, and a CPU alarm
# for my Fargate service.
# How to run it from the repo folder:  bash week-11/setup.sh you@example.com
set -e
export AWS_PAGER=""
EMAIL="$1"
if [ -z "$EMAIL" ]; then echo "Usage: bash week-11/setup.sh you@example.com"; exit 1; fi
cd "$(dirname "$0")"

echo "== Dashboard"
aws cloudwatch put-dashboard --dashboard-name training-dashboard --dashboard-body file://dashboard.json --output text

echo "== SNS topic and email subscription"
TOPIC_ARN=$(aws sns create-topic --name training-alerts --query TopicArn --output text)
echo "$TOPIC_ARN"
aws sns subscribe --topic-arn "$TOPIC_ARN" --protocol email --notification-endpoint "$EMAIL" --output text

echo "== Alarm: average ECS CPU above 70% for 2 minutes"
aws cloudwatch put-metric-alarm \
  --alarm-name high-cpu-property-api \
  --namespace AWS/ECS \
  --metric-name CPUUtilization \
  --dimensions Name=ServiceName,Value=property-api-service Name=ClusterName,Value=training-cluster \
  --statistic Average --period 60 --evaluation-periods 2 --threshold 70 \
  --comparison-operator GreaterThanThreshold \
  --alarm-actions "$TOPIC_ARN"
aws cloudwatch describe-alarms --alarm-names high-cpu-property-api --query 'MetricAlarms[0].[AlarmName,StateValue]' --output text

echo ""
echo "Dashboard: https://us-east-2.console.aws.amazon.com/cloudwatch/home?region=us-east-2#dashboards/dashboard/training-dashboard"
echo "Now open your email and click 'Confirm subscription' from AWS Notifications."
