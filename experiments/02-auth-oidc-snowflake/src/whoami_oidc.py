"""Log in to Snowflake with a GitHub OIDC token (workload identity federation). No secret involved."""
import os
from pathlib import Path

import snowflake.connector

conn = snowflake.connector.connect(
    account=os.environ["SNOWFLAKE_ACCOUNT"],
    authenticator="WORKLOAD_IDENTITY",
    workload_identity_provider="OIDC",
    token=Path(os.environ["OIDC_TOKEN_FILE"]).read_text().strip(),
    role="DEPLOYER",
    warehouse="EXP_WH",
)
print(conn.cursor().execute("SELECT CURRENT_USER(), CURRENT_ROLE()").fetchone())
