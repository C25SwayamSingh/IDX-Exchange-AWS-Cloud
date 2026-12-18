# IDX Exchange: AWS Cloud Engineering

Swayam Singh · IDX Exchange AWS Cloud Engineering internship, Fall 2026 · Team lead, AWS6

This repo follows one small app, **PropertyLite**, from my laptop to a production deployment on AWS, one layer per week. PropertyLite is a Flask API over real-estate listings with three main routes: `/health`, `/properties?city=`, and `/properties/<listing_id>`. The capstone adds one admin route, `/admin/config`, protected by a key in Secrets Manager. The app stays mostly the same all quarter, and each week adds infrastructure around it.

Everything runs in us-east-2 (Ohio), the only region my account's AWS Organization allows.

## Start here: the capstone
[`capstone/`](capstone/) is the final result: PropertyLite running on ECS Fargate in private subnets across two Availability Zones, behind an Application Load Balancer, reading DynamoDB, with its API key in Secrets Manager, a CloudWatch dashboard and alarms, and every piece defined in Terraform. One command builds it from nothing, and one command tears it down. Its README covers the architecture, the disaster-recovery drill, the secrets setup, and the measured results.

## Week by week

| Week | Topic | What I built | Folder |
|---|---|---|---|
| 1 | Account security | Admin IAM user for the CLI, MFA on root, a zero-spend budget alert | [`week-01`](week-01/) |
| 2 | Least privilege | A custom IAM policy limited to one S3 bucket, tested with an AccessDenied | [`week-02`](week-02/) |
| 3 | Compute | PropertyLite on EC2, installed by a user-data script; an EBS snapshot | [`week-03`](week-03/) |
| 4 | Storage | S3 lifecycle rule, DynamoDB table, a storage decision guide | [`week-04`](week-04/) |
| 5 | Networking | VPC with public and private subnets, NAT gateway, bastion host | [`week-05`](week-05/) |
| 6 | Scaling | Load balancer and Auto Scaling group that replaced a terminated instance; Debug Lab 6.3 | [`week-06`](week-06/) |
| 7 | Serverless | API Gateway → Lambda → DynamoDB read path, least-privilege role, SQS with a dead-letter queue | [`week-07`](week-07/) |
| 8 | Infrastructure as code | The Week 5 VPC rebuilt with Terraform, applied and destroyed | [`week-08`](week-08/) |
| 9 | Containers | Dockerfile, image in ECR, ECS Fargate service in Terraform | [`week-09`](week-09/) |
| 10 | CI/CD | GitHub Actions workflow with OIDC (no stored keys); its AWS login failed, so I deployed version 1.1 by hand; OIDC debug write-up | [`week-10`](week-10/), [`.github/workflows`](.github/workflows/) |
| 11 | Observability and cost | CloudWatch dashboard, SNS alarm email, Cost Explorer review, Well-Architected review | [`week-11`](week-11/) |
| 12 | Capstone | The core pieces above combined into one production environment in Terraform | [`capstone`](capstone/) |

The app itself lives in [`propertylite/`](propertylite/). It reads DynamoDB when it runs on AWS and the sample CSV when it runs locally.

## Run PropertyLite locally
```bash
cd propertylite
pip install -r requirements.txt
python3 app.py
curl localhost:8080/health
```

## Cleanup
`bash teardown-all.sh` tears down the capstone and removes every leftover from earlier weeks that can still bill, then prints anything still running. It leaves things that don't bill by the hour: IAM users and roles, the Week 5 VPC itself (its NAT gateway and instances are gone), and the Week 4 S3 bucket if it still exists.

## Being upfront about gaps
- **Week 4, Lab 4.2 (RDS):** not done. I used DynamoDB as the database throughout.
- **Week 10 pipeline:** the workflow is built, but its OIDC login to AWS still fails on my account after every setting checked out. My organization's policies are the most likely cause. I deploy with `capstone/deploy.sh`, which runs the same build, push and rollout. Details are in `week-10/README.md`.
- **Billing screenshot in every week's folder:** only Week 1 has one. Week 11 has a Cost Explorer screenshot.
- **SAA-C03 practice exams:** not taken yet.

## Things this repo never contains
No access keys, no `.pem` key files, no Terraform state, and no raw `rets_property` data. Each Terraform folder has a `.gitignore` for its state files.

I used AI tools to help write scripts and documentation, then ran, tested and debugged everything in my own AWS account.
