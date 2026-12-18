#!/bin/bash
# This does a full deploy. It builds the current code, pushes it to ECR, and moves both tasks over to it
# without any downtime. It checks the load balancer every 2 seconds while that happens to prove nothing broke.
# These are the same steps as my GitHub Actions workflow, just run from my laptop (week-10/README.md explains why).
# How to run it from the repo folder:  bash capstone/deploy.sh
set -euo pipefail
export AWS_PAGER=""
cd "$(dirname "$0")"
REGION=us-east-2

docker info >/dev/null 2>&1 || { echo "Docker isn't running. Run: open -a Docker   wait 30 seconds, then run this again."; exit 1; }

CLUSTER=$(terraform output -raw cluster_name)
SERVICE=$(terraform output -raw service_name)
ALB=$(terraform output -raw alb_url)
REPO=$(terraform output -raw ecr_repository_url)
REGISTRY=${REPO%%/*}
VERSION=$(grep -E '^VERSION = ' ../propertylite/app.py | cut -d'"' -f2)

echo "== Live right now: $(curl -s "$ALB/health")"
echo "== Building and pushing v$VERSION"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY" >/dev/null
docker build --platform linux/amd64 -q -t "$REPO:latest" -t "$REPO:v$VERSION" ../propertylite >/dev/null
docker push -q "$REPO:latest"
docker push -q "$REPO:v$VERSION"

START=$(date +%s)
DEPLOY_ID=$(aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --force-new-deployment --query "service.deployments[?status=='PRIMARY'].id | [0]" --output text)
echo "== Rolling out. Hitting the load balancer every 2 seconds:"
REQ=0; FAIL=0; STATE=""; OLD=0; NEW=0
while true; do
  OUT=$(curl -s -m 3 -w ' %{http_code}' "$ALB/health" || true)
  CODE=${OUT##* }; BODY=${OUT% *}; BODY=${BODY//$'\n'/}
  REQ=$((REQ + 1)); [ "$CODE" = "200" ] || FAIL=$((FAIL + 1))
  if [ "$CODE" = "200" ]; then
    case "$BODY" in *"\"version\":\"$VERSION\""*) NEW=$((NEW + 1)) ;; *) OLD=$((OLD + 1)) ;; esac
  fi
  STATE=$(aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" --query "services[0].deployments[?id=='$DEPLOY_ID'].rolloutState | [0]" --output text)
  echo "t+$(( $(date +%s) - START ))s  HTTP $CODE  $BODY  rollout=$STATE"
  [ "$STATE" = "COMPLETED" ] && break
  if [ "$STATE" = "FAILED" ]; then echo "Deployment FAILED: the circuit breaker is rolling back to the last good version."; break; fi
  [ $(( $(date +%s) - START )) -ge 900 ] && { echo "Still rolling out after 15 minutes; stopping the watch."; break; }
  sleep 2
done

ELAPSED=$(( $(date +%s) - START ))
echo
echo "== After the rollout:"
for i in 1 2 3 4; do printf '%s\n' "$(curl -s "$ALB/health")"; done
echo
echo "Rollout took $ELAPSED s. Requests during the rollout: $REQ, failed: $FAIL"
echo "Answered by the old version: $OLD   Answered by v$VERSION: $NEW"
echo "- $(date '+%Y-%m-%d %H:%M') deploy of v$VERSION (deploy.sh): rollout $STATE in $ELAPSED s, $REQ requests during rollout, $FAIL failed" >> results.md
