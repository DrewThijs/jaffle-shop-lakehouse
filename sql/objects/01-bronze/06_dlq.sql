-- =============================================================================
-- Bronze Table: prod_bronze.dlq (Bad Records Separated at CSV Ingestion)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_bronze.dlq (
    source_table    VARCHAR NOT NULL,
    event_id        VARCHAR,
    _batch_id       INTEGER,
    error_reason    VARCHAR NOT NULL,
    raw_payload     JSON,
    captured_at     TIMESTAMP NOT NULL DEFAULT NOW()
);
