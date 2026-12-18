# Week 12 Capstone: PropertyLite in Production

This folder brings the core pieces from Weeks 1 to 11 together into one production environment for PropertyLite, defined entirely in Terraform. One command builds it from nothing and one command tears it down.

**Recorded walkthrough:** my final presentation video for IDX Exchange, submitted Dec 17, 2026.

## Architecture

```mermaid
flowchart LR
    U[Users / curl] --> ALB
    subgraph VPC["VPC 10.2.0.0/16 · us-east-2"]
        subgraph PUB[Public subnets, 2 AZs]
            ALB[Application Load Balancer<br/>HTTP :80, health check /health]
            NAT[NAT gateway]
        end
        subgraph PRIV[Private subnets, 2 AZs]
            T1[Fargate task<br/>us-east-2a]
            T2[Fargate task<br/>us-east-2b]
        end
    end
    ALB --> T1
    ALB --> T2
    T1 -->|gateway endpoint| DDB[(DynamoDB<br/>propertylite-properties)]
    T2 -->|gateway endpoint| DDB
    T1 -.->|through NAT| AWS[ECR · Secrets Manager · CloudWatch Logs]
    T2 -.->|through NAT| AWS
    CW[CloudWatch dashboard + 3 alarms] --> SNS[SNS email]
```

A request hits the load balancer in the public subnets, which forwards it to one of two Fargate tasks in the private subnets, one per Availability Zone. Nothing on the internet can reach the tasks directly: their security group only accepts port 8080 from the load balancer's security group. The app reads DynamoDB through a free gateway endpoint, so that traffic never leaves AWS's network. The NAT gateway is outbound only, for pulling the image, fetching the secret and sending logs.

## How Weeks 1 to 11 map into the capstone

| Week | What I built then | In the capstone |
|---|---|---|
| 1 to 2 | Admin user, MFA, least-privilege IAM | Kept as a rule: each role gets only what it needs. The task role can run GetItem and Scan on one table, and the execution role can read one secret. |
| 3 | One EC2 server running the app | Replaced by Fargate tasks |
| 4 | DynamoDB table keyed by `L_ListingID` | Kept: same design, now created by Terraform and read by the app |
| 5 | VPC with public and private subnets, NAT gateway, bastion | Kept and rebuilt in Terraform. No bastion, because nothing here needs SSH. |
| 6 | Load balancer and an Auto Scaling group of EC2 servers | Load balancer kept, now in front of ECS. The ECS service replaces the Auto Scaling group by keeping 2 tasks running. |
| 7 | Lambda and API Gateway read path, SQS queue | Not carried over: the container serves the same reads |
| 8 | Terraform VPC module | Kept: the same module builds this network |
| 9 | Docker image, ECR, Fargate | Kept: same Dockerfile (now with gunicorn and boto3), with a new ECR repository and the service in private subnets |
| 10 | GitHub Actions with OIDC | The same build, push and rollout steps run from `deploy.sh`, because the workflow's AWS login fails on my account |
| 11 | CloudWatch dashboard and SNS alarm | Kept: rebuilt in Terraform for the production service, now with 3 alarms |

## The mandatory core

| Requirement | How it's met | Where |
|---|---|---|
| Network: the Week 5 VPC | 2 public + 2 private subnets across 2 AZs, Internet Gateway, NAT gateway, DynamoDB gateway endpoint | `network.tf` |
| Compute: Fargate behind an ALB | 2 tasks in private subnets, ALB in public subnets, Week 6's pattern pointed at ECS | `compute.tf` |
| Data: read the real data store | `load_properties()` reads a DynamoDB table (the Week 4 design, now created by Terraform) instead of the CSV. This is the one code change. | `data.tf`, `../propertylite/app.py` |
| Delivery: the Week 10 pipeline | The Week 10 workflow's AWS login still fails on my account, so `deploy.sh` runs the same build, push and rollout (see Delivery below) | `deploy.sh` |
| Observability: Week 11's dashboard and alarm | Dashboard `propertylite-prod` and 3 alarms, emailed through SNS | `monitoring.tf` |
| Everything in Terraform | Nothing is clicked into existence: `up.sh` builds it all, `down.sh` removes it all | every `.tf` file |

