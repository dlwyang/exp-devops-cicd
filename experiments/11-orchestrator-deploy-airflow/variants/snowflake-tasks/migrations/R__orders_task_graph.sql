-- Scheduling as code: a two-task graph deployed like any other schema change.
-- Repeatable: re-runs whenever this file changes.
CREATE SCHEMA IF NOT EXISTS core;

CREATE OR ALTER TABLE core.daily_revenue (
    order_date DATE,
    net_revenue NUMBER(14, 2)
);

CREATE OR ALTER TABLE core.refresh_log (
    refreshed_at TIMESTAMP_NTZ,
    row_count NUMBER
);

-- Root task: owns the schedule
CREATE OR ALTER TASK core.refresh_daily_revenue
    WAREHOUSE = exp_wh
    SCHEDULE = 'USING CRON 0 6 * * * UTC'
AS
    INSERT OVERWRITE INTO core.daily_revenue
    SELECT
        CAST(DATE_TRUNC('day', ordered_at) AS DATE) AS order_date,
        SUM(CASE WHEN order_status = 'completed' THEN order_amount ELSE 0 END) AS net_revenue
    FROM analytics_prod.raw.orders
    GROUP BY 1;

-- Child task: runs after the root succeeds
CREATE OR ALTER TASK core.log_refresh
    WAREHOUSE = exp_wh
    AFTER core.refresh_daily_revenue
AS
    INSERT INTO core.refresh_log
    SELECT
        CAST(CURRENT_TIMESTAMP() AS TIMESTAMP_NTZ) AS refreshed_at,
        COUNT(*) AS row_count
    FROM core.daily_revenue;
