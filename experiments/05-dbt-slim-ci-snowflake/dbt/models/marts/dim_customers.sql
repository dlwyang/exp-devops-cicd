SELECT
    c.customer_id,
    c.customer_name,
    c.country,
    c.signed_up_at,
    COUNT(o.order_id) AS order_count,
    COALESCE(SUM(o.net_revenue), 0) AS lifetime_revenue
FROM {{ ref('stg_customers') }} AS c
LEFT JOIN {{ ref('fct_orders') }} AS o
    ON c.customer_id = o.customer_id
GROUP BY 1, 2, 3, 4
