# Week 9: Containers and Orchestration

## What this does
Packages the Week 0 PropertyLite app into a Docker image, pushes it to ECR, and runs it on ECS Fargate through Terraform. No server to patch or manage: AWS runs the container.

## Changes from the handbook
- Region is us-east-2, the only region my account allows.
- The ECS service runs in the default VPC's public subnets with `assign_public_ip = true`, instead of a Terraform-built VPC with a NAT gateway. Same result for a single public task, and no hourly NAT charge.
- Added a CloudWatch log group so the container's output is visible (the Debug Lab 9.2 first step).

## Files
- `../propertylite/Dockerfile`: the image. `python:3.12-slim`, installs the packages in `requirements.txt`, copies `app.py` and the sample CSV, exposes 8080. (In Week 9 it ran the app with `python3 app.py`; the capstone later added boto3 and gunicorn.)
- `main.tf`: ECR is created with the CLI (see below); Terraform manages the cluster, execution role, task definition, security group, log group, and service.
- `task-definition.json`: exported from AWS after apply.

## Commands
```bash
# 1. Build and push the image
cd propertylite
aws ecr create-repository --repository-name property-api
aws ecr get-login-password | docker login --username AWS --password-stdin 941791593288.dkr.ecr.us-east-2.amazonaws.com
docker build --platform linux/amd64 -t property-api .
docker tag property-api:latest 941791593288.dkr.ecr.us-east-2.amazonaws.com/property-api:latest
docker push 941791593288.dkr.ecr.us-east-2.amazonaws.com/property-api:latest

# 2. Deploy with Terraform
cd ../week-09
terraform init
terraform plan
terraform apply

# 3. Verify
aws ecs describe-services --cluster training-cluster --services property-api-service --query "services[0].runningCount"
TASK_ARN=$(aws ecs list-tasks --cluster training-cluster --query "taskArns[0]" --output text)
ENI_ID=$(aws ecs describe-tasks --cluster training-cluster --tasks $TASK_ARN --query "tasks[0].attachments[0].details[?name=='networkInterfaceId'].value" --output text)
PUBLIC_IP=$(aws ec2 describe-network-interfaces --network-interface-ids $ENI_ID --query "NetworkInterfaces[0].Association.PublicIp" --output text)
curl http://$PUBLIC_IP:8080/health
```

`--platform linux/amd64` matters on an Apple Silicon Mac: without it Docker builds an ARM image and the Fargate task exits immediately.

## Cleanup
```bash
terraform destroy
aws ecr delete-repository --repository-name property-api --force
```
