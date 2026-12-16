{{
    config(
        materialized='table'
    )
}}

/*
  Gold Reference Truth: Finance Daily Revenue
  - Loaded directly from data/finance_daily_revenue.csv in the Gold layer
    for reconciliation against prod_gold.f_daily_revenue.
*/

SELECT
    CAST(order_date AS DATE) AS order_date,
    CAST(payment_method AS VARCHAR) AS payment_method,
    CAST(order_count AS BIGINT) AS order_count,
    ROUND(CAST(amount AS DOUBLE), 2) AS amount,
    NOW() AS db_ingested_at
FROM read_csv_auto('../data/finance_daily_revenue.csv', header=true)
