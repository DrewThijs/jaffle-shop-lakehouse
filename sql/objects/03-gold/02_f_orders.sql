-- =============================================================================
-- Gold Fact Table: prod_gold.f_orders
-- =============================================================================
CREATE TABLE IF NOT EXISTS prod_gold.f_orders (
    id          INTEGER PRIMARY KEY,
    user_id     INTEGER,
    payment_id  INTEGER,
    status      VARCHAR,
    created_at  TIMESTAMP,
    updated_at  TIMESTAMP,
    order_date  DATE
);
