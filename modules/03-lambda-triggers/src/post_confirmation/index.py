"""Post Confirmation Lambda trigger.

Runs *after* a user is confirmed (self sign-up confirmation, or — because we
auto-confirm in the pre-signup trigger — immediately after sign-up). This is the
classic place to AUTO-PROVISION application state for a brand-new user: create
their row in your database, kick off a welcome workflow, seed defaults, etc.

Here we write a profile record to DynamoDB. The trigger's return value isn't
inspected by Cognito (return the event unchanged); if you raise, Cognito logs it
but the user stays confirmed — so make provisioning idempotent.

Event contract (relevant fields):
  request.userAttributes.sub    -> the user's stable unique id
  request.userAttributes.email  -> their email
"""
import os
import time

import boto3

TABLE_NAME = os.environ["USERS_TABLE"]
_table = boto3.resource("dynamodb").Table(TABLE_NAME)


def handler(event, context):
    attrs = event["request"].get("userAttributes", {})
    sub = attrs.get("sub")
    email = attrs.get("email", "")

    if not sub:
        # AdminCreateUser / external-provider variants may differ; be defensive.
        print("post-confirmation: no 'sub' in attributes; skipping provisioning")
        return event

    item = {
        "sub": sub,
        "email": email,
        "created_at": int(time.time()),
        "source": event.get("triggerSource", "unknown"),
    }
    # Idempotent: PutItem overwrites, so re-confirmation won't error.
    _table.put_item(Item=item)
    print(f"post-confirmation: provisioned user {sub} ({email}) into {TABLE_NAME}")
    return event
