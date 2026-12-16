-- =============================================================================
-- Bronze Table: prod_bronze.customers (SCD Type 2, Append Mode)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_bronze.customers (
    id              INTEGER,
    first_name      VARCHAR,
    last_name       VARCHAR,
    email           VARCHAR,
    phone           VARCHAR,
    created_at      TIMESTAMP,
    updated_at      TIMESTAMP,
    is_test         BOOLEAN,
    db_ingested_at  TIMESTAMP DEFAULT NOW(),
    _batch_id       INTEGER,
    ver             INTEGER,
    is_latest_ver   BOOLEAN
);
