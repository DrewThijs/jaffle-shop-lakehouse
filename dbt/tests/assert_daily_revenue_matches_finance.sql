{{ config(severity='warn') }}

/*
  Data validation test:
  Compares gold daily revenue against Finance's reference CSV (`finance_daily_revenue`).
  Set to severity='warn' so batch 1 (partial week) warns rather than failing hard,
  while batch 2 should produce 0 mismatched rows.
*/

WITH expected AS (
    SELECT
        CAST(order_date AS DATE) AS order_date,
        CAST(payment_method AS VARCHAR) AS payment_method,
        CAST(order_count AS BIGINT) AS order_count,
        ROUND(CAST(amount AS DOUBLE), 2) AS amount
    FROM {{ ref('finance_daily_revenue') }}
),

actual AS (
    SELECT
        order_date,
        payment_method,
        order_count,
        ROUND(CAST(amount AS DOUBLE), 2) AS amount
    FROM {{ ref('f_daily_revenue') }}
)

SELECT
    COALESCE(e.order_date, a.order_date) AS order_date,
    COALESCE(e.payment_method, a.payment_method) AS payment_method,
    e.order_count AS expected_order_count,
    a.order_count AS actual_order_count,
    e.amount AS expected_amount,
    a.amount AS actual_amount
FROM expected AS e
FULL OUTER JOIN actual AS a
    ON e.order_date = a.order_date
   AND e.payment_method = a.payment_method
WHERE e.order_count IS DISTINCT FROM a.order_count
   OR ABS(COALESCE(e.amount, 0) - COALESCE(a.amount, 0)) > 0.01
