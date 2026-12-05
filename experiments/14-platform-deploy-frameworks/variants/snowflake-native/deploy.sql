-- Deployed with: EXECUTE IMMEDIATE FROM @exp_repo/... USING (env => 'dev')
-- {{ env }} is filled in by Snowflake's Jinja templating at deploy time.
CREATE DATABASE IF NOT EXISTS exp_14_{{ env }};

CREATE SCHEMA IF NOT EXISTS exp_14_{{ env }}.core;

CREATE OR ALTER TABLE exp_14_{{ env }}.core.raw_orders (
    order_id NUMBER,
    order_amount NUMBER(12, 2),
    order_status VARCHAR,
    ordered_at TIMESTAMP_NTZ
);

CREATE OR ALTER TABLE exp_14_{{ env }}.core.daily_revenue (
    order_date DATE,
    net_revenue NUMBER(14, 2)
);

CREATE OR ALTER TASK exp_14_{{ env }}.core.refresh_daily_revenue
    WAREHOUSE = exp_wh
    SCHEDULE = 'USING CRON 0 6 * * * UTC'
AS
    INSERT OVERWRITE INTO exp_14_{{ env }}.core.daily_revenue
    SELECT
        CAST(DATE_TRUNC('day', ordered_at) AS DATE) AS order_date,
        SUM(order_amount) AS net_revenue
    FROM exp_14_{{ env }}.core.raw_orders
    WHERE order_status = 'completed'
    GROUP BY 1;
