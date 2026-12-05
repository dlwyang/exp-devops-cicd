"""Exit 1 if raw orders are older than the freshness SLA. Used by the exp13 workflow."""
import os
import sys

import snowflake.connector

SLA_HOURS = float(os.environ.get("FRESHNESS_SLA_HOURS", "2"))

conn = snowflake.connector.connect(
    connection_name=os.environ.get("SNOWFLAKE_DEFAULT_CONNECTION_NAME", "exp"),
)
(lag_minutes,) = conn.cursor().execute(
    "SELECT DATEDIFF('minute', MAX(loaded_at), CAST(CURRENT_TIMESTAMP() AS TIMESTAMP_NTZ)) "
    "FROM ANALYTICS_PROD.RAW.ORDERS"
).fetchone()

lag_hours = lag_minutes / 60
print(f"orders lag: {lag_hours:.1f} h (SLA {SLA_HOURS:g} h)")
if lag_hours > SLA_HOURS:
    sys.exit(f"BREACH: orders are {lag_hours:.1f} h old, SLA is {SLA_HOURS:g} h")
print("OK")
