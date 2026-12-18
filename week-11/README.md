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
Cost Explorer, last 7 days (Dec 11 to 17), daily, grouped by service, with credits excluded (`cost-explorer.png`). With credits included, every day shows $0.00, because my credits cover the bill. Excluding them shows what the usage actually cost: $13.61 for the week, about $1.94 a day.

My top 3 cost drivers:
1. **VPC, about $0.72 a day.** This line is AWS's charge for public IPv4 addresses, $0.005 an hour for each one. Every public address on something I left running counted: the Week 6 load balancer, its two instances, and the Week 9 Fargate task.
2. **Elastic Load Balancing, about $0.54 a day.** The Week 6 load balancer bills by the hour whether or not anyone uses it.
3. **EC2 instances, about $0.50 a day.** The Week 6 Auto Scaling group kept two instances running around the clock.

Next was ECS at about $0.30 a day for the Week 9 Fargate task. All four were lab resources I left running after the labs were finished. On Dec 17 I deleted the Week 6 load balancer and Auto Scaling group, and you can see the load balancer and EC2 colors drop off the Dec 17 bar.

This is the same mistake I made in November, when the Week 5 NAT gateway stayed up for about three weeks and November's bill came to $53.66. The fix is the weekly habit the handbook asks for: tear everything down at the end of each session and check the billing page before closing the laptop. The capstone makes that one command (`bash capstone/down.sh`).

I didn't run the Trusted Advisor low-utilization check. The instances it would have flagged were the ones I deleted the same day.

## Debug Lab 11.3
"No data available" on an ECS widget usually means the metric was never emitted, not that the widget is wrong. Check that the dimensions match the real cluster and service names exactly (case included), that the time range covers when the service existed, and that Container Insights is on if you need task-level metrics. Service-level CPU and memory for Fargate are published by default.

## Deliverable
`well-architected-review.md`: the current setup scored against the six pillars, one gap and one fix each.
