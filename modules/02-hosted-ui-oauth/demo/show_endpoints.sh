#!/usr/bin/env bash
# Print the Hosted UI / Managed Login endpoints for this pool, so you can show
# them on camera and click into the sign-in page before running the full flow.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$(dirname "$HERE")"
. "$HERE/../../../scripts/lib.sh"

require_tools terraform

say "Hosted UI base : $(tf_out "$MODULE_DIR" hosted_ui_base_url)"
say "Authorize      : $(tf_out "$MODULE_DIR" authorize_endpoint)"
say "Token          : $(tf_out "$MODULE_DIR" token_endpoint)"
say "Web client ID  : $(tf_out "$MODULE_DIR" web_client_id)"
echo
ok "Open the 'Hosted UI base' URL + /login?client_id=...&response_type=code&scope=openid&redirect_uri=... to see the page,"
ok "or just run:  python3 login.py   for the full PKCE code-exchange flow."
