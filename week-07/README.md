# Week 7: Serverless and Event-Driven

## What this does
Takes the exact `get_property` lookup from `propertylite/app.py` and re-hosts it serverless. Instead of an always-on server reading a CSV, an HTTP request wakes a Lambda function that reads one item from DynamoDB, then goes back to costing nothing.

## Request path
```
curl GET /properties/R100234
        |
        v
API Gateway (HTTP API, route GET /properties/{id})
        |  passes {id} in event["pathParameters"]
        v
Lambda get-property (Python 3.12)
        |  table.get_item(Key={"L_ListingID": id})
        v
DynamoDB table Properties (partition key L_ListingID)
        |
        v
same JSON shape PropertyLite returns on EC2 and Fargate
```

## Least privilege
The Lambda's role can do exactly two things: write its own logs (`AWSLambdaBasicExecutionRole`) and call `dynamodb:GetItem` on one table, `arn:aws:dynamodb:us-east-2:941791593288:table/Properties` (`dynamodb-read-policy.json`). It cannot scan the table, write to it, or touch any other table in the account. This is the same idea as the Week 2 S3 policy: grant the one action on the one resource the job needs.

## Changes from the handbook
- Region is us-east-2, the only region my account's organization allows.
- The handbook says to reload rows from a cleaned rets_property table. I loaded the three sample listings from `propertylite/rets_property_sample.csv` instead (`items.json`).
- The handbook's handler calls `json.dumps` on the DynamoDB item directly. DynamoDB returns numbers as Python `Decimal`, which `json.dumps` cannot serialize, so that version returns a 500 as soon as an item has a number field. I store every field as a string (matching what PropertyLite returns from the CSV) and also pass `default=str`, so it can never fail that way.
- The handler returns a 404 for a missing listing, matching `app.py`, instead of a 200 with an empty body.

## Files
- `lambda_function.py`: the handler.
- `items.json`: the three sample listings loaded into DynamoDB.
- `lambda-trust.json`, `dynamodb-read-policy.json`: the role's trust and permission policies.
- `deploy.sh`: builds the whole thing from the CLI and runs the tests.

## curl collection
```bash
BASE=$(cat week-07/api-url.txt)
curl $BASE/properties/R100234   # Sacramento listing, 200
curl $BASE/properties/R100235   # Fresno listing, 200
curl -i $BASE/properties/NOPE   # 404 {"error": "not found"}
```

## Lab 7.2: SQS with a dead-letter queue
`property-queue` sends any message that fails processing 3 times to `property-dlq`, so one bad message cannot block the queue forever or get lost. `deploy.sh` sends `{"PropertyId":"P1002"}` and reads it back.

## Debug Lab 7.3, in my own words
If the API returns `{"message":"Internal Server Error"}`, the answer is in CloudWatch Logs, not the response. Lambda → Monitor → View CloudWatch logs shows the real stack trace. The usual causes are an AccessDeniedException (the role's policy points at the wrong table ARN) or a KeyError (the route was deployed without `{id}`, so `pathParameters` has no id).

## Cleanup
```bash
aws apigatewayv2 delete-api --api-id $(cut -d/ -f3 week-07/api-url.txt | cut -d. -f1)
aws lambda delete-function --function-name get-property
aws iam delete-role-policy --role-name get-property-role --policy-name read-properties-table
aws iam detach-role-policy --role-name get-property-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam delete-role --role-name get-property-role
aws sqs delete-queue --queue-url $(aws sqs get-queue-url --queue-name property-queue --query QueueUrl --output text)
aws sqs delete-queue --queue-url $(aws sqs get-queue-url --queue-name property-dlq --query QueueUrl --output text)
aws dynamodb delete-table --table-name Properties
```
