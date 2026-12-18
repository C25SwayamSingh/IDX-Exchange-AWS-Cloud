#!/bin/bash
# Week 7: this sets up the get_property route from PropertyLite as API Gateway -> Lambda -> DynamoDB (Lab 7.1).
# It also makes an SQS queue with a dead-letter queue (Lab 7.2).
# How to run it from the repo folder:  bash week-07/deploy.sh
set -e
export AWS_PAGER=""
REGION=us-east-2
ACCOUNT=941791593288
cd "$(dirname "$0")"

echo "== 1/5 DynamoDB table Properties"
if ! aws dynamodb describe-table --table-name Properties >/dev/null 2>&1; then
  aws dynamodb create-table --table-name Properties \
    --attribute-definitions AttributeName=L_ListingID,AttributeType=S \
    --key-schema AttributeName=L_ListingID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST >/dev/null
  aws dynamodb wait table-exists --table-name Properties
fi
aws dynamodb batch-write-item --request-items file://items.json >/dev/null
echo "loaded 3 listings"

echo "== 2/5 IAM role for the Lambda (read one table, write its own logs)"
if ! aws iam get-role --role-name get-property-role >/dev/null 2>&1; then
  aws iam create-role --role-name get-property-role --assume-role-policy-document file://lambda-trust.json >/dev/null
  aws iam attach-role-policy --role-name get-property-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
  aws iam put-role-policy --role-name get-property-role --policy-name read-properties-table --policy-document file://dynamodb-read-policy.json
  echo "waiting 15s for the new role to reach Lambda"; sleep 15
fi
ROLE_ARN=$(aws iam get-role --role-name get-property-role --query Role.Arn --output text)

echo "== 3/5 Lambda function get-property"
rm -f function.zip
zip -q function.zip lambda_function.py
if aws lambda get-function --function-name get-property >/dev/null 2>&1; then
  aws lambda update-function-code --function-name get-property --zip-file fileb://function.zip >/dev/null
else
  for i in 1 2 3 4 5; do
    if aws lambda create-function --function-name get-property --runtime python3.12 \
         --role "$ROLE_ARN" --handler lambda_function.lambda_handler \
         --zip-file fileb://function.zip --timeout 10 >/dev/null 2>&1; then
      break
    fi
    echo "role not ready yet, retrying in 10s ($i/5)"; sleep 10
  done
fi
aws lambda wait function-active-v2 --function-name get-property
LAMBDA_ARN=$(aws lambda get-function --function-name get-property --query Configuration.FunctionArn --output text)
echo "$LAMBDA_ARN"

echo "== 4/5 HTTP API: GET /properties/{id} -> get-property"
API_ID=$(aws apigatewayv2 get-apis --query "Items[?Name=='property-api-http'].ApiId | [0]" --output text)
if [ -z "$API_ID" ] || [ "$API_ID" = "None" ]; then
  API_ID=$(aws apigatewayv2 create-api --name property-api-http --protocol-type HTTP \
    --route-key 'GET /properties/{id}' --target "$LAMBDA_ARN" --query ApiId --output text)
  aws lambda add-permission --function-name get-property --statement-id apigw-invoke \
    --action lambda:InvokeFunction --principal apigateway.amazonaws.com \
    --source-arn "arn:aws:execute-api:$REGION:$ACCOUNT:$API_ID/*/*/properties/*" >/dev/null
fi
BASE="https://$API_ID.execute-api.$REGION.amazonaws.com"
echo "$BASE" > api-url.txt
sleep 5
echo "GET $BASE/properties/R100234"
curl -s "$BASE/properties/R100234"; echo
echo "GET $BASE/properties/NOPE (should be 404)"
curl -s -o /dev/null -w "%{http_code}\n" "$BASE/properties/NOPE"

echo "== 5/5 Lab 7.2: SQS queue with a dead-letter queue"
DLQ_URL=$(aws sqs create-queue --queue-name property-dlq --query QueueUrl --output text)
DLQ_ARN=$(aws sqs get-queue-attributes --queue-url "$DLQ_URL" --attribute-names QueueArn --query Attributes.QueueArn --output text)
cat > /tmp/property-queue-attrs.json << JSON
{"RedrivePolicy": "{\"deadLetterTargetArn\":\"$DLQ_ARN\",\"maxReceiveCount\":\"3\"}"}
JSON
Q_URL=$(aws sqs create-queue --queue-name property-queue --attributes file:///tmp/property-queue-attrs.json --query QueueUrl --output text)
aws sqs send-message --queue-url "$Q_URL" --message-body '{"PropertyId":"P1002"}' >/dev/null
echo "received from property-queue:"
aws sqs receive-message --queue-url "$Q_URL" --query 'Messages[0].Body' --output text

echo ""
echo "Done. API base URL saved in week-07/api-url.txt"
