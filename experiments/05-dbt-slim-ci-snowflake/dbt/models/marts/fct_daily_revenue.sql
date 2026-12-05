SELECT
    CAST(DATE_TRUNC('day', ordered_at) AS DATE) AS order_date,
    COUNT(*) AS order_count,
    SUM(net_revenue) AS net_revenue
FROM {{ ref('fct_orders') }}
GROUP BY 1
