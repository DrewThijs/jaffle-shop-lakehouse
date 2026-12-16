{{
    config(
        materialized='table'
    )
}}

/*
  Gold Payments
  - Analytics-ready current-state payments (excludes deleted payments)
  - Exposes `amount_dollars` alongside `amount_cents`
  - `is_payment_completed`: TRUE if status in ('failed', 'success'), FALSE if in-progress ('pending')
*/

SELECT
    id,
    order_id,
    payment_method,
    gateway,
    amount AS amount_cents,
    ROUND(amount / 100.0, 2) AS amount_dollars,
    status,
    (status IN ('failed', 'success')) AS is_payment_completed,
    created_at,
    updated_at
FROM {{ ref('prod_silver_payments') }}
WHERE NOT is_deleted
