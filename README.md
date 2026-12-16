# Jaffle Shop Medallion Lakehouse (DuckDB + dbt)

Local end-to-end data pipeline implementing a **Bronze -> Silver -> Gold** medallion architecture on **DuckDB**, orchestrated by `./bin/local_pipline.sh`.

---

## 1. Project Structure & Why

| Folder | Purpose |
| --- | --- |
| `bin/` | Pipeline CLI ([local_pipline.sh](bin/local_pipline.sh)) enforcing `--step lint -> plan -> deploy` per layer, plus `--initiate` for clean DDL-only resets. |
| `logs/` | Per-step console logs automatically captured by [local_pipline.sh](bin/local_pipline.sh) (`<timestamp>_<env>_initiate.log` and `<timestamp>_<env>_batch<N>_<layer>_<step>.log`). |
| `data/` | Source CSV batches (`batch_1/`, `batch_2/`), Finance reference CSV (`finance_daily_revenue.csv`), and local DuckDB database (`warehouse.duckdb`). |
| `src/py/` | Python ingestion & validation:<br>- [ingest_bronze.py](src/py/ingest_bronze.py): CSV-to-Bronze ingestion with loose-DDL schema evolution, Bronze DLQ split, row-count reconciliation, and SQL-driven `--initiate`.<br>- [validate_gold.py](src/py/validate_gold.py): Console logger flagging missing customer info, orders with no payment info, and in-progress payments. |
| `sql/` | Explicit DDL/RBAC definitions:<br>- `extensions/`: DuckDB extensions (`json`, `parquet`, `httpfs`).<br>- `objects/01-bronze/`, `02-silver/`, `03-gold/`: 1 DDL file per table (plus `11_d_date.sql` calendar seed).<br>- `permissions/`: Warehouse-portable RBAC roles (`data_engineer`, `analytics_reader`, `finance_viewer`). |
| `dbt/` | dbt-duckdb transformations & tests:<br>- `models/bronze/`: Source declarations (`sources.yml`).<br>- `models/silver/`: SoT incremental/overwrite models + `dlq`.<br>- `models/gold/`: `f_orders` (`+ payment_id`), `f_payments` (`+ is_payment_completed`), `d_customers` (PII-masked + `ver`), `finance_daily_revenue`, `f_daily_revenue`, and `f_agg_*` aggregates.<br>- `tests/`: Singular tests for Bronze anomalies, Silver SoT uniqueness, Gold referential integrity, and Finance revenue reconciliation. |

**Why this structure:**
- Separating **Python ingestion (`src/py`)** from **SQL transformations (`dbt/`)** mirrors production lakehouses where raw files land via an ingestion job (handling schema drift and bad CSV records early) and dbt owns deterministic SQL modeling and testing.
- Keeping **1 DDL file per table (`sql/objects/`)** makes `--initiate` deterministic, auditable, and easy to promote to another warehouse.

---

## 2. Incremental Approach & What Could Break It

| Layer | Strategy | Error Handling, Backfill & Retry | What Could Break It |
| --- | --- | --- | --- |
| **Bronze (`prod_bronze`)** | **Append-only** (`orders`, `payments`) + **SCD Type 2** (`customers` with `ver`, `is_latest_ver`). Loose DDL auto-adds new columns (e.g., `gateway` in Batch 2). | Bad CSV records are split into `prod_bronze.dlq` with `file_rows == valid + dlq` reconciliation. Full history is preserved for **backfill/retry**. | Re-running `--batch N` without deduplicating `_batch_id` appends duplicate raw events (safe for Silver `MERGE` via `lsn`, but inflates Bronze). Breaking column type changes (e.g. `INT -> VARCHAR`) would fail `INSERT`. |
| **Silver (`prod_silver`)** | `orders` & `payments`: **SCD Type 1 (`MERGE`)** filtered by `db_ingested_at > MAX(db_ingested_at)` and deduped by `lsn DESC, kafka_offset DESC`.<br>`customers`: **SCD Type 0 (`OVERWRITE`)** from `is_latest_ver = TRUE`. | Strict DDL casts; malformed events route to `prod_silver.dlq`. Supports `--full-refresh` backfill from Bronze at any time. | **Late-arriving / out-of-order `db_ingested_at`** could skip events if a backfill writes an older `db_ingested_at`. **Deleting/re-ingesting** without `lsn` ordering or clock skew on `NOW()` could miss updates. |
| **Gold (`prod_gold`)** | `f_orders`, `f_payments`, `d_customers`, `f_daily_revenue`, `f_agg_orders_by_*`: **Overwrite (`table`)**.<br>`f_agg_{daily,weekly,monthly}_orders`: **Append (`incremental_strategy='append'`)** using `> MAX(period)`. | `validate_gold.py` logs missing users/payments to console; `assert_gold_orders_referential_integrity` & `assert_daily_revenue_matches_finance` warn on anomalies. | Append-mode `f_agg_{daily,weekly,monthly}_orders` **only appends new dates/weeks/months**: if late CDC updates arrive for an *already-loaded* date, those historical aggregate rows will not update unless `--full-refresh` is run. |

