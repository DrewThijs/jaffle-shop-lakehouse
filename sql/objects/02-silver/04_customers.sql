-- =============================================================================
-- Silver Table: prod_silver.customers (SCD Type 0 OVERWRITE, Strict DDL)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_silver.customers (
    id              INTEGER PRIMARY KEY,
    first_name      VARCHAR,
    last_name       VARCHAR,
    email           VARCHAR,
    phone           VARCHAR,
    created_at      TIMESTAMP,
    updated_at      TIMESTAMP,
    is_test         BOOLEAN,
    ver             INTEGER NOT NULL,
    db_ingested_at  TIMESTAMP NOT NULL,
    _batch_id       INTEGER NOT NULL
);
