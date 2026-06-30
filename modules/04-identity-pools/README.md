# Module 04 — Identity Pools (federated AWS credentials)

> **Lesson goal:** the payoff. Turn a Cognito login into **real, short-lived AWS
> credentials** scoped — by IAM — to *that user's own* S3 prefix. This is Cognito as an
> identity broker for raw AWS access.
>
> **Depends on:** module 01 (reads its pool + client via remote state). Apply 01 first.
> (Module 03 is not required, but using a user created there is convenient.)

---

## The "why" — concepts before code

Back to the one-liner from module 01: **User Pool = who you are; Identity Pool = what AWS
access you get.** Modules 01–03 were all about the first half. This module is the second.

An **Identity Pool** (a.k.a. Cognito Federated Identities) takes a proof of identity — a
User Pool ID token, or a Google/Apple/SAML assertion — and exchanges it for **temporary
AWS credentials** from STS. Those credentials carry an **IAM role** you define, so the
user can call AWS services *directly* (S3, DynamoDB, etc.) with permissions you control,
**no backend in the request path**.

**The enhanced (simplified) flow** — what the demo uses:

```
  ID token ──(GetId)──────────────────────▶ IdentityId  (stable per user)
  ID token + IdentityId ──(GetCredentialsForIdentity)──▶ temporary AWS creds
  creds ──▶ call S3 / STS / … directly
```

(There's also a "basic/classic" flow — `GetOpenIdToken` → `AssumeRoleWithWebIdentity` —
where *you* call STS. The enhanced flow is the standard choice; it's fewer calls and
Cognito calls STS for you.)

**The trust policy is the whole lesson.** The authenticated role can only be assumed by
the Cognito Identity service, only for *this* identity pool, and only by *authenticated*
identities:

```json
{
  "Effect": "Allow",
  "Principal": { "Federated": "cognito-identity.amazonaws.com" },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals":            { "cognito-identity.amazonaws.com:aud": "<identity-pool-id>" },
    "ForAnyValue:StringLike":  { "cognito-identity.amazonaws.com:amr": "authenticated" }
  }
}
```

`aud` and `amr` are injected by Cognito at assume-time — a caller can't forge them.

**Per-user isolation via a policy variable.** The role's *permissions* policy uses the
IAM variable `${cognito-identity.amazonaws.com:sub}`, which resolves to the caller's own
IdentityId. So this single role lets every user read/write only
`s3://<bucket>/private/<their-own-id>/*` — isolation enforced by IAM, not application
code. (In Terraform we write it as `$${...}` so it passes through literally.)

**Cost.** Identity Pools are **free**. The temporary credentials and the tiny S3 bucket
are within free tier. (At real scale you'd pay normal STS/S3 rates, not Cognito.)

**Avoid the legacy bit.** *Cognito Sync* (cross-device dataset sync) is legacy — use AWS
AppSync for that today. This module doesn't touch it.

---

## What this module creates

- `aws_cognito_identity_pool.main` — trusts the module-01 app client; no guest access.
- `aws_iam_role.authenticated` — assumed via web identity; trust policy as above.
- `aws_iam_role_policy.authenticated_s3` — scoped S3 access to `private/<sub>/*` only.
- `aws_cognito_identity_pool_roles_attachment.main` — binds the role to the pool.
- `aws_s3_bucket.demo` (+ public-access block) — `force_destroy = true` so cleanup never
  leaves an orphaned, non-empty bucket.

---

## Deploy

```bash
cp terraform.tfvars.example terraform.tfvars   # no required vars
terraform init
terraform apply
```

---

## Demo — one login, scoped AWS access

You need a user who can sign in **without** an MFA challenge (the script uses
`USER_PASSWORD_AUTH` and expects tokens directly). The easiest path: a fresh user created
via module 03's allow/deny demo (e.g. `alice@example.com`), or any user from module 01 on
whom you did *not* enable TOTP.

```bash
cd demo
python3 get_aws_credentials.py alice@example.com 'Workshop#2026!'
```

You'll watch it: sign in → `GetId` → `GetCredentialsForIdentity` → `sts
get-caller-identity` (note the assumed-role ARN) → **write to its own prefix (allowed)**
→ **write to a foreign prefix (AccessDenied)**. That last contrast is the money shot:
same credentials, isolated by IAM.

> Uses `boto3` (ships with the AWS CLI; otherwise `pip install boto3`).

---

## Recording outline (suggested beats)

1. Re-draw the one-liner; point out we're finally on the right-hand side (AWS access).
2. Whiteboard the enhanced flow + the trust policy (`aud` / `amr`).
3. Run the demo. Pause on `sts get-caller-identity` — "these are real AWS creds."
4. The allowed-vs-denied S3 writes: "one role, per-user isolation, zero app code."
5. Wrap the series: User Pool authenticates; Identity Pool authorizes AWS access.

---

## Destroy

```bash
terraform destroy
```

`force_destroy` empties and removes the bucket (including any demo objects), and the
identity pool / role / attachment go with it. This is the **first** module to destroy in
the global order: **04 → 03 → 02 → 01.**
