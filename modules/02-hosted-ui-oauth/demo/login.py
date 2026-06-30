#!/usr/bin/env python3
"""Drive a full OAuth2 authorization-code + PKCE login against Cognito's
Managed Login — without writing a frontend.

What it does:
  1. Generates a PKCE verifier + challenge (stdlib only).
  2. Prints the /oauth2/authorize URL and opens it in your browser.
  3. Starts a tiny localhost listener to catch the redirect with ?code=...
     (falls back to pasting the code by hand if you used the Postman callback).
  4. Exchanges the code at /oauth2/token for ID / access / refresh tokens.
  5. Decodes the ID token claims so you can see who signed in.

Reads everything it needs from module 02's Terraform outputs. No pip installs:
uses only the Python standard library.

Usage:
    python3 login.py
"""
import base64
import hashlib
import http.server
import json
import os
import secrets
import subprocess
import sys
import threading
import urllib.parse
import urllib.request
import webbrowser

HERE = os.path.dirname(os.path.abspath(__file__))
MODULE_DIR = os.path.dirname(HERE)
REDIRECT_URI = "http://localhost:8080/callback"


def tf_output(name: str) -> str:
    out = subprocess.run(
        ["terraform", f"-chdir={MODULE_DIR}", "output", "-raw", name],
        capture_output=True, text=True,
    )
    if out.returncode != 0:
        sys.exit(f"could not read terraform output '{name}' — is module 02 applied?\n{out.stderr}")
    return out.stdout.strip()


def b64url(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).decode().rstrip("=")


def decode_claims(jwt: str) -> dict:
    payload = jwt.split(".")[1]
    payload += "=" * (-len(payload) % 4)
    return json.loads(base64.urlsafe_b64decode(payload))


class _CodeCatcher(http.server.BaseHTTPRequestHandler):
    code = None

    def do_GET(self):  # noqa: N802
        qs = urllib.parse.urlparse(self.path).query
        params = urllib.parse.parse_qs(qs)
        _CodeCatcher.code = params.get("code", [None])[0]
        self.send_response(200)
        # charset=utf-8 so the ✅ renders correctly (without it browsers assume
        # Latin-1 and show mojibake like "âœ…").
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        msg = "✅ Got the auth code. You can close this tab and return to the terminal."
        body = (
            "<html><head><meta charset='utf-8'></head>"
            f"<body style='font-family:sans-serif;font-size:1.2rem;padding:2rem'>{msg}</body></html>"
        )
        self.wfile.write(body.encode("utf-8"))

    def log_message(self, *_):  # silence the default logging
        pass


def wait_for_code(timeout=180) -> str | None:
    server = http.server.HTTPServer(("localhost", 8080), _CodeCatcher)
    server.timeout = timeout
    t = threading.Thread(target=server.handle_request, daemon=True)
    t.start()
    t.join(timeout)
    server.server_close()
    return _CodeCatcher.code


def main() -> int:
    authorize = tf_output("authorize_endpoint")
    token_url = tf_output("token_endpoint")
    client_id = tf_output("web_client_id")
    hosted_ui = tf_output("hosted_ui_base_url")

    # --- PKCE -------------------------------------------------------------
    verifier = b64url(secrets.token_bytes(32))
    challenge = b64url(hashlib.sha256(verifier.encode()).digest())
    state = b64url(secrets.token_bytes(16))

    params = {
        "client_id": client_id,
        "response_type": "code",
        "scope": "openid email profile",
        "redirect_uri": REDIRECT_URI,
        "state": state,
        "code_challenge_method": "S256",
        "code_challenge": challenge,
    }
    url = f"{authorize}?{urllib.parse.urlencode(params)}"

    print("▶ Hosted UI base:", hosted_ui)
    print("▶ Opening the Managed Login sign-in page in your browser.")
    print("  If it doesn't open, paste this URL yourself:\n")
    print(url, "\n")
    print("  Sign up or sign in. You'll be redirected to", REDIRECT_URI)
    print("  (Tip: create a user first with module 01's demo, or sign up here.)\n")

    try:
        webbrowser.open(url)
    except Exception:
        pass

    print("▶ Waiting for the redirect with ?code= (up to 3 min)…")
    code = wait_for_code()
    if not code:
        code = input("Couldn't auto-capture. Paste the 'code' value from the redirect URL: ").strip()
    if not code:
        return print("No code received.") or 1
    print("✓ auth code:", code[:12], "…\n")

    # --- exchange the code for tokens ------------------------------------
    print("▶ POST", token_url, "(exchanging code + PKCE verifier for tokens)")
    body = urllib.parse.urlencode({
        "grant_type": "authorization_code",
        "client_id": client_id,
        "code": code,
        "redirect_uri": REDIRECT_URI,
        "code_verifier": verifier,
    }).encode()
    req = urllib.request.Request(
        token_url, data=body,
        headers={"Content-Type": "application/x-www-form-urlencoded"},
    )
    try:
        with urllib.request.urlopen(req) as resp:
            tokens = json.loads(resp.read())
    except urllib.error.HTTPError as e:
        return print("Token exchange failed:", e.read().decode()) or 1

    print("✓ tokens received:", ", ".join(tokens.keys()), "\n")
    print("── ID token claims ──────────────────────────────────")
    print(json.dumps(decode_claims(tokens["id_token"]), indent=2, sort_keys=True))
    print("\nDone. The browser did the password/MFA/passkey work; your app only")
    print("handled an OAuth code exchange.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
