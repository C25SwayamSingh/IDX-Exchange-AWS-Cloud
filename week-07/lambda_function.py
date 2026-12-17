import json

import boto3

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table("Properties")

HEADERS = {"Content-Type": "application/json"}


def lambda_handler(event, context):
    # Same lookup as PropertyLite's get_property route, reading DynamoDB instead of the CSV.
    listing_id = (event.get("pathParameters") or {}).get("id")
    resp = table.get_item(Key={"L_ListingID": listing_id})
    item = resp.get("Item")
    if not item:
        return {"statusCode": 404, "headers": HEADERS, "body": json.dumps({"error": "not found"})}
    # default=str turns DynamoDB Decimal numbers into strings, so json.dumps never fails.
    return {"statusCode": 200, "headers": HEADERS, "body": json.dumps(item, default=str)}
