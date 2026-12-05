-- Desired end state. Atlas compares this with the database and plans the difference.
CREATE TABLE orders (
    order_id INTEGER NOT NULL,
    cust_id VARCHAR(10),
    order_amount NUMERIC(12, 2),
    ordered_at TIMESTAMP
);
