-- =============================================================================
-- Bronze Table: prod_bronze.payments (Loose DDL, Append Mode)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_bronze.payments (
    event_id        VARCHAR,
    kafka_offset    BIGINT,
    op              VARCHAR,
    lsn             BIGINT,
    source_ts       TIMESTAMP,
    ingested_at     TIMESTAMP,
    id              INTEGER,
    order_id        INTEGER,
    payment_method  VARCHAR,
    amount          BIGINT,
    status          VARCHAR,
    created_at      TIMESTAMP,
    updated_at      TIMESTAMP,
    db_ingested_at  TIMESTAMP DEFAULT NOW(),
    _batch_id       INTEGER
);
