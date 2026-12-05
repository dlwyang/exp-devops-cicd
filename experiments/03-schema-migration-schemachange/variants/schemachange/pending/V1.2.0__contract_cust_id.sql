-- Contract: only once every consumer reads customer_key.
ALTER TABLE core.orders DROP COLUMN cust_id;
