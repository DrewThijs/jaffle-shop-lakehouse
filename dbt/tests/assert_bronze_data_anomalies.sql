{{ config(severity='warn') }}

/*
  Bronze data anomaly check:
  - Checks for invalid CDC `op` (must be in 'r', 'c', 'u', 'd')
  - Checks for missing primary `id` or negative payment `amount`
*/

SELECT
    'bronze.orders' AS source_table,
    CAST(event_id AS VARCHAR) AS event_id,
    CAST(op AS VARCHAR) AS op,
    'invalid_op_or_null_id' AS anomaly_reason
FROM {{ source('bronze', 'orders') }}
WHERE id IS NULL
   OR op NOT IN ('r', 'c', 'u', 'd')

UNION ALL

SELECT
    'bronze.payments' AS source_table,
    CAST(event_id AS VARCHAR) AS event_id,
    CAST(op AS VARCHAR) AS op,
    CASE
        WHEN id IS NULL THEN 'null_id'
        WHEN op NOT IN ('r', 'c', 'u', 'd') THEN 'invalid_op'
        WHEN op <> 'd' AND (amount IS NULL OR amount < 0) THEN 'negative_or_null_amount'
        ELSE 'other'
    END AS anomaly_reason
FROM {{ source('bronze', 'payments') }}
WHERE id IS NULL
   OR op NOT IN ('r', 'c', 'u', 'd')
   OR (op <> 'd' AND (amount IS NULL OR amount < 0))
