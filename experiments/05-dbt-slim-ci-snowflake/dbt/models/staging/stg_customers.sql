SELECT
    customer_id,
    customer_name,
    country,
    signed_up_at
FROM {{ source('raw', 'customers') }}
