SELECT
    order_id,
    customer_id,
    order_amount,
    ordered_at,
    loaded_at,
    LOWER(order_status) AS order_status
FROM {{ source('raw', 'orders') }}
