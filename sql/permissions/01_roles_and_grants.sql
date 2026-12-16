-- =============================================================================
-- Data Governance: Roles & Permissions (RBAC)
-- =============================================================================
-- Note: Local single-file DuckDB does not enforce multi-user RBAC.
-- This script defines standard SQL RBAC grants for warehouse promotion
-- (e.g., MotherDuck / PostgreSQL / Snowflake) enforcing least-privilege access:
--   - Raw/PII layers (`prod_bronze`, `prod_silver`) -> `data_engineer` only
--   - Masked Gold marts (`prod_gold`)               -> `analytics_reader`
--   - Finance aggregates                            -> `finance_viewer`

-- 1. Roles
CREATE ROLE IF NOT EXISTS data_engineer;
CREATE ROLE IF NOT EXISTS analytics_reader;
CREATE ROLE IF NOT EXISTS finance_viewer;

-- 2. Bronze & Silver (Restricted: Raw + Unmasked PII + DLQ)
GRANT USAGE ON SCHEMA prod_bronze TO ROLE data_engineer;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA prod_bronze TO ROLE data_engineer;

GRANT USAGE ON SCHEMA prod_silver TO ROLE data_engineer;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA prod_silver TO ROLE data_engineer;

-- Explicitly ensure analysts/finance cannot read unmasked PII
REVOKE ALL ON SCHEMA prod_bronze FROM ROLE analytics_reader, ROLE finance_viewer;
REVOKE ALL ON SCHEMA prod_silver FROM ROLE analytics_reader, ROLE finance_viewer;

-- 3. Gold (PII-Masked Marts & Aggregates)
GRANT USAGE ON SCHEMA prod_gold TO ROLE analytics_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA prod_gold TO ROLE analytics_reader;

GRANT USAGE ON SCHEMA prod_gold TO ROLE finance_viewer;
GRANT SELECT ON TABLE prod_gold.f_daily_revenue TO ROLE finance_viewer;
GRANT SELECT ON TABLE prod_gold.f_agg_daily_orders TO ROLE finance_viewer;
GRANT SELECT ON TABLE prod_gold.f_agg_weekly_orders TO ROLE finance_viewer;
GRANT SELECT ON TABLE prod_gold.f_agg_monthly_orders TO ROLE finance_viewer;
GRANT SELECT ON TABLE prod_gold.f_agg_orders_by_status TO ROLE finance_viewer;
