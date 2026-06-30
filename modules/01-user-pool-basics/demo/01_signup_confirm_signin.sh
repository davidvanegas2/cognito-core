#!/usr/bin/env bash
###############################################################################
# Demo 1 — the core User Pool lifecycle, entirely from the CLI:
#   sign-up  ->  admin-confirm  ->  sign-in  ->  inspect tokens
#
# We use admin-confirm-sign-up (an admin API) instead of emailing a code, so
# the demo is self-contained and nothing is required from an inbox on camera.
###############################################################################
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$(dirname "$HERE")"
. "$HERE/../../../scripts/lib.sh"

require_tools aws jq python3
require_aws_creds

POOL_ID="$(tf_out "$MODULE_DIR" user_pool_id)"
CLIENT_ID="$(tf_out "$MODULE_DIR" cli_client_id)"
REGION="$(tf_out "$MODULE_DIR" aws_region)"

# A throwaway test user. Email is just a label here (admin-confirm skips email).
EMAIL="${1:-demo-user@example.com}"
PASSWORD="${2:-Workshop#2026!}"

say "Pool   : $POOL_ID"
say "Client : $CLIENT_ID  (public, no secret)"
say "User   : $EMAIL"
echo

say "1) sign-up — create the user (status: UNCONFIRMED)"
aws cognito-idp sign-up \
  --region "$REGION" \
  --client-id "$CLIENT_ID" \
  --username "$EMAIL" \
  --password "$PASSWORD" \
  --user-attributes Name=email,Value="$EMAIL" \
  --output json | jq '{UserConfirmed, UserSub}'
echo

say "2) admin-confirm-sign-up — confirm the user without an email code"
aws cognito-idp admin-confirm-sign-up \
  --region "$REGION" \
  --user-pool-id "$POOL_ID" \
  --username "$EMAIL"
ok "user confirmed"
echo

say "3) initiate-auth — sign in with USER_PASSWORD_AUTH"
AUTH_JSON="$(aws cognito-idp initiate-auth \
  --region "$REGION" \
  --client-id "$CLIENT_ID" \
  --auth-flow USER_PASSWORD_AUTH \
  --auth-parameters USERNAME="$EMAIL",PASSWORD="$PASSWORD" \
  --output json)"

ID_TOKEN="$(echo "$AUTH_JSON" | jq -r '.AuthenticationResult.IdToken')"
ACCESS_TOKEN="$(echo "$AUTH_JSON" | jq -r '.AuthenticationResult.AccessToken')"
ok "got ID, access, and refresh tokens"
echo

say "4) inspect the ID token — what Cognito asserts about the user"
python3 "$HERE/decode_jwt.py" "$ID_TOKEN"
echo
say "   …and the ACCESS token — note token_use=access, used to call APIs"
python3 "$HERE/decode_jwt.py" "$ACCESS_TOKEN" | sed -n '/Quick read/,$p'
echo

# Stash the access token so the TOTP demo can reuse this signed-in session.
echo "$ACCESS_TOKEN" > "$HERE/.access_token"
ok "saved access token to demo/.access_token for the next demo (02_totp_mfa.sh)"

cat <<EOF

Cleanup for just this user (the pool is removed by 'terraform destroy'):
  aws cognito-idp admin-delete-user --region $REGION \\
    --user-pool-id $POOL_ID --username "$EMAIL"
EOF
