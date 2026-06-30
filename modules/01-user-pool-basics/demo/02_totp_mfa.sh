#!/usr/bin/env bash
###############################################################################
# Demo 2 — enroll TOTP (software-token) MFA and prove it's enforced on sign-in.
#
# Flow:
#   associate-software-token   -> Cognito returns a base32 secret (the "seed")
#   [authenticator app]        -> we use `oathtool` to act as the app
#   verify-software-token      -> prove we can generate a valid code
#   set-user-mfa-preference    -> make TOTP the user's preferred MFA
#   initiate-auth              -> now returns a SOFTWARE_TOKEN_MFA *challenge*
#   respond-to-auth-challenge  -> answer with a fresh code -> tokens
#
# Run 01_signup_confirm_signin.sh first; this reuses its access token.
###############################################################################
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$(dirname "$HERE")"
. "$HERE/../../../scripts/lib.sh"

require_tools aws jq oathtool
require_aws_creds

CLIENT_ID="$(tf_out "$MODULE_DIR" cli_client_id)"
REGION="$(tf_out "$MODULE_DIR" aws_region)"
EMAIL="${1:-demo-user@example.com}"
PASSWORD="${2:-Workshop#2026!}"

[ -f "$HERE/.access_token" ] || die "no saved access token — run ./01_signup_confirm_signin.sh first"
ACCESS_TOKEN="$(cat "$HERE/.access_token")"

say "1) associate-software-token — Cognito mints a TOTP secret for this user"
SECRET="$(aws cognito-idp associate-software-token \
  --region "$REGION" \
  --access-token "$ACCESS_TOKEN" \
  --output json | jq -r '.SecretCode')"
ok "secret (base32): $SECRET"
warn "In a real app you'd render this as a QR code (otpauth:// URI) for the user's"
warn "authenticator app. Here, oathtool plays the role of that app."
echo

say "2) generate the current 6-digit code with oathtool (== what the app shows)"
CODE="$(totp_now "$SECRET")"
ok "code now: $CODE"
echo

say "3) verify-software-token — register the device with that code"
aws cognito-idp verify-software-token \
  --region "$REGION" \
  --access-token "$ACCESS_TOKEN" \
  --user-code "$CODE" \
  --output json | jq '{Status}'
echo

say "4) set-user-mfa-preference — make TOTP preferred (and enabled)"
aws cognito-idp set-user-mfa-preference \
  --region "$REGION" \
  --access-token "$ACCESS_TOKEN" \
  --software-token-mfa-settings Enabled=true,PreferredMfa=true
ok "TOTP is now this user's MFA"
echo

say "5) sign in again — auth now returns an MFA CHALLENGE instead of tokens"
CH_JSON="$(aws cognito-idp initiate-auth \
  --region "$REGION" \
  --client-id "$CLIENT_ID" \
  --auth-flow USER_PASSWORD_AUTH \
  --auth-parameters USERNAME="$EMAIL",PASSWORD="$PASSWORD" \
  --output json)"
CHALLENGE="$(echo "$CH_JSON" | jq -r '.ChallengeName')"
SESSION="$(echo "$CH_JSON" | jq -r '.Session')"
ok "challenge: $CHALLENGE   (no tokens issued yet)"
[ "$CHALLENGE" = "SOFTWARE_TOKEN_MFA" ] || die "expected SOFTWARE_TOKEN_MFA, got $CHALLENGE"
echo

say "6) respond-to-auth-challenge — answer with a FRESH code"
# TOTP codes are single-use. The code from step 3 was already consumed by
# verify-software-token, and two reads in the same 30s window return the SAME
# digits — so reusing it now yields ExpiredCodeException ("already been used
# once"). Wait for the window to roll to a genuinely different code first.
warn "waiting for the next TOTP window so we don't reuse the code from step 3…"
CODE2="$(next_totp "$SECRET" "$CODE")"
ok "fresh code: $CODE2"
RESP="$(aws cognito-idp respond-to-auth-challenge \
  --region "$REGION" \
  --client-id "$CLIENT_ID" \
  --challenge-name SOFTWARE_TOKEN_MFA \
  --session "$SESSION" \
  --challenge-responses USERNAME="$EMAIL",SOFTWARE_TOKEN_MFA_CODE="$CODE2" \
  --output json)"
echo "$RESP" | jq -e '.AuthenticationResult.IdToken' >/dev/null \
  && ok "MFA satisfied — tokens issued 🎉" \
  || die "MFA response did not return tokens"

cat <<EOF

Takeaway: MFA turns sign-in into a two-step exchange — initiate-auth returns a
challenge + session, and you complete it with respond-to-auth-challenge. The
Hosted UI (module 02) handles this whole dance for you in the browser.
EOF
