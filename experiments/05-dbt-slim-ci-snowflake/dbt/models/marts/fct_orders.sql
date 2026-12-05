SELECT
    o.order_id,
    o.customer_id,
    c.country,
    o.order_status,
    o.order_amount,
    o.ordered_at,
    CASE WHEN o.order_status = 'completed' THEN o.order_amount ELSE 0 END AS net_revenue
FROM {{ ref('stg_orders') }} AS o
LEFT JOIN {{ ref('stg_customers') }} AS c
    ON o.customer_id = c.customer_id
