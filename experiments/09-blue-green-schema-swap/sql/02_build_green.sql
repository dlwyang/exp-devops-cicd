-- Green: next release, built beside prod. Adds a CHANNEL column.
CREATE OR REPLACE SCHEMA exp_09.analytics_green;

CREATE OR REPLACE TABLE exp_09.analytics_green.fct_orders AS
SELECT
    order_id,
    customer_id,
    order_status,
    order_amount,
    ordered_at,
    CASE WHEN MOD(order_id, 3) = 0 THEN 'app' ELSE 'web' END AS channel
FROM analytics_prod.raw.orders;
