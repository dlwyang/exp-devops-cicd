-- Write-Audit-Publish by hand. Run step by step in Snowsight as DEPLOYER.
CREATE DATABASE IF NOT EXISTS exp_07;
CREATE SCHEMA IF NOT EXISTS exp_07.audit;
CREATE SCHEMA IF NOT EXISTS exp_07.published;

-- Current published version (pretend this is what dashboards read)
CREATE TABLE IF NOT EXISTS exp_07.published.daily_revenue AS
SELECT
    CAST(DATE_TRUNC('day', ordered_at) AS DATE) AS order_date,
    SUM(CASE WHEN order_status = 'completed' THEN order_amount ELSE 0 END) AS net_revenue
FROM analytics_prod.raw.orders
GROUP BY 1;

-- 1. WRITE the new version somewhere nobody reads
CREATE OR REPLACE TABLE exp_07.audit.daily_revenue AS
SELECT
    CAST(DATE_TRUNC('day', ordered_at) AS DATE) AS order_date,
    SUM(CASE WHEN order_status = 'completed' THEN order_amount ELSE 0 END) AS net_revenue
FROM analytics_prod.raw.orders
GROUP BY 1;

-- 2. AUDIT: every query must return zero rows before you publish
SELECT order_date FROM exp_07.audit.daily_revenue
GROUP BY 1
HAVING COUNT(*) > 1;

SELECT order_date FROM exp_07.audit.daily_revenue
WHERE net_revenue < 0 OR order_date IS NULL;

-- 3. PUBLISH: atomic. Run it again to roll back.
ALTER TABLE exp_07.audit.daily_revenue SWAP WITH exp_07.published.daily_revenue;
