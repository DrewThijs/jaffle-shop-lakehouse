-- =============================================================================
-- Gold Fact Table: prod_gold.f_daily_revenue (Finance Validation Aggregate)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_gold.f_daily_revenue (
    order_date      DATE NOT NULL,
    payment_method  VARCHAR NOT NULL,
    order_count     BIGINT,
    amount          DOUBLE
);
