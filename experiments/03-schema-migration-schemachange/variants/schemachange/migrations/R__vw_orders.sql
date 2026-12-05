-- Repeatable: re-runs whenever this file's checksum changes.
CREATE OR REPLACE VIEW core.vw_orders AS
SELECT
    order_id,
    customer_key,
    order_amount,
    ordered_at
FROM core.orders;
