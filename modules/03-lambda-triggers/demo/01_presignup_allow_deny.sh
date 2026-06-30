#!/usr/bin/env bash
###############################################################################
# Demo 1 — Pre Sign-up trigger: gatekeeping + auto-confirm.
#
# Signs up two users: one from an ALLOWED domain (auto-confirmed, no code step)
# and one from a BLOCKED domain (rejected with the Lambda's error message).
###############################################################################
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$(dirname "$HERE")"
BASE_DIR="$MODULE_DIR/../01-user-pool-basics"
. "$HERE/../../../scripts/lib.sh"

require_tools aws jq
require_aws_creds

CLIENT_ID="$(tf_out "$BASE_DIR" cli_client_id)"
REGION="$(tf_out "$BASE_DIR" aws_region)"
PASSWORD="Workshop#2026!"
ALLOWED="alice@example.com"
BLOCKED="mallory@evil.test"

say "Allowed-domain sign-up: $ALLOWED"
OUT="$(aws cognito-idp sign-up --region "$REGION" --client-id "$CLIENT_ID" \
  --username "$ALLOWED" --password "$PASSWORD" \
  --user-attributes Name=email,Value="$ALLOWED" --output json)"
CONFIRMED="$(echo "$OUT" | jq -r '.UserConfirmed')"
echo "$OUT" | jq '{UserConfirmed, UserSub}'
[ "$CONFIRMED" = "true" ] \
  && ok "auto-confirmed by the trigger — no email code needed 🎉" \
  || warn "expected UserConfirmed=true; is module 01 re-applied with the trigger ARNs?"
echo

say "Blocked-domain sign-up: $BLOCKED  (expect rejection)"
if aws cognito-idp sign-up --region "$REGION" --client-id "$CLIENT_ID" \
     --username "$BLOCKED" --password "$PASSWORD" \
     --user-attributes Name=email,Value="$BLOCKED" --output json 2>/tmp/signup_err; then
  warn "unexpected: blocked domain was allowed — check the trigger is wired"
else
  ok "rejected as expected. Cognito surfaced the Lambda's message:"
  grep -o 'Sign-up denied[^"]*' /tmp/signup_err || cat /tmp/signup_err
fi
echo
ok "Next: ./02_verify_provisioning.sh  to see the allowed user auto-provisioned in DynamoDB."
