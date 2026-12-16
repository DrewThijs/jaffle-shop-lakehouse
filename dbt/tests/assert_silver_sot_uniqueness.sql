/*
  Silver SoT uniqueness check:
  Ensures 1 distinct record per `id` in Silver SoT tables
  (`prod_silver.orders`, `prod_silver.payments`, `prod_silver.customers`).
*/

SELECT 'silver.orders' AS model_name, COUNT(*) AS total_rows, COUNT(DISTINCT id) AS distinct_ids
FROM {{ ref('prod_silver_orders') }}
HAVING COUNT(*) <> COUNT(DISTINCT id)

UNION ALL

SELECT 'silver.payments' AS model_name, COUNT(*) AS total_rows, COUNT(DISTINCT id) AS distinct_ids
FROM {{ ref('prod_silver_payments') }}
HAVING COUNT(*) <> COUNT(DISTINCT id)

UNION ALL

SELECT 'silver.customers' AS model_name, COUNT(*) AS total_rows, COUNT(DISTINCT id) AS distinct_ids
FROM {{ ref('prod_silver_customers') }}
HAVING COUNT(*) <> COUNT(DISTINCT id)
