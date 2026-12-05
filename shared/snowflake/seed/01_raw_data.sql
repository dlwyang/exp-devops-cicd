-- Seed the "production" raw layer used by exp 05, 06, 07 and 13.
-- Run as DEPLOYER: snow sql -c exp -f shared/snowflake/seed/01_raw_data.sql
-- Re-running replaces the data (fixed seeds, so the shape stays the same).
CREATE SCHEMA IF NOT EXISTS analytics_prod.raw;

CREATE OR REPLACE TABLE analytics_prod.raw.customers AS
SELECT
    'C' || LPAD(TO_VARCHAR(SEQ4() + 1), 4, '0') AS customer_id,
    'Customer ' || TO_VARCHAR(SEQ4() + 1) AS customer_name,
    CAST(ARRAY_CONSTRUCT('SG', 'MY', 'ID', 'AU')[UNIFORM(0, 3, RANDOM(11))] AS VARCHAR) AS country,
    DATEADD(DAY, -UNIFORM(30, 720, RANDOM(12)), CURRENT_DATE()) AS signed_up_at
FROM TABLE(GENERATOR(ROWCOUNT => 200));

CREATE OR REPLACE TABLE analytics_prod.raw.orders AS
SELECT
    SEQ4() + 1 AS order_id,
    'C' || LPAD(TO_VARCHAR(UNIFORM(1, 200, RANDOM(21))), 4, '0') AS customer_id,
    CAST(
        ARRAY_CONSTRUCT('completed', 'completed', 'completed', 'refunded', 'cancelled')[
            UNIFORM(0, 4, RANDOM(22))
        ] AS VARCHAR
    ) AS order_status,
    CAST(UNIFORM(500, 50000, RANDOM(23)) / 100 AS NUMBER(12, 2)) AS order_amount,
    CAST(
        DATEADD(MINUTE, -UNIFORM(0, 129600, RANDOM(24)), CURRENT_TIMESTAMP()) AS TIMESTAMP_NTZ
    ) AS ordered_at,
    CAST(CURRENT_TIMESTAMP() AS TIMESTAMP_NTZ) AS loaded_at
FROM TABLE(GENERATOR(ROWCOUNT => 5000));

SELECT
    'customers' AS table_name,
    COUNT(*) AS row_count
FROM analytics_prod.raw.customers
UNION ALL
SELECT
    'orders' AS table_name,
    COUNT(*) AS row_count
FROM analytics_prod.raw.orders;