---

## 3. Differences vs. Finance (`finance_daily_revenue.csv`) & How to Spot Them

When comparing `prod_gold.f_daily_revenue` against `prod_gold.finance_daily_revenue` (`assert_daily_revenue_matches_finance.sql`):

1. **Timezone Difference (`UTC` vs `UTC-7`)** — *Fixed in `f_daily_revenue.sql`*:
   - **Cause**: Raw timestamps are UTC, but Finance's report groups `orders.created_at` in **UTC-7** (`America/Los_Angeles` PDT). Grouping in UTC caused all 31 rows to mismatch; shifting by `- INTERVAL '7 hours'` aligns **27 of 31 rows** (`2018-04-10`, `11`, `12`, `14`, `15`, `16`) to an exact `0.00` match.
   - **How to spot**: Compare daily totals across adjacent days—when one day is systematically lower and the next day is higher while weekly totals are close, check timezone offsets.
2. **Data discrepancy: Orphan Orders Missing Customer Info (`3` orders)** — *Handled via `LEFT JOIN d_customers`*:
   - **Cause**: 3 orders in `f_orders` have `user_id`s absent from `d_customers`. An `INNER JOIN` silently drops them.
   - **How to spot**: `validate_gold.py` logs `[WARN] Missing user info` and `assert_gold_orders_referential_integrity` flags `missing_user_info`.
3. **CDC Payment Outage on `2018-04-13` (`4` remaining mismatched rows)** — *Source gap*:
   - **Cause**: **66 orders** created on `2018-04-13` between `10:06:09 UTC` and `13:52:35 UTC` (order IDs `1373`–`1772`) have **zero payment CDC events** in `batch_1/cdc_payments.csv` or `batch_2/cdc_payments.csv`. Finance's direct app-DB query includes them (`428` orders vs `360` with payment events).
   - **How to spot**: `f_orders` exposes `payment_id`; `validate_gold.py` logs `[WARN] Missing payment info: 66 orders ... across dates [2018-04-13 .. 2018-04-13]`, and `assert_gold_orders_referential_integrity` flags `missing_payment_info`.
4. **Invalid Payment Amounts (`2` rows in `batch_2`)**:
   - **Cause**: 2 malformed payment rows in `batch_2/cdc_payments.csv` have `invalid_amount` and are isolated into `prod_bronze.dlq` during ingestion.
   - **How to spot**: Query `SELECT * FROM prod_bronze.dlq` and `prod_silver.dlq`.

---

## 4. How to Run & Verify

```bash
# 1. Reset DuckDB, deploy empty schemas/tables from sql/, and populate prod_gold.d_date
bash ./bin/local_pipline.sh --env prod --initiate

# 2. Run Batch 1 (lint -> plan -> deploy across bronze, silver, gold)
bash ./bin/local_pipline.sh --env prod --layer all --batch 1

# 3. Run Batch 2 incrementally
bash ./bin/local_pipline.sh --env prod --layer all --batch 2
```

Quick read-only DuckDB check (PowerShell):

```powershell
.\.venv\Scripts\python.exe -c "import duckdb; con = duckdb.connect('data/warehouse.duckdb', read_only=True); con.sql('SELECT schema_name, table_name, estimated_size AS rows FROM duckdb_tables() ORDER BY 1, 2').show()"
```

### Finding Console Logs per Run

Every run of `./bin/local_pipline.sh` automatically tees console output to `logs/`:
- **Initiate**: `logs/<YYYYMMDD_HHMMSS>_<env>_initiate.log`
- **Per-layer step**: `logs/<YYYYMMDD_HHMMSS>_<env>_batch<1|2>_<layer>_<step>.log` (e.g., `20261216_112444_prod_batch2_gold_deploy.log`)
