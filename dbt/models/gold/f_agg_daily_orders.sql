{{
    config(
        materialized='incremental',
        incremental_strategy='append'
    )
}}

/*
  Gold Fact Aggregate: Daily Orders (Write mode: APPEND)
  - Enriched with date_key and order status breakdown counts.
*/

SELECT
    CAST(strftime(o.order_date, '%Y%m%d') AS INTEGER) AS date_key,
    o.order_date,
    COUNT(DISTINCT o.id) AS order_count,
    COUNT(DISTINCT o.user_id) AS unique_customers,
    COUNT(DISTINCT o.id) FILTER (WHERE o.status = 'placed') AS placed_orders,
    COUNT(DISTINCT o.id) FILTER (WHERE o.status = 'shipped') AS shipped_orders,
    COUNT(DISTINCT o.id) FILTER (WHERE o.status = 'completed') AS completed_orders,
    COUNT(DISTINCT o.id) FILTER (WHERE o.status = 'return_pending') AS return_pending_orders,
    COUNT(DISTINCT o.id) FILTER (WHERE o.status = 'returned') AS returned_orders,
    NOW() AS agg_loaded_at
FROM {{ ref('f_orders') }} AS o
{% if is_incremental() %}
WHERE o.order_date > (
    SELECT COALESCE(MAX(order_date), DATE '1970-01-01')
    FROM {{ this }}
)
{% endif %}
GROUP BY 1, 2
ORDER BY o.order_date
