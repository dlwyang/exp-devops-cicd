-- Expand: add the new column and backfill it. The old column stays,
-- so anything still reading cust_id keeps working.
ALTER TABLE core.orders ADD COLUMN customer_key VARCHAR;

UPDATE core.orders SET customer_key = cust_id;
