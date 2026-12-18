import csv
import hmac
import json
import os
import urllib.request

from flask import Flask, jsonify, request

app = Flask(__name__)

VERSION = "2.1"
DATA_PATH = os.environ.get("PROPERTY_DATA_PATH", "rets_property_sample.csv")

# When the app runs on AWS, ECS fills in these two settings. When I run it on my laptop they are empty, so the app reads the CSV like it did before.

TABLE_NAME = os.environ.get("TABLE_NAME")
API_KEY = os.environ.get("API_KEY")  # ECS pulls this key from Secrets Manager when the task starts.

table = None
if TABLE_NAME:
    import boto3

    table = boto3.resource("dynamodb", region_name=os.environ.get("AWS_REGION", "us-east-2")).Table(TABLE_NAME)


def task_az():

    # This asks ECS which Availability Zone this copy of the app is running in, so /health can show it.

    uri = os.environ.get("ECS_CONTAINER_METADATA_URI_V4")
    if not uri:
        return "local"
    try:
        with urllib.request.urlopen(uri + "/task", timeout=2) as resp:
            return json.load(resp).get("AvailabilityZone", "unknown")
    except Exception:
        return "unknown"


AZ = task_az()
DATA_SOURCE = "dynamodb" if table is not None else "csv"


def as_strings(item):

    # DynamoDB returns numbers as Decimal objects, and jsonify can't turn those into JSON, so I convert every value to a string.

    # The CSV version already returned strings I believe, so the output looks the same as before.

    return {k: str(v) for k, v in item.items()}


def load_properties():

    # On AWS this reads every listing from the DynamoDB table. On my laptop it reads the CSV file instead.

    if table is not None:
        items, kwargs = [], {}
        while True:
            resp = table.scan(**kwargs)
            items.extend(as_strings(i) for i in resp.get("Items", []))
            if "LastEvaluatedKey" not in resp:
                return sorted(items, key=lambda r: r.get("L_ListingID", ""))
            kwargs["ExclusiveStartKey"] = resp["LastEvaluatedKey"]
    with open(DATA_PATH, newline="") as f:
        return list(csv.DictReader(f))


def find_property(listing_id):

    # This finds one listing by its ID. DynamoDB can look up the ID directly, so it doesn't need to load every listing first.

    if table is not None:
        item = table.get_item(Key={"L_ListingID": listing_id}).get("Item")
        return as_strings(item) if item else None
    return next((r for r in load_properties() if r.get("L_ListingID") == listing_id), None)


@app.route("/health")
def health():
    return jsonify(status="ok", version=VERSION, az=AZ, data_source=DATA_SOURCE)


@app.route("/properties")
def list_properties():
    city = request.args.get("city")
    rows = load_properties()
    if city:
        rows = [r for r in rows if r.get("L_City", "").lower() == city.lower()]
    return jsonify(rows[:50])


@app.route("/properties/<listing_id>")
def get_property(listing_id):
    match = find_property(listing_id)
    if not match:
        return jsonify(error="not found"), 404
    return jsonify(match)


@app.route("/admin/config")
def admin_config():

    # This endpoint only answers if the request sends the correct key in the X-API-Key header.

    # I use compare_digest because it is the safe way to compare secret values.
    
    supplied = request.headers.get("X-API-Key", "")
    if not API_KEY or not hmac.compare_digest(supplied, API_KEY):
        return jsonify(error="unauthorized"), 401
    return jsonify(version=VERSION, az=AZ, data_source=DATA_SOURCE, table=TABLE_NAME,
                   listings=len(load_properties()))


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
