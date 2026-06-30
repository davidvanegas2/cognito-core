# Cognito Core — a hands-on AWS Cognito workshop

A Terraform-driven, build-it-yourself tour of **Amazon Cognito**, structured as four
independent lessons that each deploy cleanly, can be demonstrated live, and tear down
to **$0**. Written for an experienced AWS engineer who is new to Cognito specifically —
so it explains the *why* behind each Cognito concept rather than re-teaching IAM,
Lambda, or networking.

Each module doubles as a video-script outline: the module READMEs walk the concept,
the Terraform, and a runnable demo in the order you'd record them.

> **Currency note (2026):** This workshop uses current Cognito features and avoids
> deprecated ones. It defaults pools to the **Essentials** feature tier (the modern
> default), teaches **Managed Login** rather than the classic Hosted UI, uses **TOTP**
> for MFA (not SMS-only), uses the **`ALLOW_*` auth-flow** names, and uses the **V2**
> pre-token-generation trigger. Legacy options are mentioned only as context.

---

## What you'll build

| # | Module | Cognito concept | You'll be able to… |
|---|--------|-----------------|--------------------|
| 01 | [`user-pool-basics`](modules/01-user-pool-basics/) | **User Pools, app clients, auth flows, tokens, TOTP MFA** | Sign a user up, confirm them, sign in, read the ID/access/refresh tokens, and add TOTP MFA — all from the CLI. |
| 02 | [`hosted-ui-oauth`](modules/02-hosted-ui-oauth/) | **Managed Login (Hosted UI), OAuth2 authorization-code + PKCE** | Stand up Cognito's hosted sign-in page and complete a real browser login that returns tokens. |
| 03 | [`lambda-triggers`](modules/03-lambda-triggers/) | **Pre sign-up, Post confirmation, Pre token generation** | Gatekeep sign-ups by email domain, auto-provision a user record in DynamoDB, and inject custom claims into tokens. |
| 04 | [`identity-pools`](modules/04-identity-pools/) | **Identity Pools — federated AWS credentials** | Trade a Cognito login for real, short-lived AWS credentials scoped to *that user's own* S3 prefix. |

The lessons are **cumulative**: 02–04 read module 01's user pool via Terraform remote
state. Deploy in order; **destroy in reverse**.

---

## Prerequisites

- **An AWS account you control** — use a personal / sandbox account, not production.
  Standard AWS credential chain applies (env vars, `aws configure`, SSO). The IAM
  principal you run as needs permissions for Cognito, IAM (role creation), Lambda,
  DynamoDB, and S3.
- **Terraform ≥ 1.13** (`.terraform-version` pins 1.13.1 for `tfenv` users).
- **AWS CLI v2.**
- **Python 3.13** (Lambda runtime + a couple of demo scripts; only the stdlib + the
  preinstalled `boto3`/`requests` patterns are used — no pip installs required for the
  CLI demos, see each module).
- **`jq`** — used throughout to read JSON/decode tokens.
- **`oathtool`** — *only* for the TOTP MFA demo in module 01
  (`brew install oath-toolkit` / `apt-get install oathtool`).

Run the preflight check once:

```bash
./scripts/preflight.sh
```

It verifies tooling + credentials and prints the cost reminder. It changes nothing.

---

## 🎯 Targeting the right account

`terraform apply` deploys to whatever account the AWS credential chain resolves to —
silently. Before applying, make that explicit so you never deploy into a work/client
account by accident.

**1. Confirm what you're pointed at (ground truth, from AWS — not a config guess):**

```bash
export AWS_PROFILE=my-personal-sso     # the profile for your personal account
aws sso login --profile "$AWS_PROFILE" # if it's an IAM Identity Center / SSO profile
aws sts get-caller-identity            # prints the real Account / Arn — eyeball the Account
```

> Tip: for an SSO profile, the account is also written in `~/.aws/config` as
> `sso_account_id`. But `get-caller-identity` is the definitive check — it asks AWS.

**2. Turn on the account guard (recommended).** Every module's provider reads two
optional variables. Set them once as env vars and they apply to all four modules:

```bash
export TF_VAR_aws_profile=my-personal-sso       # provider uses this profile explicitly
export TF_VAR_expected_account_id=123456789012  # your personal account's 12-digit ID
```

With `expected_account_id` set, Terraform calls `allowed_account_ids` under the hood and
**hard-fails `plan`/`apply` if the resolved credentials belong to any other account** —
turning a silent mis-deploy into a loud error. `preflight.sh` makes the same check up
front and prints `Account matches ✓` (or aborts). Both default to off (`null`) so the
repo still clones-and-runs without configuration.

You can also pin them per module in `terraform.tfvars` instead of env vars — see each
module's `terraform.tfvars.example`.

**Why this matters here:** a typical machine has several profiles (personal + client +
prod). The guard ensures *this* workshop only ever lands in the one account you named.

---

## Setup & suggested teaching order

First, point at the right account (see the section above):

```bash
export AWS_PROFILE=my-personal-sso              # and: aws sso login --profile "$AWS_PROFILE"
export TF_VAR_aws_profile=my-personal-sso
export TF_VAR_expected_account_id=123456789012  # the guard — Terraform refuses any other account
./scripts/preflight.sh                          # confirms "Account matches ✓"
```

