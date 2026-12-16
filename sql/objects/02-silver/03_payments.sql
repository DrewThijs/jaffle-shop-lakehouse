-- =============================================================================
-- Silver Table: prod_silver.payments (SCD Type 1 MERGE, Strict DDL)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_silver.payments (
    id                 INTEGER PRIMARY KEY,
    order_id           INTEGER,
    payment_method     VARCHAR,
    amount             BIGINT,
    status             VARCHAR,
    gateway            VARCHAR,
    created_at         TIMESTAMP,
    updated_at         TIMESTAMP,
    is_deleted         BOOLEAN NOT NULL,
    last_op            VARCHAR NOT NULL,
    last_lsn           BIGINT NOT NULL,
    last_kafka_offset  BIGINT NOT NULL,
    last_event_id      VARCHAR NOT NULL,
    last_source_ts     TIMESTAMP,
    db_ingested_at     TIMESTAMP NOT NULL,
    _batch_id          INTEGER NOT NULL
);
