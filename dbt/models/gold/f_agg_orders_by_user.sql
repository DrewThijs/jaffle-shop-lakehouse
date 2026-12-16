{{
    config(
        materialized='table'
    )
}}

/*
  Gold Fact Aggregate: Orders by User (Write mode: OVERWRITE)
  - Enriched with status breakdown, total successful payments, and order timestamps.
*/

WITH paid_by_order AS (
    SELECT
        order_id,
        SUM(amount_dollars) AS paid_dollars
    FROM {{ ref('f_payments') }}
    WHERE status = 'success'
    GROUP BY order_id
)

SELECT
    o.user_id,
    COUNT(DISTINCT o.id) AS order_count,
    COUNT(DISTINCT o.id) FILTER (WHERE o.status = 'completed') AS completed_orders,
    COUNT(DISTINCT o.id) FILTER (WHERE o.status = 'returned') AS returned_orders,
    ROUND(COALESCE(SUM(p.paid_dollars), 0.0), 2) AS total_paid_dollars,
    MIN(o.created_at) AS first_order_at,
    MAX(o.created_at) AS last_order_at,
    NOW() AS agg_loaded_at
FROM {{ ref('f_orders') }} AS o
LEFT JOIN paid_by_order AS p
    ON o.id = p.order_id
GROUP BY o.user_id
ORDER BY o.user_id
