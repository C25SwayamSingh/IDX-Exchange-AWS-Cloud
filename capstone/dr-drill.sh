#!/bin/bash
# Depth item: disaster-recovery drill. I pretend one Availability Zone went down by stopping every task in it.
# The whole time, it checks the load balancer about once a second and keeps track of what a user would have seen.
# How to run it from the repo folder:  bash capstone/dr-drill.sh            (uses us-east-2a by default)
#                                       bash capstone/dr-drill.sh us-east-2b
set -euo pipefail
export AWS_PAGER=""
cd "$(dirname "$0")"
AZ=${1:-us-east-2a}

CLUSTER=$(terraform output -raw cluster_name)
SERVICE=$(terraform output -raw service_name)
TG=$(terraform output -raw target_group_arn)
ALB=$(terraform output -raw alb_url)
DESIRED=$(aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" --query 'services[0].desiredCount' --output text)

healthy() {
  aws elbv2 describe-target-health --target-group-arn "$TG" \
    --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" --output text
}
show_tasks() {
  local arns
  arns=$(aws ecs list-tasks --cluster "$CLUSTER" --service-name "$SERVICE" --desired-status RUNNING --query 'taskArns' --output text)
  aws ecs describe-tasks --cluster "$CLUSTER" --tasks $arns --query 'tasks[].[availabilityZone,lastStatus,startedAt]' --output text
}

echo "== Before: running tasks by Availability Zone"
show_tasks
echo "Healthy targets behind the load balancer: $(healthy) of $DESIRED"

ARNS=$(aws ecs list-tasks --cluster "$CLUSTER" --service-name "$SERVICE" --desired-status RUNNING --query 'taskArns' --output text)
VICTIMS=$(aws ecs describe-tasks --cluster "$CLUSTER" --tasks $ARNS --query "tasks[?availabilityZone=='$AZ'].taskArn" --output text)
if [ -z "$VICTIMS" ] || [ "$VICTIMS" = "None" ]; then echo "No running task in $AZ. Try: bash capstone/dr-drill.sh us-east-2b"; exit 1; fi

START=$(date +%s)
echo
echo "== $(date +%H:%M:%S) Simulating the loss of $AZ: stopping every task running there"
for t in $VICTIMS; do
  aws ecs stop-task --cluster "$CLUSTER" --task "$t" --reason "DR drill: simulated loss of $AZ" --query 'task.desiredStatus' --output text >/dev/null
done

REQ=0; FAIL=0; LOW_AT=""; BACK_AT=""; FROM_LOST=0; FROM_OTHER=0
while true; do
  NOW=$(( $(date +%s) - START ))
  OUT=$(curl -s -m 3 -w ' %{http_code}' "$ALB/health" || true)
  CODE=${OUT##* }; BODY=${OUT% *}; BODY=${BODY//$'\n'/}
  REQ=$((REQ + 1)); [ "$CODE" = "200" ] || FAIL=$((FAIL + 1))
  case "$BODY" in *"\"az\":\"$AZ\""*) FROM_LOST=$((FROM_LOST + 1)) ;; *"\"az\":"*) FROM_OTHER=$((FROM_OTHER + 1)) ;; esac
  H=$(healthy)
  if [ -z "$LOW_AT" ] && [ "$H" -lt "$DESIRED" ]; then LOW_AT=$NOW; fi
  echo "t+${NOW}s  HTTP $CODE  healthy=$H/$DESIRED  $BODY"
  if [ -n "$LOW_AT" ] && [ "$H" -ge "$DESIRED" ] && [ "$NOW" -ge 20 ]; then BACK_AT=$NOW; break; fi
  if [ "$NOW" -ge 600 ]; then echo "Not back to full capacity after 10 minutes; stopping the watch."; BACK_AT="more than 600"; break; fi
  sleep 1
done

echo
echo "== After: running tasks by Availability Zone"
show_tasks
echo
echo "Requests sent during the drill: $REQ   Failed: $FAIL"
echo "Answered from the other zone: $FROM_OTHER   Answered from $AZ (the stopped task before it drained, or its replacement): $FROM_LOST"
echo "Full capacity ($DESIRED healthy tasks) restored after ${BACK_AT} s"
echo "- $(date '+%Y-%m-%d %H:%M') DR drill (dr-drill.sh): lost $AZ; $REQ requests during the drill, $FAIL failed; back to $DESIRED healthy tasks after ${BACK_AT} s" >> results.md
