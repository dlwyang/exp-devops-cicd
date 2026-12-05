CREATE TABLE orders (
    order_id INTEGER NOT NULL,
    cust_id VARCHAR(10),
    order_amount NUMERIC(12, 2),
    ordered_at TIMESTAMP
);

INSERT INTO orders VALUES
    (1, 'C001', 120.00, '2026-12-01 10:00'),
    (2, 'C002', 75.50, '2026-12-01 11:30'),
    (3, 'C001', 42.00, '2026-12-02 09:15');
