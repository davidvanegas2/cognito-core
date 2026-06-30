#!/usr/bin/env bash
# Shared helpers for the Cognito workshop demo scripts.
# Source this from a module's demo/*.sh:  . ../../../scripts/lib.sh
#
# Intentionally small and dependency-light: aws CLI v2, jq, and (for TOTP)
# oathtool. Nothing here writes to your AWS account — these are read/format
# helpers plus thin wrappers around the AWS CLI calls the lessons make.

set -euo pipefail

# ---- pretty output -------------------------------------------------------
c_reset=$'\033[0m'; c_blue=$'\033[34m'; c_green=$'\033[32m'; c_yellow=$'\033[33m'; c_red=$'\033[31m'
say()  { printf "%s\n" "${c_blue}▶ $*${c_reset}"; }
ok()   { printf "%s\n" "${c_green}✓ $*${c_reset}"; }
warn() { printf "%s\n" "${c_yellow}! $*${c_reset}"; }
die()  { printf "%s\n" "${c_red}✗ $*${c_reset}" >&2; exit 1; }

# ---- dependency + credential guards -------------------------------------
need() { command -v "$1" >/dev/null 2>&1 || die "missing required tool: $1 (see top-level README prerequisites)"; }

require_tools() { for t in "$@"; do need "$t"; done; }

require_aws_creds() {
  aws sts get-caller-identity >/dev/null 2>&1 \
    || die "no working AWS credentials — configure the AWS CLI (aws configure / SSO / env vars) first"
}

# Read a Terraform output from a module directory. Usage: tf_out <module_dir> <output_name>
tf_out() {
  local dir="$1" name="$2"
  terraform -chdir="$dir" output -raw "$name" 2>/dev/null \
    || die "could not read terraform output '$name' from $dir — has it been applied?"
}

# ---- JWT decoding (no signature verification — for inspection only) ------
# Base64url-decode a JWT segment and pretty-print as JSON.
decode_jwt_segment() {
  local seg="$1"
  # pad to a multiple of 4 for base64
  local pad=$(( (4 - ${#seg} % 4) % 4 ))
  printf '%s' "$seg$(printf '=%.0s' $(seq 1 $pad))" | tr '_-' '/+' | base64 -d 2>/dev/null | jq .
}

# Print the claims (payload) of a JWT.
decode_jwt() {
  local jwt="$1"
  local payload="${jwt#*.}"; payload="${payload%%.*}"
  decode_jwt_segment "$payload"
}

# ---- SECRET_HASH (only needed for confidential clients) ------------------
# The workshop uses PUBLIC app clients (no secret) for CLI demos, so you rarely
# need this. Kept here for completeness / the README's "confidential client"
# aside.  Usage: secret_hash <username> <client_id> <client_secret>
secret_hash() {
  local username="$1" client_id="$2" client_secret="$3"
  printf '%s' "${username}${client_id}" \
    | openssl dgst -sha256 -hmac "$client_secret" -binary \
    | openssl base64
}

# ---- TOTP code from a base32 seed (authenticator-app equivalent) ---------
# Usage: totp_now <base32_seed>
totp_now() {
  need oathtool
  oathtool --totp --base32 "$1"
}

# Wait for the TOTP window to roll over to a code DIFFERENT from one you've
# already used, then echo the new code. TOTP codes are single-use: Cognito
# rejects a code it has already accepted (ExpiredCodeException, "already been
# used once"), even within its 30s validity window. Two reads inside the same
# window return the same digits, so after consuming a code (e.g. in
# verify-software-token) you must wait for the next window before reusing the
# seed for a challenge response.
#
# Polls instead of a blind `sleep 30` so we wait the minimum necessary time and
# it's robust at window boundaries.
# Usage: next_totp <base32_seed> <code_already_used>
next_totp() {
  need oathtool
  local seed="$1" used="$2" code
  while :; do
    code="$(oathtool --totp --base32 "$seed")"
    [ "$code" != "$used" ] && { printf '%s' "$code"; return 0; }
    sleep 1
  done
}
