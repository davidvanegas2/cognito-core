#!/usr/bin/env python3
"""Pretty-print the claims inside a Cognito JWT (ID or access token).

This does NOT verify the signature — it's for inspection only, so you can see
what Cognito put in the token on camera. Never trust an unverified token in
real code; verify against the pool's JWKS.

Usage:
    python3 decode_jwt.py <jwt>            # human-readable: header + claims + quick read
    echo "$ID_TOKEN" | python3 decode_jwt.py
    python3 decode_jwt.py --json <jwt>     # claims (payload) ONLY, as raw JSON — pipe to jq

The --json mode emits just the payload so you can filter it, e.g.:
    python3 decode_jwt.py --json "$ID_TOKEN" | jq '{tenant, app_role}'
The default (pretty) mode prints decorative headers and is NOT valid JSON.
"""
import base64
import json
import sys


def b64url_decode(segment: str) -> bytes:
    padding = "=" * (-len(segment) % 4)
    return base64.urlsafe_b64decode(segment + padding)


def main() -> int:
    args = sys.argv[1:]
    json_only = False
    if args and args[0] == "--json":
        json_only = True
        args = args[1:]

    token = (args[0] if args else sys.stdin.read()).strip()
    try:
        header_b64, payload_b64, _sig = token.split(".")
    except ValueError:
        print("Not a well-formed JWT (expected three dot-separated segments).", file=sys.stderr)
        return 1

    header = json.loads(b64url_decode(header_b64))
    payload = json.loads(b64url_decode(payload_b64))

    # Machine-readable mode: emit only the claims as JSON (pipeable to jq).
    if json_only:
        print(json.dumps(payload))
        return 0

    print("── Header ──────────────────────────────────────────")
    print(json.dumps(header, indent=2))
    print("── Claims (payload) ────────────────────────────────")
    print(json.dumps(payload, indent=2, sort_keys=True))
    # Highlight the claims people most often look for.
    print("── Quick read ──────────────────────────────────────")
    for k in ("token_use", "sub", "email", "cognito:username", "exp", "iss", "aud", "client_id"):
        if k in payload:
            print(f"  {k:18} = {payload[k]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
