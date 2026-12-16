{{
    config(
        materialized='table'
    )
}}

/*
  Gold Fact: Daily Revenue (Finance Validation Aggregate)
  - Mirrors Finance's rules for daily revenue (2018-04-10 to 2018-04-16):
    1. Grouped by America/Los_Angeles (UTC-7) date of order's created_at and payment_method
    2. Only payments whose current status is 'success' (and not deleted)
    3. Excludes returned orders, deleted orders, and test customers (is_test = TRUE)
    4. LEFT JOIN d_customers so orders without a customer row are not dropped
    5. order_count = distinct orders; amount = sum of payments in dollars
*/

SELECT
    CAST(o.created_at - INTERVAL '7 hours' AS DATE) AS order_date,
    p.payment_method,
    COUNT(DISTINCT o.id) AS order_count,
    ROUND(SUM(p.amount_dollars), 2) AS amount
FROM {{ ref('f_orders') }} AS o
INNER JOIN {{ ref('f_payments') }} AS p
    ON o.id = p.order_id
LEFT JOIN {{ ref('d_customers') }} AS c
    ON o.user_id = c.id
WHERE p.status = 'success'
  AND o.status <> 'returned'
  AND COALESCE(c.is_test, FALSE) = FALSE
  AND CAST(o.created_at - INTERVAL '7 hours' AS DATE) BETWEEN DATE '2018-04-10' AND DATE '2018-04-16'
GROUP BY 1, 2
ORDER BY 1, 2
