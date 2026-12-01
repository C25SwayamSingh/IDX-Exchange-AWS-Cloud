# Week 6 Status (updated Dec 1, 2026)

## Lab 6.1: Auto Scaling group behind an Application Load Balancer (done)
All in us-east-2, using the default VPC. The Week 5 training-vpc and its NAT gateway were torn down, so this lab uses the default VPC's public subnets, which avoids the NAT gateway's hourly cost.

- **Launch template** `property-api-template`: Amazon Linux 2023, t3.micro, the Week 3 `bootstrap.sh` as user data, security group `property-api-sg` (TCP 8080).
- **Target group** `property-api-tg`: instance targets, HTTP 8080, health check path `/health`.
- **Application Load Balancer** `property-api-alb`: internet-facing across us-east-2a and 2b, listener HTTP:80 forwarding to the target group.
- **Auto Scaling group** `property-api-asg`: desired 2, min 1, max 4, ELB health checks on, target-tracking policy on average CPU at 50%.
- `property-api-sg` allows TCP 8080 from `alb-sg`, so the load balancer can reach the instances.

**Verified:** `curl http://property-api-alb-565284292.us-east-2.elb.amazonaws.com/health` returned `{"status":"ok"}`. Both targets reported healthy.

## Debug Lab 6.3, as it happened to me
The curl hung even though both targets were healthy. The target group was fine; the problem was the ALB's own security group (`alb-sg`), which had been created with no inbound rules, so nothing could reach the load balancer on port 80. Adding one inbound rule (TCP 80 from 0.0.0.0/0) fixed it instantly. Lesson: "internet-facing" only means the ALB has a public address. It still needs an explicit inbound rule like any other network peer.

## Lab 6.2: self-healing test
Terminated one of the two ASG instances by hand. The ASG detected the missing capacity and launched a replacement within about two minutes, keeping desired capacity at 2. Screenshot in this folder.

## Cleanup
Delete the ASG (which terminates its instances), then the ALB, then the target group, then the launch template:
```bash
aws autoscaling delete-auto-scaling-group --auto-scaling-group-name property-api-asg --force-delete
aws elbv2 delete-load-balancer --load-balancer-arn $(aws elbv2 describe-load-balancers --names property-api-alb --query 'LoadBalancers[0].LoadBalancerArn' --output text)
aws elbv2 delete-target-group --target-group-arn $(aws elbv2 describe-target-groups --names property-api-tg --query 'TargetGroups[0].TargetGroupArn' --output text)
aws ec2 delete-launch-template --launch-template-name property-api-template
```
