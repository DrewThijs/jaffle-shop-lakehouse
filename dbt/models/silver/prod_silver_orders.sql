{{
    config(
        materialized='incremental',
        unique_key='id',
        incremental_strategy='merge',
        alias='orders'
    )
}}

/*
  Silver Orders (SoT Layer)
  - SCD Type 1 (Write mode: MERGE)
  - 1 record per order (`id`)
  - Strict DDL enforcement; invalid events routed to silver_dlq
*/

WITH raw_events AS (
    SELECT
        CAST(event_id AS VARCHAR) AS event_id,
        CAST(kafka_offset AS BIGINT) AS kafka_offset,
        CAST(op AS VARCHAR) AS op,
        CAST(lsn AS BIGINT) AS lsn,
        CAST(source_ts AS TIMESTAMP) AS source_ts,
        CAST(ingested_at AS TIMESTAMP) AS ingested_at,
        CAST(id AS INTEGER) AS id,
        CAST(user_id AS INTEGER) AS user_id,
        CAST(status AS VARCHAR) AS status,
        CAST(created_at AS TIMESTAMP) AS created_at,
        CAST(updated_at AS TIMESTAMP) AS updated_at,
        CAST(db_ingested_at AS TIMESTAMP) AS db_ingested_at,
        CAST(_batch_id AS INTEGER) AS _batch_id
    FROM {{ source('bronze', 'orders') }}
    WHERE id IS NOT NULL
      AND op IN ('r', 'c', 'u', 'd')
      AND (op = 'd' OR (user_id IS NOT NULL AND status IS NOT NULL))
    {% if is_incremental() %}
      AND CAST(db_ingested_at AS TIMESTAMP) > (
          SELECT COALESCE(MAX(db_ingested_at), TIMESTAMP '1970-01-01 00:00:00')
          FROM {{ this }}
      )
    {% endif %}
)

SELECT
    id,
    user_id,
    status,
    created_at,
    updated_at,
    (op = 'd') AS is_deleted,
    op AS last_op,
    lsn AS last_lsn,
    kafka_offset AS last_kafka_offset,
    event_id AS last_event_id,
    source_ts AS last_source_ts,
    db_ingested_at,
    _batch_id
FROM raw_events
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY id
    ORDER BY lsn DESC, kafka_offset DESC
) = 1
