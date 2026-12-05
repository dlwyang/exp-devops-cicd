-- Fails (returns a row) when raw orders have dropped more than 20% below production.
-- In CI the source is the PR clone, so a bad load or bad delete there is caught.
WITH current_rows AS (
    SELECT COUNT(*) AS n FROM {{ source('raw', 'orders') }}
),

prod_rows AS (
    SELECT COUNT(*) AS n FROM analytics_prod.raw.orders
)

SELECT
    c.n AS current_row_count,
    p.n AS prod_row_count
FROM current_rows AS c
CROSS JOIN prod_rows AS p
WHERE c.n < p.n * 0.8
