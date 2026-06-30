"""Pre Token Generation Lambda trigger — VERSION 2 (V2_0).

Runs just before Cognito issues tokens, on every sign-in / token refresh. Lets
you ENRICH tokens with custom claims your APIs can authorize on, without storing
that logic in every client.

Why V2 (not V1)?
  - V1 can only modify the ID token.
  - V2 can customize BOTH the ID token and the ACCESS token (and add/suppress
    OAuth scopes). Since access tokens are what your APIs validate, putting
    authorization claims there is usually what you actually want. We configure
    `lambda_version = "V2_0"` on the pool to get this contract.

What we add here (a multi-tenant pattern): derive a `tenant` and a `role` from
the user's email domain and stamp them into both tokens. A real system might
look these up in DynamoDB instead — the mechanism is identical.

V2 response shape:
  response.claimsAndScopeOverrideDetails = {
    "idTokenGeneration":     {"claimsToAddOrOverride": {...}, "claimsToSuppress": [...]},
    "accessTokenGeneration": {"claimsToAddOrOverride": {...}, "scopesToAdd": [...]},
    "groupOverrideDetails":  {...},
  }
"""


def derive_tenant_and_role(email: str):
    domain = email.split("@")[-1].lower() if "@" in email else "unknown"
    tenant = domain.split(".")[0] if domain != "unknown" else "unknown"
    # Toy rule: anyone with an "admin+" local part is an admin, else member.
    local = email.split("@")[0].lower()
    role = "admin" if local.startswith("admin") else "member"
    return tenant, role


def handler(event, context):
    attrs = event["request"].get("userAttributes", {})
    email = attrs.get("email", "")
    tenant, role = derive_tenant_and_role(email)

    custom_claims = {
        "tenant": tenant,
        "app_role": role,  # avoid the reserved "role" name; prefix custom claims
    }

    event["response"]["claimsAndScopeOverrideDetails"] = {
        # Put identity-flavored context in the ID token (for the frontend).
        "idTokenGeneration": {
            "claimsToAddOrOverride": custom_claims,
        },
        # Put authorization context in the ACCESS token (for your APIs).
        "accessTokenGeneration": {
            "claimsToAddOrOverride": custom_claims,
        },
    }

    print(f"pre-token-gen(V2): {email} -> tenant={tenant}, app_role={role} (ID + access tokens)")
    return event
