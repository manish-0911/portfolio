"""Visitor counter for the portfolio site.

POST /api/visits -> increments the counter and returns the new total
GET  /api/visits -> returns the current total without changing it
"""
import json
import os

import boto3

TABLE = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
KEY = {"id": "site"}


def _response(status, body):
    return {
        "statusCode": status,
        "headers": {"Content-Type": "application/json", "Cache-Control": "no-store"},
        "body": json.dumps(body),
    }


def handler(event, context):
    method = event.get("requestContext", {}).get("http", {}).get("method", "GET")

    if method == "POST":
        result = TABLE.update_item(
            Key=KEY,
            UpdateExpression="ADD visits :one",
            ExpressionAttributeValues={":one": 1},
            ReturnValues="UPDATED_NEW",
        )
        count = result["Attributes"]["visits"]
    elif method == "GET":
        count = TABLE.get_item(Key=KEY).get("Item", {}).get("visits", 0)
    else:
        return _response(405, {"error": "method not allowed"})

    return _response(200, {"visits": int(count)})
