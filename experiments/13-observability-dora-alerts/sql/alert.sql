-- The same freshness check, living next to the data. Run as DEPLOYER.
CREATE DATABASE IF NOT EXISTS exp_13;
CREATE SCHEMA IF NOT EXISTS exp_13.ops;

CREATE TABLE IF NOT EXISTS exp_13.ops.incidents (
    raised_at TIMESTAMP_NTZ,
    source VARCHAR,
    detail VARCHAR
);

CREATE OR REPLACE ALERT exp_13.ops.orders_freshness
    WAREHOUSE = exp_wh
    SCHEDULE = '60 MINUTE'
IF (EXISTS (
    SELECT 1
    FROM analytics_prod.raw.orders
    HAVING MAX(loaded_at) < DATEADD('hour', -2, CAST(CURRENT_TIMESTAMP() AS TIMESTAMP_NTZ))
))
THEN
    INSERT INTO exp_13.ops.incidents
    SELECT
        CAST(CURRENT_TIMESTAMP() AS TIMESTAMP_NTZ) AS raised_at,
        'snowflake_alert' AS source,
        'orders older than 2 hours' AS detail;
