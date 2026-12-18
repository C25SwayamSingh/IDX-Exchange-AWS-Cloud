import json

import boto3

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table("Properties")

HEADERS = {"Content-Type": "application/json"}


def lambda_handler(event, context):
    # This does the same lookup as the get_property route in PropertyLite, but it reads DynamoDB instead of the CSV.
    listing_id = (event.get("pathParameters") or {}).get("id")
    resp = table.get_item(Key={"L_ListingID": listing_id})
    item = resp.get("Item")
    if not item:
        return {"statusCode": 404, "headers": HEADERS, "body": json.dumps({"error": "not found"})}
    # DynamoDB returns numbers as Decimal, which json.dumps can't handle, so default=str turns them into strings first.
    return {"statusCode": 200, "headers": HEADERS, "body": json.dumps(item, default=str)}
