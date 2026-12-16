{{
    config(
        materialized='table',
        alias='dlq'
    )
}}

/*
  Silver Dead-Letter Queue (DLQ)
  - Captures malformed or constraint-violating events from bronze tables
    under strict Silver DDL enforcement.
*/

SELECT
    'bronze_orders' AS source_table,
    CAST(event_id AS VARCHAR) AS event_id,
    CAST(_batch_id AS INTEGER) AS _batch_id,
    CASE
        WHEN id IS NULL THEN 'missing_id'
        WHEN op NOT IN ('r', 'c', 'u', 'd') THEN 'invalid_op'
        WHEN op <> 'd' AND user_id IS NULL THEN 'missing_user_id'
        WHEN op <> 'd' AND status IS NULL THEN 'missing_status'
        ELSE 'unknown_error'
    END AS error_reason,
    TO_JSON(STRUCT_PACK(id := id, user_id := user_id, op := op, status := status, lsn := lsn)) AS raw_payload,
    NOW() AS captured_at
FROM {{ source('bronze', 'orders') }}
WHERE id IS NULL
   OR op NOT IN ('r', 'c', 'u', 'd')
   OR (op <> 'd' AND (user_id IS NULL OR status IS NULL))

UNION ALL

SELECT
    'bronze_payments' AS source_table,
    CAST(event_id AS VARCHAR) AS event_id,
    CAST(_batch_id AS INTEGER) AS _batch_id,
    CASE
        WHEN id IS NULL THEN 'missing_id'
        WHEN op NOT IN ('r', 'c', 'u', 'd') THEN 'invalid_op'
        WHEN op <> 'd' AND order_id IS NULL THEN 'missing_order_id'
        WHEN op <> 'd' AND (amount IS NULL OR amount < 0) THEN 'invalid_amount'
        WHEN op <> 'd' AND status IS NULL THEN 'missing_status'
        ELSE 'unknown_error'
    END AS error_reason,
    TO_JSON(STRUCT_PACK(id := id, order_id := order_id, op := op, amount := amount, status := status, lsn := lsn)) AS raw_payload,
    NOW() AS captured_at
FROM {{ source('bronze', 'payments') }}
WHERE id IS NULL
   OR op NOT IN ('r', 'c', 'u', 'd')
   OR (op <> 'd' AND (order_id IS NULL OR amount IS NULL OR amount < 0 OR status IS NULL))

UNION ALL

SELECT
    'bronze_customers' AS source_table,
    CAST(id AS VARCHAR) AS event_id,
    CAST(_batch_id AS INTEGER) AS _batch_id,
    'missing_id' AS error_reason,
    TO_JSON(STRUCT_PACK(id := id, email := email, ver := ver)) AS raw_payload,
    NOW() AS captured_at
FROM {{ source('bronze', 'customers') }}
WHERE is_latest_ver = TRUE
  AND id IS NULL
