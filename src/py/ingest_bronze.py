"""Source-to-Bronze ingestion script for DuckDB.

Reads raw CSV files from data/batch_<N>/ and appends valid records into DuckDB
<env>_bronze.{orders,payments,customers}, routing bad records into <env>_bronze.dlq
with strict row-count reconciliation (csv_rows == valid + dlq).

Also supports `--initiate` to reset DuckDB and execute starter SQL scripts
from sql/extensions/ and sql/objects/{bronze,silver,gold}/.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import sys
import duckdb


REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_DB = REPO_ROOT / "data" / "warehouse.duckdb"
DEFAULT_DATA_DIR = REPO_ROOT / "data"
DEFAULT_SQL_DIR = REPO_ROOT / "sql"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Ingest raw CSV batches into DuckDB bronze layer.")
    parser.add_argument("--env", default="prod", help="Target environment prefix (default: prod)")
    parser.add_argument("--batch", type=int, default=1, choices=[1, 2], help="Batch number (1 or 2)")
    parser.add_argument("--db", type=Path, default=DEFAULT_DB, help="Path to DuckDB database file")
    parser.add_argument("--data-dir", type=Path, default=DEFAULT_DATA_DIR, help="Path to data directory")
    parser.add_argument("--sql-dir", type=Path, default=DEFAULT_SQL_DIR, help="Path to sql directory")
    parser.add_argument("--plan", action="store_true", help="Print ingestion plan without writing to DuckDB")
    parser.add_argument(
        "--initiate",
        action="store_true",
        help="Drop all tables/schemas and run SQL DDL scripts from sql/ (0 rows)",
    )
    return parser.parse_args()


def _table_exists(con: duckdb.DuckDBPyConnection, schema: str, table: str) -> bool:
    res = con.execute(
        """
        SELECT COUNT(*)
        FROM information_schema.tables
        WHERE table_schema = ? AND table_name = ?
        """,
        [schema, table],
    ).fetchone()
    return bool(res and res[0] > 0)


def _get_columns(con: duckdb.DuckDBPyConnection, schema: str, table: str) -> list[tuple[str, str]]:
    return con.execute(
        """
        SELECT column_name, data_type
        FROM information_schema.columns
        WHERE table_schema = ? AND table_name = ?
        ORDER BY ordinal_position
        """,
        [schema, table],
    ).fetchall()


def _append_with_loose_ddl(
    con: duckdb.DuckDBPyConnection,
    schema: str,
    table: str,
    staging_view: str,
) -> int:
    """Append rows from staging_view into schema.table, evolving schema if new columns appear."""
    fq_table = f'"{schema}"."{table}"'
    if not _table_exists(con, schema, table):
        con.execute(f"CREATE TABLE {fq_table} AS SELECT * FROM {staging_view}")
    else:
        existing_cols = {name for name, _ in _get_columns(con, schema, table)}
        incoming_cols = con.execute(f"DESCRIBE {staging_view}").fetchall()
        for col_row in incoming_cols:
            col_name, col_type = col_row[0], col_row[1]
            if col_name not in existing_cols:
                con.execute(f'ALTER TABLE {fq_table} ADD COLUMN "{col_name}" {col_type}')
                print(f"[{schema}] Schema evolved: added column '{col_name}' ({col_type}) to {schema}.{table}")

        target_cols = [name for name, _ in _get_columns(con, schema, table)]
        incoming_names = {row[0] for row in incoming_cols}
        select_exprs = [
            f'"{col}"' if col in incoming_names else f'NULL AS "{col}"'
            for col in target_cols
        ]
        col_list = ", ".join(f'"{col}"' for col in target_cols)
        select_list = ", ".join(select_exprs)
        con.execute(f"INSERT INTO {fq_table} ({col_list}) SELECT {select_list} FROM {staging_view}")

    count_row = con.execute(f"SELECT COUNT(*) FROM {staging_view}").fetchone()
    return int(count_row[0]) if count_row else 0


def _ensure_bronze_dlq(con: duckdb.DuckDBPyConnection, bronze_schema: str) -> None:
    con.execute(
        f"""
        CREATE TABLE IF NOT EXISTS "{bronze_schema}"."dlq" (
            source_table    VARCHAR NOT NULL,
            event_id        VARCHAR,
            _batch_id       INTEGER,
            error_reason    VARCHAR NOT NULL,
            raw_payload     JSON,
            captured_at     TIMESTAMP NOT NULL DEFAULT NOW()
        )
        """
    )


def _ingest_with_dlq(
    con: duckdb.DuckDBPyConnection,
    bronze_schema: str,
    table: str,
    raw_view: str,
    bad_predicate: str,
    dlq_select_exprs: str,
) -> tuple[int, int, int]:
    """Split raw_view into valid rows -> bronze_schema.table and bad rows -> bronze_schema.dlq."""
    total_row = con.execute(f"SELECT COUNT(*) FROM {raw_view}").fetchone()
    total_count = int(total_row[0]) if total_row else 0

    valid_view = f"{raw_view}_valid"
    bad_view = f"{raw_view}_bad"

    con.execute(f"CREATE OR REPLACE TEMP VIEW {valid_view} AS SELECT * FROM {raw_view} WHERE NOT ({bad_predicate})")
    con.execute(f"CREATE OR REPLACE TEMP VIEW {bad_view} AS SELECT * FROM {raw_view} WHERE ({bad_predicate})")

    n_valid = _append_with_loose_ddl(con, bronze_schema, table, valid_view)

    bad_count_row = con.execute(f"SELECT COUNT(*) FROM {bad_view}").fetchone()
    n_bad = int(bad_count_row[0]) if bad_count_row else 0
    if n_bad > 0:
        con.execute(f'INSERT INTO "{bronze_schema}"."dlq" SELECT {dlq_select_exprs} FROM {bad_view}')

    if n_valid + n_bad != total_count:
        raise RuntimeError(
            f"[{bronze_schema}.{table}] Row count mismatch: file={total_count}, valid={n_valid}, dlq={n_bad}"
        )

    print(
        f"[{bronze_schema}] {table}: file_rows={total_count} | valid={n_valid} + dlq={n_bad} "
        f"-> total={n_valid + n_bad} (MATCH)"
    )
    return total_count, n_valid, n_bad


def initiate_db(env: str, db_path: Path, sql_dir: Path) -> None:
    """Drop all medallion schemas/tables and execute SQL scripts from sql/ (0 rows)."""
    if not sql_dir.exists():
        raise FileNotFoundError(f"Missing sql directory: {sql_dir}")

    db_path.parent.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(str(db_path))
    try:
        for schema in [f"{env}_bronze", f"{env}_silver", f"{env}_gold", "bronze", "silver", "gold"]:
            con.execute(f'DROP SCHEMA IF EXISTS "{schema}" CASCADE')

        for schema in [f"{env}_bronze", f"{env}_silver", f"{env}_gold"]:
            con.execute(f'CREATE SCHEMA IF NOT EXISTS "{schema}"')

        sql_groups = [
            (None, sql_dir / "extensions"),
            (f"{env}_bronze", sql_dir / "objects" / "01-bronze"),
            (f"{env}_silver", sql_dir / "objects" / "02-silver"),
            (f"{env}_gold", sql_dir / "objects" / "03-gold"),
        ]

        executed = 0
        for target_schema, group_dir in sql_groups:
            if not group_dir.exists():
                continue
            if target_schema:
                con.execute(f'USE "{target_schema}"')
            for sql_file in sorted(group_dir.glob("*.sql")):
                sql_text = sql_file.read_text(encoding="utf-8")
                if env != "prod":
                    sql_text = (
                        sql_text.replace("prod_bronze", f"{env}_bronze")
                        .replace("prod_silver", f"{env}_silver")
                        .replace("prod_gold", f"{env}_gold")
                    )
                con.execute(sql_text)
                executed += 1
                print(f"[initiate] Executed {sql_file.relative_to(REPO_ROOT)}")

        con.execute('USE "main"')

        print(f"[initiate] Reset {db_path} using {executed} SQL files (0 rows).")
    finally:
        con.close()


def ingest_batch(env: str, batch: int, db_path: Path, data_dir: Path, plan_only: bool = False) -> None:
    bronze_schema = f"{env}_bronze"
    batch_dir = data_dir / f"batch_{batch}"
    sources = {
        "orders": batch_dir / "cdc_orders.csv",
        "payments": batch_dir / "cdc_payments.csv",
        "customers": batch_dir / "customers.csv",
    }

    for csv_path in sources.values():
        if not csv_path.exists():
            raise FileNotFoundError(f"Missing source CSV: {csv_path}")

    if plan_only:
        print(f"[PLAN][bronze] Target DB: {db_path}")
        print(f"[PLAN][bronze] Schema: {bronze_schema} | Batch: {batch} | Write mode: APPEND + DLQ split")
        for table, csv_path in sources.items():
            line_count = max(sum(1 for _ in csv_path.open("r", encoding="utf-8")) - 1, 0)
            extra = " + ver/is_latest_ver (SCD2)" if table == "customers" else ""
            print(f"  - {csv_path.relative_to(REPO_ROOT)} -> {bronze_schema}.{table} + {bronze_schema}.dlq (~{line_count} rows){extra}")
        return

    db_path.parent.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(str(db_path))
    try:
        con.execute(f'CREATE SCHEMA IF NOT EXISTS "{bronze_schema}"')
        _ensure_bronze_dlq(con, bronze_schema)

        # 1. CDC Orders (Append + DLQ split)
        con.execute(
            f"""
            CREATE OR REPLACE TEMP VIEW stg_orders_raw AS
            SELECT
                *,
                NOW() AS db_ingested_at,
                {batch}::INTEGER AS _batch_id
            FROM read_csv_auto('{sources["orders"].as_posix()}', header=true, all_varchar=false)
            """
        )
        _ingest_with_dlq(
            con,
            bronze_schema,
            "orders",
            "stg_orders_raw",
            bad_predicate="id IS NULL OR op NOT IN ('r', 'c', 'u', 'd') OR (op <> 'd' AND (user_id IS NULL OR status IS NULL))",
            dlq_select_exprs="""
                'orders' AS source_table,
                CAST(event_id AS VARCHAR) AS event_id,
                _batch_id,
                CASE
                    WHEN id IS NULL THEN 'missing_id'
                    WHEN op NOT IN ('r', 'c', 'u', 'd') THEN 'invalid_op'
                    WHEN op <> 'd' AND user_id IS NULL THEN 'missing_user_id'
                    WHEN op <> 'd' AND status IS NULL THEN 'missing_status'
                    ELSE 'unknown_error'
                END AS error_reason,
                TO_JSON(STRUCT_PACK(id := id, user_id := user_id, op := op, status := status, lsn := lsn)) AS raw_payload,
                NOW() AS captured_at
            """,
        )

        # 2. CDC Payments (Append, loose DDL + DLQ split)
        con.execute(
            f"""
            CREATE OR REPLACE TEMP VIEW stg_payments_raw AS
            SELECT
                *,
                NOW() AS db_ingested_at,
                {batch}::INTEGER AS _batch_id
            FROM read_csv_auto('{sources["payments"].as_posix()}', header=true, all_varchar=false)
            """
        )
        _ingest_with_dlq(
            con,
            bronze_schema,
            "payments",
            "stg_payments_raw",
            bad_predicate="id IS NULL OR op NOT IN ('r', 'c', 'u', 'd') OR (op <> 'd' AND (order_id IS NULL OR amount IS NULL OR amount < 0 OR status IS NULL))",
            dlq_select_exprs="""
                'payments' AS source_table,
                CAST(event_id AS VARCHAR) AS event_id,
                _batch_id,
                CASE
                    WHEN id IS NULL THEN 'missing_id'
                    WHEN op NOT IN ('r', 'c', 'u', 'd') THEN 'invalid_op'
                    WHEN op <> 'd' AND order_id IS NULL THEN 'missing_order_id'
                    WHEN op <> 'd' AND (amount IS NULL OR amount < 0) THEN 'invalid_amount'
                    WHEN op <> 'd' AND status IS NULL THEN 'missing_status'
                    ELSE 'unknown_error'
                END AS error_reason,
                TO_JSON(STRUCT_PACK(id := id, order_id := order_id, op := op, amount := amount, status := status, lsn := lsn)) AS raw_payload,
                NOW() AS captured_at
            """,
        )

        # 3. Customers (Append SCD2 with ver INT, is_latest_ver BOOL + DLQ split)
        next_ver = 1
        if _table_exists(con, bronze_schema, "customers"):
            row = con.execute(f'SELECT COALESCE(MAX(ver), 0) + 1 FROM "{bronze_schema}"."customers"').fetchone()
            next_ver = int(row[0]) if row else 1
            con.execute(f'UPDATE "{bronze_schema}"."customers" SET is_latest_ver = FALSE WHERE is_latest_ver = TRUE')

        con.execute(
            f"""
            CREATE OR REPLACE TEMP VIEW stg_customers_raw AS
            SELECT
                *,
                NOW() AS db_ingested_at,
                {batch}::INTEGER AS _batch_id,
                {next_ver}::INTEGER AS ver,
                TRUE AS is_latest_ver
            FROM read_csv_auto('{sources["customers"].as_posix()}', header=true, all_varchar=false)
            """
        )
        _ingest_with_dlq(
            con,
            bronze_schema,
            "customers",
            "stg_customers_raw",
            bad_predicate="id IS NULL",
            dlq_select_exprs="""
                'customers' AS source_table,
                CAST(id AS VARCHAR) AS event_id,
                _batch_id,
                'missing_id' AS error_reason,
                TO_JSON(STRUCT_PACK(id := id, email := email, ver := ver)) AS raw_payload,
                NOW() AS captured_at
            """,
        )

    finally:
        con.close()


def main() -> int:
    args = parse_args()
    if args.initiate:
        initiate_db(env=args.env, db_path=args.db, sql_dir=args.sql_dir)
    else:
        ingest_batch(
            env=args.env,
            batch=args.batch,
            db_path=args.db,
            data_dir=args.data_dir,
            plan_only=args.plan,
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