Then work one module at a time, in numeric order. Inside each module:

```bash
cd modules/01-user-pool-basics
cp terraform.tfvars.example terraform.tfvars   # tweak region / project_name if you like
terraform init
terraform apply                                # review the plan, then 'yes'
# …follow the module README's demo section…
```

Then move to `02`, `03`, `04`. Module READMEs note exactly which outputs they consume
from earlier modules, so you'll always know what must already be applied.

**Recommended recording arc:** 01 establishes the mental model (pool vs. client vs.
token). 02 makes auth visible in a browser. 03 shows Cognito as an extensible platform.
04 is the payoff — Cognito as an *identity broker* for raw AWS access.

---

## 💰 Cost model — and why this stays free

| Resource | Cost in this workshop |
|----------|-----------------------|
| Cognito **User Pool** (Essentials tier) | **Free.** 10,000 monthly active users (MAU) free *per month, perpetually* — does not expire after 12 months. A handful of test users is $0. |
| Cognito **Identity Pool** | **Free**, always. |
| **Lambda** triggers | Free tier = 1M requests/mo. A few sign-ins is $0. |
| **DynamoDB** (module 03) | Created **on-demand (`PAY_PER_REQUEST`)** — no provisioned/always-on capacity. A few items is $0. |
| **S3** (module 04) | A few tiny objects — well within free tier. |
| **TOTP MFA** | Free. |

**Things that *do* cost money — and which this workshop deliberately avoids deploying:**

- **The Plus feature tier** (threat protection / adaptive auth / advanced security).
  It has **no free MAU allowance** — every user bills. We never enable it; it's only
  described where relevant. **Do not switch `user_pool_tier` to `PLUS`.**
- **SMS** delivery (MFA or OTP) — billed through **Amazon SNS**, and the SMS sandbox
  has caveats. We use TOTP instead.
- **Bulk email** — Cognito's default email sender is free but capped (~50/day) and is
  for testing only; production email goes through **Amazon SES** (billed). We stay on
  the default sender and use admin-confirm in demos so no email is even required.
- **MAU over 10,000**, or **SAML/OIDC federation over 50 MAU** — not something a
  solo workshop will hit, but noted for completeness.

> **Net:** if you stay on Essentials, keep a few test users, and destroy when done,
> this workshop costs **nothing**.

---

## 🧹 Cleanup — read this before you walk away

**Destroy in REVERSE order: `04 → 03 → 02 → 01`.** Later modules depend on the user
pool from module 01; tearing 01 down first orphans the dependents.

```bash
# from the repo root
for m in 04-identity-pools 03-lambda-triggers 02-hosted-ui-oauth 01-user-pool-basics; do
  echo "==> destroying $m"
  terraform -chdir="modules/$m" destroy -auto-approve
done
```

(There is also a `make destroy-all` if you prefer — see [`Makefile`](Makefile).)

**Specific orphan risks to verify afterward:**

- **Hosted UI / Managed Login domain** (module 02) — a user-pool domain is a distinct
  resource. `terraform destroy` removes it, but if you ever created one by hand in the
  console, delete it too: a pool won't delete while it owns a domain. There is also one
  domain prefix per pool, so a leftover domain blocks re-creating the lesson.
- **S3 bucket** (module 04) — declared with `force_destroy = true`, so `destroy` empties
  and removes it even if the demo wrote objects. No manual emptying needed.
- **Test users** — live inside the user pool and are deleted with it (module 01).
- **Generated `01.auto.tfvars`** — module 03 writes this into module 01 to wire up the
  Lambda triggers (explained in module 03's README). It's git-ignored; deleting it and
  re-applying module 01 detaches the triggers. Destroying 03 then 01 cleans everything.

After the loop, glance at the Cognito console (User Pools **and** Identity Pools) and
confirm nothing remains. Re-running `terraform plan` in any module should show no
resources.

---

## Repo layout

```
cognito-core/
├── README.md                  ← you are here
├── Makefile                   ← convenience targets (init/apply/destroy per module)
├── scripts/
│   ├── preflight.sh           ← one-time environment + credential check
│   └── lib.sh                 ← shared bash helpers for demo scripts
└── modules/
    ├── 01-user-pool-basics/   ← start here
    ├── 02-hosted-ui-oauth/
    ├── 03-lambda-triggers/
    └── 04-identity-pools/
```

Every module is self-describing: `main.tf` / `variables.tf` / `outputs.tf`,
a `versions.tf`, a `terraform.tfvars.example`, a teaching `README.md`, and a `demo/`
folder with the runnable exercise for that lesson.

---

## A note on state

Each module uses a **local** Terraform backend (state in the module folder). That's
deliberate for a teaching repo: no S3 bucket or DynamoDB lock table to provision (or
forget to delete), and you can read another module's outputs directly. Modules 02–04
consume module 01 via:

```hcl
data "terraform_remote_state" "base" {
  backend = "local"
  config  = { path = "../01-user-pool-basics/terraform.tfstate" }
}
```

For real multi-person infrastructure you'd use a remote backend with locking — that's
out of scope here and would add cost.
