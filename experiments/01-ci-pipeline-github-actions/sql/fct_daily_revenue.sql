select
    DATE_TRUNC('day', ordered_at) AS order_date,
    SUM(order_amount) AS net_revenue,
    COUNT(*) AS order_count
FROM staging.stg_orders
WHERE order_status = 'completed'
GROUP BY 1
