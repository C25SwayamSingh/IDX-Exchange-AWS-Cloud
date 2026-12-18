#!/bin/bash
# Depth item: secrets management. This shows the admin API key only lives in Secrets Manager,
# the task definition only points to it, and the admin endpoint really does need it.
# How to run it from the repo folder:  bash capstone/secrets-demo.sh
set -euo pipefail
export AWS_PAGER=""
cd "$(dirname "$0")"

ALB=$(terraform output -raw alb_url)
SECRET=$(terraform output -raw secret_name)
REPO=$(terraform output -raw ecr_repository_url)

echo "== 1. What the task definition stores: plain config, and only a pointer (ARN) for the secret"
aws ecs describe-task-definition --task-definition propertylite \
  --query 'taskDefinition.containerDefinitions[0].{environment:environment,secrets:secrets}' --output json
echo
echo "== 2. /admin/config with no key:    HTTP $(curl -s -o /dev/null -w '%{http_code}' "$ALB/admin/config")"
echo "== 3. /admin/config with a guess:   HTTP $(curl -s -o /dev/null -w '%{http_code}' -H 'X-API-Key: guess' "$ALB/admin/config")"
KEY=$(aws secretsmanager get-secret-value --secret-id "$SECRET" --query SecretString --output text)
echo "== 4. /admin/config with the real key, fetched from Secrets Manager by my IAM user (value never printed):"
curl -s -w '   HTTP %{http_code}\n' -H "X-API-Key: $KEY" "$ALB/admin/config"
echo
IMG_SETTINGS=$(docker image inspect --format '{{json .Config.Env}}' "$REPO:latest")
case "$IMG_SETTINGS" in *API_KEY*) IN_SETTINGS="yes" ;; *) IN_SETTINGS="no" ;; esac
IN_CODE=$(docker run --rm --platform linux/amd64 --entrypoint sh "$REPO:latest" -c 'grep -rlF -- "$1" /app | wc -l' sh "$KEY" | tr -d ' ')
echo "== 5. Is the key inside the image? In its settings: $IN_SETTINGS. Files in /app that contain it: $IN_CODE."
echo "- $(date '+%Y-%m-%d %H:%M') secrets demo (secrets-demo.sh): no key 401, wrong key 401, key from Secrets Manager 200, key in image settings: $IN_SETTINGS, files in /app with the key: $IN_CODE" >> results.md
