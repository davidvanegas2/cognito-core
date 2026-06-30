# Module 01 — User Pool Basics

> **Lesson goal:** build the mental model. By the end you can create a user, sign
> them in, read the three kinds of token Cognito issues, and turn on TOTP MFA —
> all from the CLI, no UI involved.

---

## The "why" — concepts before code

**A User Pool is two things at once:**

1. A **user directory** — it stores accounts, attributes, passwords, and MFA settings.
2. An **OIDC identity provider** — it runs sign-up/sign-in and issues **JWTs**.

If you've used Auth0, Okta, or Firebase Auth, a User Pool is Cognito's equivalent.
Crucially, it is *not* the thing that hands out AWS credentials — that's an **Identity
Pool** (module 04). Keeping those two separate in your head is the single most
important Cognito concept, and the most common source of confusion. Say it out loud:
**User Pool = who you are; Identity Pool = what AWS access you get.**

> **Real-life analogy.** A User Pool is a hotel's **front desk**: it checks your ID,
> hands you a wristband (the tokens) proving who you are and that you checked in, and
> remembers your reservation. It does **not** decide which rooms you can enter — that's
> a separate system (the keycard reader / Identity Pool in module 04) that trusts the
> wristband and grants room-specific access. Two different jobs, two different systems,
> on purpose.

**App clients.** Applications never talk to the pool directly; they talk through an
**app client** — think of it as a *named guest list* the front desk keeps per
application ("the mobile app", "the website", "our CLI tool"), each with its own rules
about what it's allowed to do. A client is a configuration surface: which auth flows are
allowed, token lifetimes, OAuth settings, and whether it has a **secret**.

- A **public client** (no secret) is for code that runs where a secret can't be hidden —
  browsers, mobile apps, and… CLI demos. We use one here so you don't have to compute a
  `SECRET_HASH` on every call.
- A **confidential client** (with a secret) is for server-side code. Every API call must
  include a `SECRET_HASH` (an HMAC of username+clientId keyed by the secret). It also
  unlocks the machine-to-machine `client_credentials` grant. Out of scope here, but
  `scripts/lib.sh` has a `secret_hash` helper if you want to explore.

```mermaid
flowchart LR
    subgraph Pool["User Pool — the directory + IdP"]
        Users[("User directory\n(accounts, passwords,\nMFA settings)")]
    end

    subgraph Clients["App clients — per-application guest lists"]
        Public["Public client\n(no secret)\nCLI demo / SPA / mobile"]
        Confidential["Confidential client\n(has secret)\nserver-side app"]
    end

    Public -->|"USER_PASSWORD_AUTH\nUSER_SRP_AUTH"| Pool
    Confidential -->|"+ SECRET_HASH\non every call"| Pool
    Pool -->|"issues JWTs"| Tokens[("ID / Access /\nRefresh tokens")]
```

**The three tokens.** A successful sign-in returns:

| Token | What it's for | `token_use` | Real-life equivalent |
|-------|---------------|-------------|------------------------|
| **ID token** | *Identity* — claims about the user (email, sub, custom claims). For your app to know who signed in. | `id` | Your hotel wristband printed with your name |
| **Access token** | *Authorization* — presented to APIs/resources. Scopes & groups live here. | `access` | The wristband's color, which tells staff what's included (pool access, breakfast, spa) |
| **Refresh token** | Long-lived; exchanged for new ID/access tokens without re-prompting. | — | Your hotel keycard at the desk — swap it for a fresh wristband without checking in again |

A JWT (JSON Web Token) is just three base64url parts joined by dots —
`header.payload.signature` — where the payload is the claims (the facts Cognito is
asserting) and the signature is Cognito's cryptographic promise that those claims
haven't been tampered with. `decode_jwt.py` in this module's `demo/` folder splits and
decodes exactly those parts so you can read the claims as plain JSON. We'll decode the
ID and access tokens on camera and point at the claims.

**Auth flows** — how a client proves the user's identity:

- `USER_PASSWORD_AUTH` — send username + password, get tokens. Simplest to demo; the
  password crosses the wire (over TLS). **We use this for CLI demos.**
- `USER_SRP_AUTH` — Secure Remote Password. The password never leaves the client; a
  challenge/response proves knowledge of it. **This is the production default** for SDKs
  and the Hosted UI. We allow it on the client too.
- `REFRESH_TOKEN_AUTH` — trade a refresh token for fresh tokens. Always enable it.
- `ADMIN_USER_PASSWORD_AUTH` — the server-side admin equivalent of password auth.

> **2026 currency note.** Use the `ALLOW_*` flow names. The bare legacy names
> (`USER_PASSWORD_AUTH`, `ADMIN_NO_SRP_AUTH`, `CUSTOM_AUTH_FLOW_ONLY`) are deprecated
> and can't be mixed with `ALLOW_*`. There's also a newer **choice-based `USER_AUTH`**
> flow that lets the user pick password / passkey / one-time-code at sign-in — we cover
> where that shines in module 02, because it really wants the browser UI.

**Feature tier & cost.** We set `user_pool_tier = "ESSENTIALS"`. Essentials is the
modern default and includes everything this workshop touches, while keeping the **10,000
MAU/month free tier**. We never use **Plus** (threat protection) — it bills every user
with no free allowance.

