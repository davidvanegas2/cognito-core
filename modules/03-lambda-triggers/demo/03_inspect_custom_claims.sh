#!/usr/bin/env bash
###############################################################################
# Demo 3 — Pre Token Generation (V2) trigger: custom claims.
#
# Sign in as the allowed user and show that BOTH the ID token and the access
# token now carry the custom claims the V2 trigger injected (tenant, app_role).
# This is the V2 superpower: V1 could only touch the ID token.
###############################################################################
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$(dirname "$HERE")"
BASE_DIR="$MODULE_DIR/../01-user-pool-basics"
DECODE="$BASE_DIR/demo/decode_jwt.py"
. "$HERE/../../../scripts/lib.sh"

require_tools aws jq python3
require_aws_creds

CLIENT_ID="$(tf_out "$BASE_DIR" cli_client_id)"
REGION="$(tf_out "$BASE_DIR" aws_region)"
EMAIL="${1:-alice@example.com}"
PASSWORD="${2:-Workshop#2026!}"

say "Sign in as $EMAIL"
AUTH="$(aws cognito-idp initiate-auth --region "$REGION" --client-id "$CLIENT_ID" \
  --auth-flow USER_PASSWORD_AUTH \
  --auth-parameters USERNAME="$EMAIL",PASSWORD="$PASSWORD" --output json)"
ID_TOKEN="$(echo "$AUTH" | jq -r '.AuthenticationResult.IdToken')"
ACCESS_TOKEN="$(echo "$AUTH" | jq -r '.AuthenticationResult.AccessToken')"
[ "$ID_TOKEN" != "null" ] || die "sign-in failed (MFA enabled on this user? use a fresh user) "
echo

say "ID token — look for tenant / app_role"
python3 "$DECODE" --json "$ID_TOKEN" | jq '{tenant, app_role, email, token_use}'
echo

say "ACCESS token — the same custom claims, on the token your APIs validate"
python3 "$DECODE" --json "$ACCESS_TOKEN" | jq '{tenant, app_role, token_use, scope}'
echo
ok "Custom claims injected into BOTH tokens by the V2 pre-token-generation trigger 🎉"
warn "Try an admin user: re-run with  ./03_inspect_custom_claims.sh admin@example.com  (after signing that user up)"
