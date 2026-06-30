#!/usr/bin/env bash
# Run this once before starting the workshop. It checks that every tool the
# lessons need is installed and that your AWS credentials work, then prints a
# short cost reminder. It changes NOTHING in your account.

set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib.sh"

say "Checking required tools…"
require_tools terraform aws jq python3
ok "terraform: $(terraform version | head -1)"
ok "aws cli:   $(aws --version 2>&1)"
ok "jq:        $(jq --version)"
ok "python3:   $(python3 --version)"

# oathtool is only needed for the TOTP MFA demo in module 01.
if command -v oathtool >/dev/null 2>&1; then
  ok "oathtool:  $(oathtool --version | head -1)"
else
  warn "oathtool not found — needed only for the TOTP MFA demo (module 01)."
  warn "  macOS:  brew install oath-toolkit"
  warn "  Debian: sudo apt-get install oathtool"
fi

# Python TLS trust store: the python.org macOS build ships its own OpenSSL and
# won't verify HTTPS until its CA bundle is installed. The OAuth token exchange
# (module 02) and boto3 (module 04) fail with CERTIFICATE_VERIFY_FAILED without
# it. Catch it here rather than mid-demo.
if python3 -c "import ssl,os,sys; sys.exit(0 if os.path.exists(ssl.get_default_verify_paths().openssl_cafile or '') else 1)" 2>/dev/null; then
  ok "python TLS CA bundle present"
else
  warn "python3 has no CA bundle — HTTPS calls will fail (CERTIFICATE_VERIFY_FAILED)."
  warn "  Fix (python.org build): run  /Applications/Python\\ 3.X/Install\\ Certificates.command"
  warn "  Or:  python3 -m pip install --upgrade certifi"
fi

say "Checking AWS credentials…"
require_aws_creds
ident=$(aws sts get-caller-identity --output json)
account="$(echo "$ident" | jq -r .Account)"
ok "Authenticated as: $(echo "$ident" | jq -r .Arn)"
ok "Account:          ${account}"
[ -n "${AWS_PROFILE:-}" ] && ok "Profile:          ${AWS_PROFILE}"
region="${AWS_REGION:-${AWS_DEFAULT_REGION:-$(aws configure get region 2>/dev/null || echo 'us-east-1')}}"
ok "Region:           ${region}"

# Optional account assertion: if you've set the guard env var, confirm we're on
# the right account BEFORE any terraform apply. (Terraform also enforces this via
# allowed_account_ids — this is the friendly early check.)
if [ -n "${TF_VAR_expected_account_id:-}" ]; then
  if [ "${account}" = "${TF_VAR_expected_account_id}" ]; then
    ok "Account matches TF_VAR_expected_account_id ✓"
  else
    die "WRONG ACCOUNT: credentials resolve to ${account}, but TF_VAR_expected_account_id=${TF_VAR_expected_account_id}. Pick the right profile before applying."
  fi
else
  warn "No TF_VAR_expected_account_id set — the account guard is OFF. See README 'Targeting the right account' to enable it."
fi

cat <<'EOF'

────────────────────────────────────────────────────────────────────────
💰  COST REMINDER
  • Cognito User Pools (Essentials tier): 10,000 MAU/month free, forever.
  • Cognito Identity Pools: free. DynamoDB on-demand & a tiny S3 bucket:
    trivially within free tier for a few test users.
  • This workshop is $0 as long as you:
      – stay under 10k monthly active users (you will, with a few testers),
      – do NOT enable the Plus tier / threat protection (we never do),
      – DESTROY each module when you are done (04 → 03 → 02 → 01).
  • TOTP MFA is used (free). SMS MFA (SNS) and bulk email (SES) DO cost —
    they are documented in the lessons but not deployed.
────────────────────────────────────────────────────────────────────────

You're ready. Start with modules/01-user-pool-basics/README.md
EOF
