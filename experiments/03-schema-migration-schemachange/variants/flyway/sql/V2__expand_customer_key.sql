ALTER TABLE orders ADD COLUMN customer_key VARCHAR(10);

UPDATE orders SET customer_key = cust_id;