### The one code change
`load_properties()` in `propertylite/app.py` used to open the CSV file on every request. Now, when ECS sets `TABLE_NAME`, it scans the DynamoDB table instead (handling DynamoDB's paging), and a single listing uses `get_item`, a direct key lookup. On a laptop with no `TABLE_NAME` it still reads the CSV, so local development works the same as before. The table's rows are loaded by Terraform straight from `rets_property_sample.csv`, so both data sources always match.

## Depth item 1: Disaster-recovery drill (AZ failure)
`dr-drill.sh` simulates losing a whole Availability Zone: it stops every task running in us-east-2a, hits the load balancer about once a second the whole time, and records what a user would have seen and how long ECS took to restore full capacity. The measured numbers from each run are in [`results.md`](results.md).

**Runbook, measured for this setup:**
- **What happens:** the load balancer stops routing to the stopped task right away and sends every request to the task in us-east-2b. ECS sees the service is one task short and starts a replacement, which receives traffic once it passes two health checks.
- **RTO (time users were affected):** see `results.md`; the number of failed requests during the drill is the user-facing impact.
- **Capacity RTO (back to 2 healthy tasks):** see `results.md`.
- **RPO (data lost):** zero. Listings live in DynamoDB, which is replicated across AZs by AWS, and the tasks hold no data.
- **Alerting:** the `propertylite-capacity-degraded` alarm fires when fewer than 2 targets are healthy and emails me through SNS.
- **Honest gap:** there is a single NAT gateway, and it lives in us-east-2a. In a real outage of that zone, the surviving task keeps serving, but a replacement task couldn't pull its image or fetch its secret. The production fix is one NAT gateway per AZ (`one_nat_gateway_per_az = true`) or VPC interface endpoints for ECR, Secrets Manager and CloudWatch Logs. I kept one NAT to control cost.

## Depth item 2: Secrets management
The app has an admin endpoint, `/admin/config`, protected by an API key.
- Terraform generates a random 32-character key and stores it in Secrets Manager as `propertylite/api-key`.
- The task definition holds only the secret's ARN. ECS fetches the value when a task starts and passes it to the app as `API_KEY`, so the key is never in the code, the image or the task definition.
- The execution role can read that one secret and nothing else in Secrets Manager (`secretsmanager:GetSecretValue` on its ARN). The app's own task role can't read it.
- The app compares keys with `hmac.compare_digest`, the safe way to compare secrets.
- `secrets-demo.sh` proves it: no key gets a 401, a wrong key gets a 401, the real key fetched from Secrets Manager gets a 200, and the key is in neither the image's settings nor the app's code inside the image.
- **Rotation:** `terraform apply -replace=random_password.api_key` writes a new key to Secrets Manager, then `deploy.sh` starts new tasks that read it.
- Note: because Terraform generates the key, it also sits in `terraform.tfstate`. That file is git-ignored here; in production, state belongs in an encrypted S3 bucket with locking.

## Delivery
The GitHub Actions workflow from Week 10 is built to log in with OIDC (no AWS keys stored in GitHub), build the image, push it to ECR and redeploy the ECS service. On my account its OIDC login to AWS still fails after every setting checked out, most likely because of my organization's policies (debugged in `../week-10/README.md`), so `deploy.sh` runs the same build, push and rollout from my laptop. The workflow file now points at the capstone's ECR repo, cluster and service, and its run on Dec 17 failed at the same login step.

Each rollout is a rolling deployment with `minimum_healthy_percent = 100`: new tasks start next to the old ones, must pass `/health` before they get traffic, and only then do the old tasks drain. A deployment circuit breaker rolls back automatically if a new version never becomes healthy. `deploy.sh` hits the load balancer every 2 seconds during the rollout and logs how many requests failed.

## Observability
`monitoring.tf` creates:
- Dashboard `propertylite-prod`: ECS CPU and memory, healthy and unhealthy targets, request count and 5xx errors, and average and p95 response time.
- Alarms, each emailing through the SNS topic `propertylite-alerts`:
  - `propertylite-cpu-high`: average CPU above 70% for 2 minutes
  - `propertylite-capacity-degraded`: fewer than 2 healthy targets
  - `propertylite-5xx-errors`: more than 5 server errors in a minute

Screenshot: [`dashboard.png`](dashboard.png) shows the dashboard after my rehearsal. The jump to 4 healthy targets is the rehearsal deploy, when ECS ran the new copies next to the old ones before it stopped the old ones. The drill's half-minute dip to 1 healthy target did not register in the one-minute numbers, so the capacity alarm did not go off during the rehearsal.

To test the email path, I forced the alarm once with `aws cloudwatch set-alarm-state`. [`alarm-email.png`](alarm-email.png) is the ALARM email SNS sent. About a minute later the alarm checked the real numbers, saw 2 healthy targets, and sent the OK email in [`alarm-ok-email.png`](alarm-ok-email.png).

## Setup and teardown
Requirements: Terraform 1.5+, Docker Desktop running, and the AWS CLI configured for us-east-2.

```bash
bash capstone/up.sh          # build everything from nothing, push the image, smoke-test it
bash capstone/deploy.sh      # ship the current code with a zero-downtime rollout
bash capstone/dr-drill.sh    # depth item 1: simulate losing us-east-2a
bash capstone/secrets-demo.sh  # depth item 2: prove the key stays out of the code, the image and the task definition
bash capstone/down.sh        # tear everything down
```
After `up.sh`, confirm the SNS subscription email so the alarms can reach you.

## What each file does
- `versions.tf`: which Terraform and provider versions to use, the region, and tags added to everything.
- `variables.tf`: the few settings you might change: name prefix, region, alert email, task count.
- `network.tf`: the VPC, subnets, NAT gateway, DynamoDB endpoint, and the two security groups.
- `data.tf`: the DynamoDB table and its rows from the CSV, plus the API key in Secrets Manager.
- `compute.tf`: ECR, the load balancer, the two IAM roles, the ECS cluster, task definition and service.
- `monitoring.tf`: the SNS topic, the three alarms, and the dashboard.
- `outputs.tf`: the values the scripts read, like the load balancer URL.
- `results.md`: one line per real run of each script, with the measured numbers.

## Not done
- **SAA-C03 practice exams:** not taken yet, so there are no scores to log.
- **Week 4 Lab 4.2 (RDS):** not done. I used DynamoDB as the database throughout.
