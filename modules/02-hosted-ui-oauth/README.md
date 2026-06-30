# Module 02 — Hosted UI / Managed Login + OAuth2

> **Lesson goal:** stop hand-rolling auth. Stand up Cognito's hosted sign-in page,
> then complete a real **authorization-code + PKCE** login in the browser that returns
> tokens to a tiny local listener — no frontend code required.
>
> **Depends on:** module 01 (reads its user pool via remote state). Apply 01 first.

---

## The "why" — concepts before code

In module 01 you saw that even *one* feature (MFA) turns sign-in into a multi-step
challenge/response. Add password reset, email verification, passkeys, social login,
and account recovery, and you're building a small auth product. **Hosted UI** is
Cognito hosting all of that for you on its own domain.

**Managed Login vs. classic Hosted UI.** Around late 2024 AWS introduced **Managed
Login** — a redesigned, brandable sign-in experience (visual editor, dark mode,
passkeys, choice-based sign-in). The older **classic Hosted UI** still works and isn't
formally deprecated, but Managed Login is the 2026 standard, so that's what we deploy
(`managed_login_version = 2`). Managed Login requires the Essentials/Plus tier — our
pool is already Essentials, and it's still free under 10k MAU.

> **Real-life analogy.** Think of a hotel that no longer lets every partner app build
> its own front desk. Instead, **one staffed desk in the lobby** (the Hosted UI) handles
> every check-in — ID checks, two-factor verification, lost-key recovery — for any app
> that wants to use the hotel. Your app never touches the guest's password; it just
> sends the guest to the lobby and gets a claim ticket back when they're done. That
> claim ticket is the **authorization code** below.

**OAuth2 authorization-code flow with PKCE** — the part your app actually implements:

```mermaid
sequenceDiagram
    actor User
    participant App as Your app<br/>(login.py)
    participant UI as Managed Login<br/>(Hosted UI)
    participant TE as Cognito<br/>/oauth2/token

    Note over App: generate code_verifier (random secret)<br/>code_challenge = SHA256(code_verifier)

    App->>UI: (1) redirect to /oauth2/authorize?<br/>client_id&code_challenge&redirect_uri&scope
    UI->>User: show Managed Login page
    User->>UI: (2) sign in (password / MFA / passkey)
    UI-->>App: (3) redirect to redirect_uri?code=AUTH_CODE
    Note over App,UI: the code is a short-lived,<br/>single-use "claim ticket" —<br/>useless without the verifier

    App->>TE: (4) POST /oauth2/token<br/>{code, code_verifier, client_id}
    Note over TE: Cognito recomputes SHA256(code_verifier)<br/>and checks it matches the original<br/>code_challenge from step 1
    TE-->>App: (5) id_token + access_token + refresh_token
```

- **Why a code, then an exchange?** The code is a short-lived, single-use coupon that
  travels through the browser (a less-trusted channel). Tokens are minted only on the
  back-channel `/oauth2/token` call. Your app never sees the password.
- **Why PKCE?** Public clients (SPAs, mobile, our demo) have no secret to authenticate
  the token exchange. PKCE substitutes a per-request proof: the app sends a hashed
  `code_challenge` up front and the matching `code_verifier` at exchange time, so a
  stolen code is useless without the verifier — like a claim ticket that only works if
  you also know a secret word you whispered when you got it. **PKCE is mandatory for
  public clients in 2026** — don't ship the implicit (`token`) flow.
- **`redirect_uri`** must exactly match one of the client's registered `callback_urls`.
  We register `http://localhost:8080/callback` so the demo can capture the code locally.

**Scopes.** We request `openid email profile`. `openid` is what makes this OIDC (and
gets you an ID token); `email`/`profile` add those claims. Scopes are like checking
boxes on a release form: each one tells Cognito which categories of claims it's allowed
to hand back in the tokens.

---

## What this module creates

