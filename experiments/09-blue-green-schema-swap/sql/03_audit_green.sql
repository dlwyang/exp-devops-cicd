-- Every query must return zero rows before cutover.
SELECT order_id FROM exp_09.analytics_green.fct_orders
GROUP BY 1
HAVING COUNT(*) > 1;

SELECT order_id FROM exp_09.analytics_green.fct_orders
WHERE order_id IS NULL OR channel IS NULL;

WITH blue AS (
    SELECT COUNT(*) AS n FROM exp_09.analytics.fct_orders
),

green AS (
    SELECT COUNT(*) AS n FROM exp_09.analytics_green.fct_orders
)

SELECT
    blue.n AS blue_rows,
    green.n AS green_rows
FROM blue
CROSS JOIN green
WHERE blue.n != green.n;
