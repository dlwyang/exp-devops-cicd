"""Verify a GitHub OIDC token the way Snowflake does: signature, issuer, audience, subject."""
import os
import sys
from pathlib import Path

import jwt
from jwt import PyJWKClient

ISSUER = "https://token.actions.githubusercontent.com"
AUDIENCE = "snowflakecomputing.com"

token = Path(sys.argv[1]).read_text().strip()
key = PyJWKClient(f"{ISSUER}/.well-known/jwks").get_signing_key_from_jwt(token).key
claims = jwt.decode(token, key, algorithms=["RS256"], audience=AUDIENCE, issuer=ISSUER)

print({k: claims.get(k) for k in ("sub", "ref", "environment", "repository", "run_id")})

expected = os.environ["EXPECTED_SUB"]
if claims["sub"] != expected:
    sys.exit(f"REJECTED: sub={claims['sub']!r} does not match trust policy {expected!r}")
print("ACCEPTED: token matches the trust policy")
