-- Blue (current prod), a BI consumer layer, and a consumer role.
CREATE DATABASE IF NOT EXISTS exp_09;
CREATE SCHEMA IF NOT EXISTS exp_09.analytics;
CREATE SCHEMA IF NOT EXISTS exp_09.bi;

CREATE OR REPLACE TABLE exp_09.analytics.fct_orders AS
SELECT
    order_id,
    customer_id,
    order_status,
    order_amount,
    ordered_at
FROM analytics_prod.raw.orders;

-- Two consumer views: one with SELECT *, one with an explicit column list
-- SELECT * is deliberate here: this is the view the lab breaks.
CREATE OR REPLACE VIEW exp_09.bi.orders_star AS
SELECT * FROM exp_09.analytics.fct_orders;  -- noqa: AM04

CREATE OR REPLACE VIEW exp_09.bi.orders_explicit AS
SELECT
    order_id,
    order_status,
    order_amount
FROM exp_09.analytics.fct_orders;

-- A consumer role (database role, so DEPLOYER can create it)
CREATE DATABASE ROLE IF NOT EXISTS exp_09.reporter;
GRANT USAGE ON SCHEMA exp_09.analytics TO DATABASE ROLE exp_09.reporter;
GRANT SELECT ON ALL TABLES IN SCHEMA exp_09.analytics TO DATABASE ROLE exp_09.reporter;
