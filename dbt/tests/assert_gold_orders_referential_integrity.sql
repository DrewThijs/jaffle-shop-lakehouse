{{ config(severity='warn') }}

/*
  Gold Data Integrity Test:
  Flags orders in `prod_gold.f_orders` that are missing customer info
  (`user_id` not found in `d_customers`) or missing payment info (`payment_id IS NULL`).
*/

SELECT
    o.id AS order_id,
    o.user_id,
    o.payment_id,
    o.order_date,
    CASE
        WHEN c.id IS NULL AND o.payment_id IS NULL THEN 'missing_user_and_payment'
        WHEN c.id IS NULL THEN 'missing_user_info'
        WHEN o.payment_id IS NULL THEN 'missing_payment_info'
    END AS integrity_issue
FROM {{ ref('f_orders') }} AS o
LEFT JOIN {{ ref('d_customers') }} AS c
    ON o.user_id = c.id
WHERE c.id IS NULL
   OR o.payment_id IS NULL
