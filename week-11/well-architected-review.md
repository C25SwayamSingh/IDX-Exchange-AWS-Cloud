# Well-Architected Review: PropertyLite as it stands (Week 11)

What is being reviewed: PropertyLite running as one ECS Fargate task (Week 9), with a GitHub Actions pipeline using OIDC (Week 10) that is built but can't log in to AWS on my account, watched by a CloudWatch dashboard and CPU alarm (Week 11). The Week 6 ALB and Auto Scaling group and the Week 7 serverless read path exist as separate experiments, not yet merged into one environment.

## 1. Operational Excellence (running it day to day)
**Gap:** The infrastructure is split. The ECS service is in Terraform, but the Week 6 load balancer and Auto Scaling group were clicked together in the console, and the pipeline role was created by hand. Nobody could rebuild the whole thing from the repo alone. The first pipeline run also failed and nothing told me for two weeks.
**Fix:** Move every resource into one Terraform configuration so `terraform apply` rebuilds everything, and turn on failure notifications for the deploy workflow so a red run is seen the same day.

## 2. Security (who and what can get in)
**Gap:** The Fargate task has a public IP and accepts port 8080 from anywhere on the internet. There is no load balancer or HTTPS in front of it. The deploy role also uses two broad AWS-managed policies.
**Fix:** Put the task in private subnets behind the ALB, allow 8080 only from the ALB's security group, and add HTTPS with an ACM certificate. Replace the managed policies on the deploy role with a custom policy that can push to the one ECR repository and update the one ECS service.

## 3. Reliability (staying up when something breaks)
**Gap:** The service runs one task. If it dies, the app is down until ECS starts a replacement, and the replacement gets a new public IP, so anyone using the old address breaks.
**Fix:** Run two tasks across two Availability Zones behind the ALB, so there is always a healthy copy and one stable DNS name. Week 6 already proved this pattern: I terminated an instance and the Auto Scaling group replaced it within about two minutes.

## 4. Performance Efficiency (using resources well as load grows)
**Gap:** `load_properties()` reads the whole CSV file from disk on every request. That is fine for three sample rows and gets slower as a real listing table grows.
**Fix:** Serve reads from a real data store with key lookups. The Week 7 Lambda already does this: one DynamoDB `GetItem` by `L_ListingID` instead of scanning a file.

## 5. Cost Optimization (not paying for what isn't used)
**Gap:** This was my biggest real failure. I left a NAT gateway up for about three weeks and EC2 instances and a load balancer running between sessions. Month-to-date cost hit about $30 by Nov 17, when the labs themselves should cost pennies.
**Fix:** Tear everything down at the end of every session and check the billing page before closing the laptop. Keep the zero-spend budget, add a cost anomaly monitor, and use the default VPC's public subnets for labs that do not need private networking, which avoids the NAT gateway entirely.

## 6. Sustainability (not wasting energy)
**Gap:** Resources sat idle around the clock for labs that are used about an hour a week.
**Fix:** Destroy or scale to zero between sessions, keep the Fargate task at its small size (0.25 vCPU, 0.5 GB), and build the image for ARM so Fargate can run it on Graviton, which does the same work with less energy.
