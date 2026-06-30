# Module 03 — Lambda Triggers

> **Lesson goal:** treat Cognito as an extensible platform. Hook custom code into the
> auth lifecycle to gatekeep sign-ups, auto-provision user records, and enrich tokens
> with custom claims.
>
> **Depends on:** module 01 (reads its pool via remote state, and writes back to it to
> attach the triggers). Apply 01 first.

---

## The "why" — concepts before code

A **Lambda trigger** is a function Cognito invokes **synchronously** at a specific point
in the auth flow. Cognito sends an event, your function returns a (possibly mutated)
event, and Cognito continues. Because it's synchronous, raising an exception can *abort*
the operation — that's how gatekeeping works.

> **Real-life analogy.** Picture the hotel front desk again, but now it's a **franchise**
> that lets you bolt on your own staff at specific checkpoints: someone standing at the
> door who checks ID *before* anyone is allowed to start checking in (Pre Sign-up),
> someone in the back office who files a copy of every confirmed reservation into your
> own ledger (Post Confirmation), and someone who stamps extra permissions onto the
> wristband right before it's handed over (Pre Token Generation). The front desk still
> runs the show — your staff just intercepts specific moments.

There are ~11 trigger points. We build the three highest-value ones, each illustrating a
different real use case:

| Trigger | Fires | Real use case here |
|---------|-------|--------------------|
| **Pre Sign-up** | before the user is created | **Gatekeeping** — reject emails outside an allowlist; **auto-confirm** trusted users so they skip the email-code step. |
| **Post Confirmation** | after the user is confirmed | **Auto-provisioning** — create the user's profile row in DynamoDB. |
| **Pre Token Generation** | before tokens are issued | **Custom claims** — stamp `tenant` / `app_role` into the tokens so your APIs can authorize without a DB lookup. |

```mermaid
sequenceDiagram
    actor U as User
    participant P as User Pool
    participant L1 as λ Pre Sign-up
    participant L2 as λ Post Confirmation
    participant DDB as DynamoDB<br/>(users table)
    participant L3 as λ Pre Token Generation

    U->>P: SignUp(email, password)
    P->>L1: invoke (request.userAttributes)
    alt email domain not allowed
        L1-->>P: raise exception
        P-->>U: ❌ Sign-up denied (Lambda's message)
    else email domain allowed
        L1-->>P: response.autoConfirmUser = true
        P-->>U: ✅ user created + auto-confirmed

        P->>L2: invoke (confirmed user's attributes)
        L2->>DDB: PutItem {sub, email, source, created_at}
        L2-->>P: return event (no error = continue)

        U->>P: InitiateAuth (sign in)
        P->>L3: invoke (V2_0: idToken + accessToken context)
        L3-->>P: claimsAndScopeOverrideDetails<br/>{tenant, app_role} for BOTH tokens
        P-->>U: ID token + Access token<br/>(now carrying tenant/app_role)
    end
```

**The event/response contract** (Pre Sign-up example): Cognito sends
`request.userAttributes`; your function sets `response.autoConfirmUser` /
`response.autoVerifyEmail` and returns the event. Other triggers have their own response
shapes — see the comments in each `src/*/index.py`.

**Why Pre Token Generation V2?** The trigger has versions. **V1** can only modify the
**ID token**. **V2** can modify the **ID token *and* the access token** (and OAuth
scopes). Your APIs authorize on the *access* token, so that's usually where you want
authorization claims — hence we set `lambda_version = "V2_0"` on the pool and use the
`claimsAndScopeOverrideDetails` response shape. (There's also a V3 that extends this to
machine-to-machine tokens — out of scope here.)

**How a trigger is permitted to run.** Cognito needs permission to invoke your function.
That's a resource-based policy on the Lambda (`aws_lambda_permission`) with
`principal = "cognito-idp.amazonaws.com"` and `source_arn = <user pool ARN>` — scoped so
only *this* pool can invoke it.

**The other 8 triggers** (not built here, but know they exist): Pre/Post Authentication;
the custom-auth trio (Define / Create / Verify Auth Challenge) for passwordless or
CAPTCHA flows; User Migration (import users from a legacy store on first login); Custom
Message (customize verification emails/SMS); and the Custom Email/SMS Sender pair (route
delivery through your own provider/KMS).

