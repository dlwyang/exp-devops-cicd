--liquibase formatted sql

--changeset exp03:1
CREATE TABLE orders (
    order_id INTEGER NOT NULL,
    cust_id VARCHAR(10),
    order_amount NUMERIC(12, 2),
    ordered_at TIMESTAMP
);
--rollback DROP TABLE orders;

--changeset exp03:2
ALTER TABLE orders ADD COLUMN customer_key VARCHAR(10);
UPDATE orders SET customer_key = cust_id;
--rollback ALTER TABLE orders DROP COLUMN customer_key;
