{{
    config(
        materialized='incremental',
        unique_key='id',
        incremental_strategy='merge',
        alias='payments'
    )
}}

/*
  Silver Payments (SoT Layer)
  - SCD Type 1 (Write mode: MERGE)
  - 1 record per payment (`id`)
  - Strict DDL enforcement; handles schema evolution (`gateway` added in batch 2)
  - Invalid events routed to silver_dlq
*/

{%- set bronze_payments = source('bronze', 'payments') -%}
{%- set cols = adapter.get_columns_in_relation(bronze_payments) | map(attribute='name') | map('lower') | list -%}
{%- set has_gateway = 'gateway' in cols -%}

WITH raw_events AS (
    SELECT
        CAST(event_id AS VARCHAR) AS event_id,
        CAST(kafka_offset AS BIGINT) AS kafka_offset,
        CAST(op AS VARCHAR) AS op,
        CAST(lsn AS BIGINT) AS lsn,
        CAST(source_ts AS TIMESTAMP) AS source_ts,
        CAST(ingested_at AS TIMESTAMP) AS ingested_at,
        CAST(id AS INTEGER) AS id,
        CAST(order_id AS INTEGER) AS order_id,
        CAST(payment_method AS VARCHAR) AS payment_method,
        CAST(amount AS BIGINT) AS amount,
        CAST(status AS VARCHAR) AS status,
        {% if has_gateway %}
        CAST(gateway AS VARCHAR) AS gateway,
        {% else %}
        CAST(NULL AS VARCHAR) AS gateway,
        {% endif %}
        CAST(created_at AS TIMESTAMP) AS created_at,
        CAST(updated_at AS TIMESTAMP) AS updated_at,
        CAST(db_ingested_at AS TIMESTAMP) AS db_ingested_at,
        CAST(_batch_id AS INTEGER) AS _batch_id
    FROM {{ bronze_payments }}
    WHERE id IS NOT NULL
      AND op IN ('r', 'c', 'u', 'd')
      AND (op = 'd' OR (order_id IS NOT NULL AND amount >= 0 AND status IS NOT NULL))
    {% if is_incremental() %}
      AND CAST(db_ingested_at AS TIMESTAMP) > (
          SELECT COALESCE(MAX(db_ingested_at), TIMESTAMP '1970-01-01 00:00:00')
          FROM {{ this }}
      )
    {% endif %}
)

SELECT
    id,
    order_id,
    payment_method,
    amount,
    status,
    gateway,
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
