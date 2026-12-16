{{
    config(
        materialized='table'
    )
}}

/*
  Gold Orders
  - Analytics-ready current-state orders (excludes deleted orders)
  - Enriched with primary `payment_id` (prefers 'success', then latest updated_at/id)
*/

WITH primary_payment AS (
    SELECT
        id AS payment_id,
        order_id
    FROM {{ ref('prod_silver_payments') }}
    WHERE NOT is_deleted
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY order_id
        ORDER BY (status = 'success') DESC, updated_at DESC, id DESC
    ) = 1
)

SELECT
    o.id,
    o.user_id,
    p.payment_id,
    o.status,
    o.created_at,
    o.updated_at,
    CAST(o.created_at AS DATE) AS order_date
FROM {{ ref('prod_silver_orders') }} AS o
LEFT JOIN primary_payment AS p
    ON o.id = p.order_id
WHERE NOT o.is_deleted
