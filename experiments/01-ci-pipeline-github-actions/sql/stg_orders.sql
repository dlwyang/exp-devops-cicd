SELECT
    order_id,
    customer_id,
    order_status,
    CAST(order_amount AS NUMBER(12, 2)) AS order_amount,
    CAST(ordered_at AS TIMESTAMP_NTZ) AS ordered_at
FROM raw.orders
WHERE order_id IS NOT NULL
