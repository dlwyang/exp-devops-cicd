CREATE OR REPLACE VIEW core.orders_summary AS
SELECT
    order_status,
    COUNT(*) AS order_count,
    SUM(order_amount) AS total_amount
FROM analytics_prod.raw.orders
GROUP BY order_status;