- `aws_cognito_user_pool_domain.main` — a **Cognito prefix domain**
  (`<prefix>.auth.<region>.amazoncognito.com`). Prefix domains are free: no ACM cert, no
  Route 53. The prefix is randomized to avoid global collisions.
  > **Reserved word gotcha:** a domain prefix may **not contain the substring `cognito`**
  > (case-insensitive) — AWS rejects it with `InvalidParameterException: Domain cannot
  > contain reserved word: cognito`. Since this repo's `project_name` defaults to
  > `cognito-core`, the module strips `cognito` out and builds the prefix as
  > `<slug>-auth-<random>` (e.g. `core-auth-1f69f3`). Set `domain_prefix_override` for a
  > fully custom prefix — just keep `cognito` out of it.
- `aws_cognito_user_pool_client.web` — a **public** OAuth client: `code` flow enabled,
  scopes `openid email profile`, our callback/logout URLs, `ALLOW_USER_AUTH` so the
  modern choice-based sign-in (incl. passkeys) works in the UI.
- `aws_cognito_managed_login_branding.web` — applies Cognito's default Managed Login
  styling (`use_cognito_provided_values = true`).

> **Why branding is required.** With `managed_login_version = 2`, Cognito renders the
> sign-in page from a **branding style that must exist for the app client**. The classic
> Hosted UI (v1) didn't need one; Managed Login (v2) does. Skip it and the page shows
> *"Login pages unavailable — Please contact an administrator."* To customize colors/logos,
> supply a `settings` JSON document or use the console's no-code visual editor
> (*App integration → client → Managed login → Edit*).
>
> *(Provider issue [#44188](https://github.com/hashicorp/terraform-provider-aws/issues/44188)
> — second `terraform plan` failing — only affects pools with **multiple branded** clients;
> this is the pool's only branded client, so it doesn't apply here.)*

> ⚠️ **Orphan risk:** the **domain** is its own resource and the #1 cleanup gotcha. A
> pool won't delete while it owns a domain, and there's only one domain per pool, so a
> leftover blocks re-running this lesson. `terraform destroy` handles it — just don't
> create domains by hand in the console.

---

## Deploy

```bash
cp terraform.tfvars.example terraform.tfvars   # defaults are fine
terraform init
terraform apply
terraform output hosted_ui_base_url            # your sign-in page lives here
```

---

## Demo — a real browser login, no frontend

```bash
cd demo
./show_endpoints.sh     # print the URLs to narrate on camera
python3 login.py        # full PKCE flow: opens browser, captures code, exchanges for tokens
```

`login.py` (standard library only — no pip) generates the PKCE pair, opens the Managed
Login page, spins up a one-shot `localhost:8080` listener to catch the `?code=` redirect,
then exchanges the code at `/oauth2/token` and decodes the ID token. If you don't have a
local browser/listener (e.g. recording on a remote box), it falls back to pasting the
code by hand — register the Postman callback (`https://oauth.pstmn.io/v1/callback`, already
in the defaults) and copy the code from there.

**On the sign-in page itself**, click *Sign up* to create a user (or reuse the one from
module 01), and notice the modern Managed Login styling. This is also where **passkeys**
and **email one-time-code** sign-in actually work — the things we could only configure,
not demo, from the CLI in module 01.

> **Troubleshooting — `CERTIFICATE_VERIFY_FAILED` at the token exchange.** If the browser
> login succeeds but `login.py` crashes with `ssl.SSLCertVerificationError: ... unable to
> get local issuer certificate`, your Python has no CA trust store (common with the
> python.org macOS build). Install it once:
> `/Applications/Python\ 3.X/Install\ Certificates.command` (or
> `python3 -m pip install --upgrade certifi`), then re-run. `scripts/preflight.sh` now
> checks for this up front. Module 04's boto3 demo needs the same fix.

---

## Recording outline (suggested beats)

1. Call back to module 02's pain: "remember the MFA challenge dance? Watch the browser do
   all of it."
2. `terraform apply`, then open `hosted_ui_base_url` and show the Managed Login page.
3. Whiteboard the 5-step code+PKCE diagram above.
4. Run `login.py`. Sign in live; land on the decoded ID token in the terminal.
5. Emphasize: your app implemented *one HTTP POST*. Cognito did identity.

---

## Destroy

```bash
terraform destroy
```

Removes the web client, the **domain**, and the branding. The user pool itself belongs to
module 01. Remember the global order: destroy **04 → 03 → 02 → 01**.
