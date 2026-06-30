#!/usr/bin/env bash
###############################################################################
# Demo 2 — Post Confirmation trigger: auto-provisioning.
#
# The allowed user from demo 1 was auto-confirmed, which fired Post Confirmation,
# which wrote a profile row to DynamoDB. Here we read it back.
###############################################################################
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$(dirname "$HERE")"
BASE_DIR="$MODULE_DIR/../01-user-pool-basics"
. "$HERE/../../../scripts/lib.sh"

require_tools aws jq
require_aws_creds

REGION="$(tf_out "$BASE_DIR" aws_region)"
POOL_ID="$(tf_out "$BASE_DIR" user_pool_id)"
TABLE="$(tf_out "$MODULE_DIR" users_table_name)"
EMAIL="${1:-alice@example.com}"

say "Look up the user's sub in the pool"
SUB="$(aws cognito-idp admin-get-user --region "$REGION" \
  --user-pool-id "$POOL_ID" --username "$EMAIL" \
  --query 'UserAttributes[?Name==`sub`].Value' --output text)"
[ -n "$SUB" ] || die "user $EMAIL not found — run ./01_presignup_allow_deny.sh first"
ok "sub = $SUB"
echo

say "Read the auto-provisioned row from DynamoDB table '$TABLE'"
ITEM="$(aws dynamodb get-item --region "$REGION" --table-name "$TABLE" \
  --key "{\"sub\": {\"S\": \"$SUB\"}}" --output json)"
if echo "$ITEM" | jq -e '.Item' >/dev/null; then
  echo "$ITEM" | jq '.Item'
  ok "the Post Confirmation trigger provisioned this user with no app code involved 🎉"
else
  warn "no item found — confirm module 01 was re-applied so the trigger is attached"
fi