**MFA.** We enable **TOTP** (software-token) MFA. TOTP is free and works with any
authenticator app. We deliberately skip **SMS** MFA (it bills through SNS and SIM-swap
makes it the weakest factor). Passkeys/email-OTP are also available on Essentials —
noted under "Going further" below.

---

## What this module creates

- `aws_cognito_user_pool.main` — Essentials tier, email sign-in, strong password policy,
  TOTP MFA optional, Cognito default email sender.
- `aws_cognito_user_pool_client.cli` — public client, `USER_PASSWORD_AUTH` + SRP +
  refresh, explicit token lifetimes.

No Lambda triggers yet — the `lambda_config` is wired in later by **module 03** via
generated variables (the `*_lambda_arn` variables you'll see in `variables.tf` default
to `null`). You can ignore them for now.

---

## Deploy

```bash
cp terraform.tfvars.example terraform.tfvars   # defaults are fine
terraform init
terraform apply
```

This is free-tier and creates only the pool + client. `terraform output` shows the IDs
the demos use.

---

## Demo — drive it from the CLI

```bash
cd demo
./01_signup_confirm_signin.sh         # sign up -> confirm -> sign in -> decode tokens
./02_totp_mfa.sh                      # enroll TOTP -> prove the MFA challenge on next sign-in
```

**`01_signup_confirm_signin.sh`** walks the lifecycle and decodes the ID and access
tokens so you can narrate the claims (`sub`, `email`, `token_use`, `exp`). It uses
`admin-confirm-sign-up` so no email round-trip is needed on camera. It saves the access
token to `demo/.access_token` for the next script.

**`02_totp_mfa.sh`** enrolls TOTP using `oathtool` as a stand-in for an authenticator
app, then signs in again to show that auth now returns a **`SOFTWARE_TOKEN_MFA`
challenge** instead of tokens — and completes it with a fresh code. This is the exact
challenge/response dance the Hosted UI hides from you in module 02.

> **TOTP codes are single-use.** The code used to register the device
> (`verify-software-token`) can't be reused to answer the sign-in challenge — Cognito
> rejects it with `ExpiredCodeException: "...already been used once."` Because a code
> stays the same for its whole 30-second window, the script **waits for the next window**
> before answering step 6 (you'll see a short "waiting for the next TOTP window…" pause).
> That pause is the lesson: one code, one use.

> Need `oathtool`? `brew install oath-toolkit` (macOS) / `apt-get install oathtool`.

**The whole lifecycle, end to end** — this is what the two demo scripts actually do
against the live pool:

```mermaid
sequenceDiagram
    actor U as User (CLI demo)
    participant C as App client (public)
    participant P as User Pool

    U->>C: sign-up (email + password)
    C->>P: SignUp
    P-->>C: UserConfirmed=false (UNCONFIRMED)
    Note over P: real app: emails a 6-digit code here.<br/>We use AdminConfirmSignUp instead so the<br/>demo needs no inbox.
    C->>P: AdminConfirmSignUp
    P-->>C: confirmed ✅

    U->>C: sign in (email + password)
    C->>P: InitiateAuth (USER_PASSWORD_AUTH)
    P-->>C: ID token + Access token + Refresh token

    Note over U,P: --- demo 2: turn on TOTP MFA ---
    C->>P: AssociateSoftwareToken (using the access token)
    P-->>C: TOTP secret (base32)
    U->>U: oathtool generates a 6-digit code<br/>(stand-in for an authenticator app)
    C->>P: VerifySoftwareToken(code)
    P-->>C: SUCCESS — device registered
    C->>P: SetUserMFAPreference(TOTP enabled+preferred)

    U->>C: sign in again
    C->>P: InitiateAuth (USER_PASSWORD_AUTH)
    P-->>C: Challenge: SOFTWARE_TOKEN_MFA (no tokens yet!)
    U->>U: wait for the next 30s TOTP window<br/>(a code can't be reused)
    C->>P: RespondToAuthChallenge(fresh code)
    P-->>C: ID token + Access token + Refresh token 🎉
```

---

## Recording outline (suggested beats)

1. Whiteboard the one-liner: *User Pool = who you are; Identity Pool = what you can do.*
2. `terraform apply`, then open the pool in the console to show it's a real directory.
3. Run demo 1. Pause on the decoded ID vs access token — contrast `token_use`.
4. Run demo 2. Land the point: MFA = sign-in becomes a two-step challenge.
5. Tease module 02: "the browser does all of this for you — let's see it."

---

## Going further (Essentials-tier features, $0 under free tier)

These are configured on the pool but best *demoed* in the browser (module 02), so we
don't deploy them by default. Drop-in Terraform if you want to explore:

```hcl
# Passwordless / choice-based sign-in: let users pick how they authenticate.
sign_in_policy {
  allowed_first_auth_factors = ["PASSWORD", "EMAIL_OTP", "WEB_AUTHN"]
}

# Passkeys (WebAuthn / FIDO2). relying_party_id must match your domain.
web_authn_configuration {
  relying_party_id  = "example.com"
  user_verification = "preferred"
}
```

`EMAIL_OTP` sends codes via email (Cognito default sender for testing, SES for
production — SES bills). `WEB_AUTHN` needs a real domain + the Managed Login UI to
register a passkey, which is why module 02 is the place to try it.

---

## Destroy

```bash
terraform destroy
```

Removes the pool (and every test user inside it) and the client. Nothing else was
created. If you also built later modules, **destroy them first** (`04 → 03 → 02 → 01`).
