"""Gold layer data integrity console logger.

Inspects `<env>_gold.f_orders`, `<env>_gold.d_customers`, and `<env>_gold.f_payments`
and logs console warnings for:
- Orders with missing user info (`user_id` absent from `d_customers`)
- Orders with no payment info (`payment_id IS NULL`)
- In-progress payments (`is_payment_completed = FALSE`)
"""

from __future__ import annotations

import argparse
from pathlib import Path
import sys
import duckdb


REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_DB = REPO_ROOT / "data" / "warehouse.duckdb"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Validate Gold layer referential integrity.")
    parser.add_argument("--env", default="prod", help="Target environment prefix (default: prod)")
    parser.add_argument("--db", type=Path, default=DEFAULT_DB, help="Path to DuckDB database file")
    return parser.parse_args()


def validate_gold(env: str, db_path: Path) -> None:
    gold_schema = f"{env}_gold"
    con = duckdb.connect(str(db_path), read_only=True)
    try:
        missing_users = con.execute(
            f"""
            SELECT o.id AS order_id, o.user_id, o.order_date
            FROM "{gold_schema}"."f_orders" AS o
            LEFT JOIN "{gold_schema}"."d_customers" AS c
                ON o.user_id = c.id
            WHERE c.id IS NULL
            ORDER BY o.id
            """
        ).fetchall()

        if missing_users:
            sample = ", ".join(f"order={r[0]}(user={r[1]})" for r in missing_users[:10])
            print(
                f"[WARN][{gold_schema}] Missing user info: {len(missing_users)} orders have no matching "
                f"customer in {gold_schema}.d_customers (sample: {sample})"
            )
        else:
            print(f"[OK][{gold_schema}] Missing user info: 0 orders")

        missing_payments = con.execute(
            f"""
            SELECT o.id AS order_id, o.order_date, o.status
            FROM "{gold_schema}"."f_orders" AS o
            WHERE o.payment_id IS NULL
            ORDER BY o.order_date, o.id
            """
        ).fetchall()

        if missing_payments:
            dates = sorted({str(r[1]) for r in missing_payments})
            sample = ", ".join(f"order={r[0]}({r[1]})" for r in missing_payments[:10])
            print(
                f"[WARN][{gold_schema}] Missing payment info: {len(missing_payments)} orders have "
                f"payment_id IS NULL across dates [{dates[0]} .. {dates[-1]}] (sample: {sample})"
            )
        else:
            print(f"[OK][{gold_schema}] Missing payment info: 0 orders")

        in_progress = con.execute(
            f"""
            SELECT COUNT(*)
            FROM "{gold_schema}"."f_payments"
            WHERE NOT is_payment_completed
            """
        ).fetchone()
        n_pending = int(in_progress[0]) if in_progress else 0
        print(f"[INFO][{gold_schema}] In-progress payments (is_payment_completed=FALSE): {n_pending}")
    finally:
        con.close()


def main() -> int:
    args = parse_args()
    validate_gold(env=args.env, db_path=args.db)
    return 0


if __name__ == "__main__":
    sys.exit(main())
