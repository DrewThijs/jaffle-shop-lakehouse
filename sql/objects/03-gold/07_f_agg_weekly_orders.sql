-- =============================================================================
-- Gold Table: prod_gold.f_agg_weekly_orders (Append Mode)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_gold.f_agg_weekly_orders (
    order_week             DATE NOT NULL,
    iso_year               INTEGER,
    iso_week               INTEGER,
    order_count            BIGINT,
    unique_customers       BIGINT,
    placed_orders          BIGINT,
    shipped_orders         BIGINT,
    completed_orders       BIGINT,
    return_pending_orders  BIGINT,
    returned_orders        BIGINT,
    agg_loaded_at          TIMESTAMP DEFAULT NOW()
);
