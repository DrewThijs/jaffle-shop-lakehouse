{{
    config(
        materialized='table',
        alias='customers'
    )
}}

/*
  Silver Customers (SoT Layer)
  - SCD Type 0 (Write mode: OVERWRITE)
  - 1 record per customer (`id`) from latest bronze snapshot (`is_latest_ver = TRUE`)
  - Strict DDL enforcement; invalid records routed to silver_dlq
*/

SELECT
    CAST(id AS INTEGER) AS id,
    CAST(first_name AS VARCHAR) AS first_name,
    CAST(last_name AS VARCHAR) AS last_name,
    CAST(email AS VARCHAR) AS email,
    CAST(phone AS VARCHAR) AS phone,
    CAST(created_at AS TIMESTAMP) AS created_at,
    CAST(updated_at AS TIMESTAMP) AS updated_at,
    CAST(is_test AS BOOLEAN) AS is_test,
    CAST(ver AS INTEGER) AS ver,
    CAST(db_ingested_at AS TIMESTAMP) AS db_ingested_at,
    CAST(_batch_id AS INTEGER) AS _batch_id
FROM {{ source('bronze', 'customers') }}
WHERE is_latest_ver = TRUE
  AND id IS NOT NULL
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY id
    ORDER BY updated_at DESC, ver DESC
) = 1
