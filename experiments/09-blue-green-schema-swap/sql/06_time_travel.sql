-- Disaster drill: an in-place deploy goes wrong. Run one statement at a time.

-- 1. The bad deploy: every amount zeroed
UPDATE exp_09.analytics.fct_orders SET order_amount = 0;
SET bad_query = LAST_QUERY_ID();

-- 2. Recover: clone the table as it was just before that statement, then swap it in
CREATE OR REPLACE TABLE exp_09.analytics.fct_orders_restored
CLONE exp_09.analytics.fct_orders BEFORE (STATEMENT => $bad_query);

ALTER TABLE exp_09.analytics.fct_orders_restored SWAP WITH exp_09.analytics.fct_orders;

-- 3. A dropped table
DROP TABLE exp_09.analytics.fct_orders_restored;
UNDROP TABLE exp_09.analytics.fct_orders_restored;
