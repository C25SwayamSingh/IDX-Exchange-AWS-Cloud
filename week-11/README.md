# Week 11: Observability, Well-Architected, and Cost

## Lab 11.1: dashboard and alarm (built from the CLI)
`setup.sh` creates everything with no console clicks:
- **Dashboard** `training-dashboard` (`dashboard.json`): average CPU and memory of the Week 9 Fargate service `property-api-service` in `training-cluster`, one-minute resolution.
- **SNS topic** `training-alerts` with an email subscription.
- **Alarm** `high-cpu-property-api`: fires when the service's average CPU stays above 70% for two consecutive one-minute periods, and notifies the SNS topic.

The service has no SSH access to run a CPU stress test, so I tested the notification path directly:
```bash
aws cloudwatch set-alarm-state --alarm-name high-cpu-property-api --state-value ALARM --state-reason "Manual test of the alarm email"
```
The alarm flipped to ALARM, the email arrived, and on the next evaluation it returned to OK because real CPU was low.

## Lab 11.2: cost review
My three biggest cost drivers this quarter, from the Billing console:
1. **NAT gateway (VPC).** The Week 5 NAT gateway stayed up for about three weeks. It bills by the hour whether or not anything uses it, which made it the single largest line.
2. **EC2 instances.** The Week 3 server and the Week 5 bastion and private instance kept running between sessions, and the Week 6 Auto Scaling group kept two instances up.
3. **Elastic Load Balancing.** The Week 6 ALB bills by the hour while it exists.

Month-to-date cost reached about $30 by Nov 17 with a forecast near $64, against about $9.50 for all of October. Every one of these was an idle resource I forgot to tear down, which is exactly what the zero-spend budget and the weekly teardown habit exist to prevent.

## Debug Lab 11.3
"No data available" on an ECS widget usually means the metric was never emitted, not that the widget is wrong. Check that the dimensions match the real cluster and service names exactly (case included), that the time range covers when the service existed, and that Container Insights is on if you need task-level metrics. Service-level CPU and memory for Fargate are published by default.

## Deliverable
`well-architected-review.md`: the current setup scored against the six pillars, one gap and one fix each.
