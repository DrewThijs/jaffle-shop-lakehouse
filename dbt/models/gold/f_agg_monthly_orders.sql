{{
    config(
        materialized='incremental',
        incremental_strategy='append'
    )
}}

/*
  Gold Fact Aggregate: Monthly Orders (Write mode: APPEND)
  - Enriched with year_month_key and order status breakdown counts.
*/

SELECT
    CAST(strftime(DATE_TRUNC('month', o.created_at), '%Y%m') AS INTEGER) AS year_month_key,
    CAST(DATE_TRUNC('month', o.created_at) AS DATE) AS order_month,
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
WHERE CAST(DATE_TRUNC('month', o.created_at) AS DATE) > (
    SELECT COALESCE(MAX(order_month), DATE '1970-01-01')
    FROM {{ this }}
)
{% endif %}
GROUP BY 1, 2
ORDER BY 2
