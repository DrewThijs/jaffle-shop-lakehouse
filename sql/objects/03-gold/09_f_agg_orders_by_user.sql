-- =============================================================================
-- Gold Table: prod_gold.f_agg_orders_by_user (Overwrite Mode)
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_gold.f_agg_orders_by_user (
    user_id             INTEGER PRIMARY KEY,
    order_count         BIGINT,
    completed_orders    BIGINT,
    returned_orders     BIGINT,
    total_paid_dollars  DOUBLE,
    first_order_at      TIMESTAMP,
    last_order_at       TIMESTAMP,
    agg_loaded_at       TIMESTAMP DEFAULT NOW()
);
