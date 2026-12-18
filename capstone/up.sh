#!/bin/bash
# This builds the whole production setup from nothing, then tests it through the load balancer.
# How to run it from the repo folder:  bash capstone/up.sh
set -euo pipefail
export AWS_PAGER=""
cd "$(dirname "$0")"
REGION=us-east-2
START=$(date +%s)
step() { echo; echo "== [$(( $(date +%s) - START ))s] $*"; }

docker info >/dev/null 2>&1 || { echo "Docker isn't running. Run: open -a Docker   wait 30 seconds, then run this again."; exit 1; }

step "1/5 terraform init and validate"
terraform init -input=false >/dev/null
terraform validate

step "2/5 Create the ECR repository first, so the image has somewhere to go"
terraform apply -auto-approve -input=false -target=aws_ecr_repository.app | grep --line-buffered -E "Creation complete|Apply complete"
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT.dkr.ecr.$REGION.amazonaws.com"
REPO="$REGISTRY/propertylite"
VERSION=$(grep -E '^VERSION = ' ../propertylite/app.py | cut -d'"' -f2)

step "3/5 Build and push PropertyLite v$VERSION"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY" >/dev/null
docker build --platform linux/amd64 -q -t "$REPO:latest" -t "$REPO:v$VERSION" ../propertylite >/dev/null
docker push -q "$REPO:latest"
docker push -q "$REPO:v$VERSION"

step "4/5 terraform apply: VPC, NAT, load balancer, ECS, DynamoDB, Secrets Manager, dashboard, alarms"
terraform apply -auto-approve -input=false | grep --line-buffered -E "Creation complete|Modifications complete|Apply complete"

step "5/5 Wait for both tasks to pass health checks, then test through the load balancer"
CLUSTER=$(terraform output -raw cluster_name)
SERVICE=$(terraform output -raw service_name)
ALB=$(terraform output -raw alb_url)
aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
for i in $(seq 1 30); do curl -sf "$ALB/health" >/dev/null && break; sleep 5; done
echo "GET /health";                     curl -s "$ALB/health"; echo
echo "GET /properties/R100234";         curl -s "$ALB/properties/R100234"; echo
echo "GET /properties?city=Sacramento"; curl -s "$ALB/properties?city=Sacramento"; echo

ELAPSED=$(( $(date +%s) - START ))
echo
echo "Built from nothing in $((ELAPSED / 60)) min $((ELAPSED % 60)) s"
echo "App:       $ALB"
echo "Dashboard: $(terraform output -raw dashboard_url)"
echo "- $(date '+%Y-%m-%d %H:%M') build from scratch (up.sh): $((ELAPSED / 60)) min $((ELAPSED % 60)) s, v$VERSION live at $ALB" >> results.md
echo
echo "Check your email for 'AWS Notification - Subscription Confirmation' and click Confirm subscription."
