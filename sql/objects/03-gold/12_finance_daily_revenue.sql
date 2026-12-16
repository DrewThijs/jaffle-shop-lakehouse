-- =============================================================================
-- Gold Table: prod_gold.finance_daily_revenue (Reference Truth)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_gold.finance_daily_revenue (
    order_date      DATE,
    payment_method  VARCHAR,
    order_count     BIGINT,
    amount          DOUBLE,
    db_ingested_at  TIMESTAMP DEFAULT NOW()
);
