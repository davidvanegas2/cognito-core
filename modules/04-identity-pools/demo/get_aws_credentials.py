#!/usr/bin/env python3
"""Trade a Cognito User Pool login for real AWS credentials, then prove the
per-user S3 scoping.

Flow (the Identity Pool "enhanced" flow):
  1. Sign in to the USER POOL  -> ID token (proof of identity).
  2. cognito-identity GetId     -> a stable IdentityId for this user.
  3. GetCredentialsForIdentity  -> temporary AWS creds (AccessKey/Secret/Token).
  4. Use those creds:
       - sts get-caller-identity      -> shows the assumed-role ARN.
       - put own object  private/<id>/hello.txt   -> ALLOWED.
       - put foreign object private/SOMEONE-ELSE/  -> AccessDenied (scoping works).

Reads config from module 01 (user pool) and module 04 (identity pool) outputs.
Uses boto3 (preinstalled with the AWS CLI; otherwise `pip install boto3`).

Usage:
    python3 get_aws_credentials.py [email] [password]
"""
import subprocess
import sys

import boto3
from botocore.exceptions import ClientError

HERE = __file__.rsplit("/", 1)[0]
MOD04 = HERE.rsplit("/", 1)[0]
MOD01 = f"{MOD04}/../01-user-pool-basics"


def tf_out(module_dir: str, name: str) -> str:
    r = subprocess.run(
        ["terraform", f"-chdir={module_dir}", "output", "-raw", name],
        capture_output=True, text=True,
    )
    if r.returncode != 0:
        sys.exit(f"could not read output '{name}' from {module_dir} — is it applied?\n{r.stderr}")
    return r.stdout.strip()


def main() -> int:
    email = sys.argv[1] if len(sys.argv) > 1 else "alice@example.com"
    password = sys.argv[2] if len(sys.argv) > 2 else "Workshop#2026!"

    region = tf_out(MOD01, "aws_region")
    client_id = tf_out(MOD01, "cli_client_id")
    identity_pool_id = tf_out(MOD04, "identity_pool_id")
    provider_name = tf_out(MOD04, "provider_name")
    bucket = tf_out(MOD04, "demo_bucket")

    idp = boto3.client("cognito-idp", region_name=region)
    identity = boto3.client("cognito-identity", region_name=region)

    print(f"▶ 1) Sign in to the user pool as {email}")
    auth = idp.initiate_auth(
        ClientId=client_id,
        AuthFlow="USER_PASSWORD_AUTH",
        AuthParameters={"USERNAME": email, "PASSWORD": password},
    )
    if "AuthenticationResult" not in auth:
        sys.exit(f"sign-in returned a challenge ({auth.get('ChallengeName')}); use a user without MFA")
    id_token = auth["AuthenticationResult"]["IdToken"]
    print("  ✓ got ID token\n")

    logins = {provider_name: id_token}

    print("▶ 2) GetId — exchange identity for a stable IdentityId")
    identity_id = identity.get_id(IdentityPoolId=identity_pool_id, Logins=logins)["IdentityId"]
    print(f"  ✓ IdentityId = {identity_id}\n")

    print("▶ 3) GetCredentialsForIdentity — mint temporary AWS credentials")
    creds = identity.get_credentials_for_identity(IdentityId=identity_id, Logins=logins)["Credentials"]
    print(f"  ✓ AccessKeyId = {creds['AccessKeyId']}  (expires {creds['Expiration']})\n")

    session = boto3.Session(
        aws_access_key_id=creds["AccessKeyId"],
        aws_secret_access_key=creds["SecretKey"],
        aws_session_token=creds["SessionToken"],
        region_name=region,
    )

    print("▶ 4a) sts get-caller-identity — who are these credentials?")
    who = session.client("sts").get_caller_identity()
    print(f"  ✓ Arn = {who['Arn']}")
    print("       ^ note the assumed-role + the IdentityId as the session name\n")

    s3 = session.client("s3")
    own_key = f"private/{identity_id}/hello.txt"
    print(f"▶ 4b) PUT own object: s3://{bucket}/{own_key}")
    try:
        s3.put_object(Bucket=bucket, Key=own_key, Body=b"hello from my scoped credentials")
        print("  ✓ ALLOWED — I can write to my own prefix\n")
    except ClientError as e:
        print(f"  ✗ unexpected denial: {e}\n")

    foreign_key = "private/some-other-user/secret.txt"
    print(f"▶ 4c) PUT foreign object: s3://{bucket}/{foreign_key}  (expect AccessDenied)")
    try:
        s3.put_object(Bucket=bucket, Key=foreign_key, Body=b"should fail")
        print("  ✗ UNEXPECTED: write succeeded — scoping is not working!\n")
    except ClientError as e:
        code = e.response["Error"]["Code"]
        print(f"  ✓ DENIED ({code}) — IAM scoped me to my own prefix via ${{cognito-identity:sub}} 🎉\n")

    print("Takeaway: the same login yields IAM-scoped AWS access with no backend")
    print("in the request path. The policy variable did the per-user isolation.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