---

## Wiring: a two-step apply (and why)

The user pool is owned by **module 01's** Terraform state. To avoid splitting ownership
of the pool across two modules (which causes drift and destroy-order pain), module 03
does **not** attach the triggers directly. Instead:

1. `terraform apply` here builds the Lambdas, the DynamoDB table, the IAM roles, the
   invoke permissions — and writes their ARNs into a generated file:
   `../01-user-pool-basics/01.auto.tfvars`.
2. You **re-apply module 01**. Terraform auto-loads `*.auto.tfvars`, so the
   `pre_sign_up_lambda_arn` / `post_confirmation_lambda_arn` /
   `pre_token_generation_lambda_arn` variables become non-null, and module 01's
   `dynamic "lambda_config"` block attaches the triggers to the pool.

This is an honest, real-world demonstration of composing Terraform configurations — and
it keeps a single owner per resource. (The generated file is git-ignored; deleting it and
re-applying 01 cleanly *detaches* the triggers.)

```mermaid
flowchart LR
    subgraph M03["module 03 (this module)"]
        TF03["terraform apply"] --> Build["Lambdas + IAM roles +\nDynamoDB table + invoke perms"]
        Build --> Gen["writes ARNs to\n../01-user-pool-basics/01.auto.tfvars"]
    end

    subgraph M01["module 01 (owns the pool)"]
        AutoVars["01.auto.tfvars\n(generated, git-ignored)"] --> TF01["terraform apply\n(auto-loads *.auto.tfvars)"]
        TF01 --> Attach["dynamic lambda_config block\nattaches the 3 ARNs to the pool"]
    end

    Gen -.->|"file lands here"| AutoVars
```

Why not let module 03 attach the triggers itself? Because that would mean **two
Terraform configurations fighting over the same `aws_cognito_user_pool` resource** —
the classic split-ownership trap. Generating a file that module 01 *chooses* to read
keeps one module per resource, at the cost of an explicit two-step apply.

---

## Deploy

```bash
cp terraform.tfvars.example terraform.tfvars      # defaults are fine
terraform init
terraform apply                                    # builds Lambdas + table, writes 01.auto.tfvars

# Step 2 — attach the triggers to the pool:
terraform -chdir=../01-user-pool-basics apply      # picks up 01.auto.tfvars
```

Free-tier: three tiny Lambdas (1M free requests/mo) + an **on-demand** DynamoDB table
(no idle cost) + CloudWatch Logs with 7-day retention.

---

## Demo

> Use *fresh* email addresses each run (Cognito rejects duplicate usernames). The
> scripts default to `alice@example.com` (allowed) and `mallory@evil.test` (blocked).

```bash
cd demo
./01_presignup_allow_deny.sh      # allowed -> auto-confirmed; blocked -> rejected with the Lambda's message
./02_verify_provisioning.sh       # read the auto-created profile row from DynamoDB
./03_inspect_custom_claims.sh     # sign in; see tenant/app_role in BOTH ID and access tokens
```

Want to see role logic change? Sign up `admin@example.com` (allowed domain, local part
starts with `admin`) and run `./03_inspect_custom_claims.sh admin@example.com` — the V2
trigger stamps `app_role=admin`.

---

## Recording outline (suggested beats)

1. Diagram the lifecycle and drop the three triggers onto it (sign-up → confirm → token).
2. `terraform apply`, then **the re-apply of module 01** — narrate *why* (single owner).
3. Demo 1: live rejection of the blocked domain is the money shot.
4. Demo 2: "no app code wrote this row — the trigger did."
5. Demo 3: contrast V1 vs V2 by pointing at the claim in the **access** token.

---

## Destroy

Order matters — detach the triggers from the pool **before** deleting the functions, or
module 01 will hold ARNs that no longer exist:

```bash
# 1) remove the generated wiring and re-apply 01 to DETACH the triggers
rm -f ../01-user-pool-basics/01.auto.tfvars
terraform -chdir=../01-user-pool-basics apply

# 2) now destroy this module (Lambdas, table, roles, log groups)
terraform destroy
```

`terraform destroy` here also deletes the generated `01.auto.tfvars` it created. The
DynamoDB table (and its rows) and the CloudWatch log groups go with it. Remember the
global order: **04 → 03 → 02 → 01**.
