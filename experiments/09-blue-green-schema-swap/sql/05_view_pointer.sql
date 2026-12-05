-- Alternative: versioned schemas, consumers read a view that points at one of them.
CREATE SCHEMA IF NOT EXISTS exp_09.v_20261201;
CREATE SCHEMA IF NOT EXISTS exp_09.v_20261205;
CREATE SCHEMA IF NOT EXISTS exp_09.serve;

CREATE OR REPLACE TABLE exp_09.v_20261201.fct_orders AS
SELECT
    order_id,
    order_amount
FROM analytics_prod.raw.orders;

CREATE OR REPLACE TABLE exp_09.v_20261205.fct_orders AS
SELECT
    order_id,
    order_amount,
    order_status
FROM analytics_prod.raw.orders;

-- Release: repoint. Rollback: repoint to the previous version.
CREATE OR REPLACE VIEW exp_09.serve.fct_orders AS
SELECT
    order_id,
    order_amount,
    order_status
FROM exp_09.v_20261205.fct_orders;
