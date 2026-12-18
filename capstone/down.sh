#!/bin/bash
# This deletes the whole production setup with one command and times how long it takes.
# How to run it from the repo folder:  bash capstone/down.sh
set -euo pipefail
export AWS_PAGER=""
cd "$(dirname "$0")"
START=$(date +%s)
terraform destroy -auto-approve -input=false | grep --line-buffered -E "Destruction complete|Destroy complete"
ELAPSED=$(( $(date +%s) - START ))
echo "Torn down in $((ELAPSED / 60)) min $((ELAPSED % 60)) s"
echo "- $(date '+%Y-%m-%d %H:%M') teardown (down.sh): $((ELAPSED / 60)) min $((ELAPSED % 60)) s" >> results.md
