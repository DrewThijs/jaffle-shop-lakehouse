-- =============================================================================
-- Silver Table: prod_silver.dlq (Bad Events Rejected by Silver Strict DDL)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_silver.dlq (
    source_table    VARCHAR NOT NULL,
    event_id        VARCHAR,
    _batch_id       INTEGER,
    error_reason    VARCHAR NOT NULL,
    raw_payload     JSON,
    captured_at     TIMESTAMP NOT NULL DEFAULT NOW()
);
