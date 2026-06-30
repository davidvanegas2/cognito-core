"""Pre Sign-up Lambda trigger.

Runs synchronously *before* Cognito creates the user, on every self-service
sign-up. Two real-world jobs demonstrated here:

  1. GATEKEEPING — only allow sign-ups from an approved email domain. Raising an
     exception aborts the sign-up and surfaces the message to the caller.
  2. FRICTIONLESS ONBOARDING — auto-confirm the user and auto-verify their email
     so no confirmation-code step is needed. (Great for trusted internal tools;
     for public apps you'd usually keep verification on.)

Event contract (relevant fields):
  request.userAttributes.email      -> the email being registered
  response.autoConfirmUser  (bool)  -> skip the CONFIRMED step
  response.autoVerifyEmail  (bool)  -> mark email as verified
Return the (mutated) event object.
"""
import os

# Set by Terraform. Comma-separated list, e.g. "example.com,acme.test".
ALLOWED_DOMAINS = [
    d.strip().lower()
    for d in os.environ.get("ALLOWED_EMAIL_DOMAINS", "example.com").split(",")
    if d.strip()
]


def handler(event, context):
    attributes = event["request"].get("userAttributes", {})
    email = (attributes.get("email") or "").lower()
    domain = email.split("@")[-1] if "@" in email else ""

    # 1) Gatekeeping: reject anything outside the allowlist.
    if domain not in ALLOWED_DOMAINS:
        # The raised message is returned to the sign-up caller verbatim.
        raise Exception(
            f"Sign-up denied: '{domain or email}' is not an approved email domain. "
            f"Allowed: {', '.join(ALLOWED_DOMAINS)}"
        )

    # 2) Frictionless onboarding for the trusted domain.
    event["response"]["autoConfirmUser"] = True
    event["response"]["autoVerifyEmail"] = True

    print(f"pre-signup: approved {email} (domain={domain}); auto-confirmed + verified")
    return event
