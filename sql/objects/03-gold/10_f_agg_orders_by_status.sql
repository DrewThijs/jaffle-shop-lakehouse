-- =============================================================================
-- Gold Table: prod_gold.f_agg_orders_by_status (Overwrite Mode)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_gold.f_agg_orders_by_status (
    status               VARCHAR PRIMARY KEY,
    order_count          BIGINT,
    unique_customers     BIGINT,
    pct_of_total_orders  DOUBLE,
    total_paid_dollars   DOUBLE,
    first_order_at       TIMESTAMP,
    last_order_at        TIMESTAMP,
    agg_loaded_at        TIMESTAMP DEFAULT NOW()
);
