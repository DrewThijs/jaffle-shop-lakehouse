-- =============================================================================
-- Gold Fact Table: prod_gold.f_payments
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_gold.f_payments (
    id                    INTEGER PRIMARY KEY,
    order_id              INTEGER,
    payment_method        VARCHAR,
    gateway               VARCHAR,
    amount_cents          BIGINT,
    amount_dollars        DOUBLE,
    status                VARCHAR,
    is_payment_completed  BOOLEAN NOT NULL,
    created_at            TIMESTAMP,
    updated_at            TIMESTAMP
);
