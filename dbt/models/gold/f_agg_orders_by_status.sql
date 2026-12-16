{{
    config(
        materialized='table'
    )
}}

/*
  Gold Fact Aggregate: Orders by Status (Write mode: OVERWRITE)
  - Enriched with share of total orders, total successful payments, and date span.
*/

WITH paid_by_order AS (
    SELECT
        order_id,
        SUM(amount_dollars) AS paid_dollars
    FROM {{ ref('f_payments') }}
    WHERE status = 'success'
    GROUP BY order_id
),

status_agg AS (
    SELECT
        o.status,
        COUNT(DISTINCT o.id) AS order_count,
        COUNT(DISTINCT o.user_id) AS unique_customers,
        ROUND(COALESCE(SUM(p.paid_dollars), 0.0), 2) AS total_paid_dollars,
        MIN(o.created_at) AS first_order_at,
        MAX(o.created_at) AS last_order_at
    FROM {{ ref('f_orders') }} AS o
    LEFT JOIN paid_by_order AS p
        ON o.id = p.order_id
    GROUP BY o.status
)

SELECT
    status,
    order_count,
    unique_customers,
    ROUND(100.0 * order_count / NULLIF(SUM(order_count) OVER (), 0), 2) AS pct_of_total_orders,
    total_paid_dollars,
    first_order_at,
    last_order_at,
    NOW() AS agg_loaded_at
FROM status_agg
ORDER BY status
