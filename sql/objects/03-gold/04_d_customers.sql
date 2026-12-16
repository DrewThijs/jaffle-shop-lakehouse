-- =============================================================================
-- Gold Dimension Table: prod_gold.d_customers (PII-Masked Dimension)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_gold.d_customers (
    id                 INTEGER PRIMARY KEY,
    first_name_masked  VARCHAR,
    last_name_masked   VARCHAR,
    email_masked       VARCHAR,
    email_hash         VARCHAR NOT NULL,
    phone_masked       VARCHAR,
    phone_hash         VARCHAR,
    is_test            BOOLEAN,
    ver                INTEGER NOT NULL,
    created_at         TIMESTAMP,
    updated_at         TIMESTAMP
);
