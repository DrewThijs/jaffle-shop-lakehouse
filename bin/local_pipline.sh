#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DBT_DIR="$REPO_ROOT/dbt"

# Resolve Python & dbt executables (supports .venv on Windows and Unix)
if [[ -x "$REPO_ROOT/.venv/Scripts/python.exe" ]]; then
  PYTHON_BIN="$REPO_ROOT/.venv/Scripts/python.exe"
  DBT_BIN="$REPO_ROOT/.venv/Scripts/dbt.exe"
elif [[ -x "$REPO_ROOT/.venv/bin/python" ]]; then
  PYTHON_BIN="$REPO_ROOT/.venv/bin/python"
  DBT_BIN="$REPO_ROOT/.venv/bin/dbt"
else
  PYTHON_BIN="${PYTHON_BIN:-python}"
  DBT_BIN="${DBT_BIN:-dbt}"
fi

ENV_NAME="prod"
LAYER="all"
BATCH="1"
STEP="all"
INITIATE=false

usage() {
  cat <<EOF
Usage: ./bin/local_pipline.sh [options]

Options:
  --initiate                        Drop all tables, deploy empty schemas/tables only (0 rows)
  --env <name>                      Target environment prefix (default: prod)
  --layer <bronze|silver|gold|all>  Pipeline layer to run (default: all)
  --batch <1|2>                     Source batch for bronze ingestion (default: 1)
  --step <lint|plan|deploy|all>     Stage step to execute per layer (default: all)
  -h, --help                        Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --initiate)
      INITIATE=true
      shift
      ;;
    --env)
      ENV_NAME="$2"
      shift 2
      ;;
    --layer)
      LAYER="$2"
      shift 2
      ;;
    --batch)
      BATCH="$2"
      shift 2
      ;;
    --step)
      STEP="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage
      exit 1
      ;;
  esac
done

# Convert POSIX /mnt/... paths to Windows paths when calling Windows .exe from WSL
to_native_path() {
  local p="$1"
  if [[ "$PYTHON_BIN" == *.exe ]] && command -v wslpath >/dev/null 2>&1; then
    wslpath -w "$p"
  else
    echo "$p"
  fi
}

export DBT_ENV="$ENV_NAME"
export DUCKDB_PATH="$(to_native_path "$REPO_ROOT/data/warehouse.duckdb")"
export WSLENV="DBT_ENV:DUCKDB_PATH"
INGEST_SCRIPT="$(to_native_path "$REPO_ROOT/src/py/ingest_bronze.py")"
VALIDATE_GOLD_SCRIPT="$(to_native_path "$REPO_ROOT/src/py/validate_gold.py")"
DBT_DIR_NATIVE="$(to_native_path "$DBT_DIR")"

LOG_DIR="$REPO_ROOT/logs"
mkdir -p "$LOG_DIR"
RUN_TS="$(date +%Y%m%d_%H%M%S)"

run_dbt() {
  (cd "$DBT_DIR" && "$DBT_BIN" "$@" --profiles-dir "$DBT_DIR_NATIVE")
}

if [[ "$INITIATE" == true ]]; then
  LOG_FILE="$LOG_DIR/${RUN_TS}_${ENV_NAME}_initiate.log"
  {
    echo "=== [initiate] Resetting DuckDB and deploying empty schemas from sql/ (0 rows) ==="
    "$PYTHON_BIN" "$INGEST_SCRIPT" --env "$ENV_NAME" --db "$DUCKDB_PATH" --initiate
    echo "=== [initiate] Done: all tables deployed from sql/ with 0 rows ==="
  } 2>&1 | tee "$LOG_FILE"
  exit "${PIPESTATUS[0]}"
fi

run_bronze_step() {
  local s="$1"
  case "$s" in
    lint)
      echo "=== [bronze][lint] Validating Python ingestion script & batch $BATCH CSVs ==="
      "$PYTHON_BIN" -m py_compile "$INGEST_SCRIPT"
      for f in cdc_orders.csv cdc_payments.csv customers.csv; do
        if [[ ! -f "$REPO_ROOT/data/batch_${BATCH}/${f}" ]]; then
          echo "Missing file: data/batch_${BATCH}/${f}" >&2
          exit 1
        fi
      done
      echo "[bronze][lint] OK"
      ;;
    plan)
      echo "=== [bronze][plan] Ingestion plan ==="
      "$PYTHON_BIN" "$INGEST_SCRIPT" --env "$ENV_NAME" --batch "$BATCH" --db "$DUCKDB_PATH" --plan
      ;;
    deploy)
      echo "=== [bronze][deploy] Ingesting batch $BATCH into DuckDB ==="
      "$PYTHON_BIN" "$INGEST_SCRIPT" --env "$ENV_NAME" --batch "$BATCH" --db "$DUCKDB_PATH"
      run_dbt test --select "source:bronze"
      ;;
  esac
}

run_silver_step() {
  local s="$1"
  case "$s" in
    lint)
      echo "=== [silver][lint] Parsing and compiling dbt silver models ==="
      run_dbt parse
      run_dbt compile --select models/silver
      ;;
    plan)
      echo "=== [silver][plan] Silver layer execution plan (${ENV_NAME}_silver) ==="
      echo "  - ${ENV_NAME}_silver.orders    : SCD Type 1 (MERGE, strict DDL)"
      echo "  - ${ENV_NAME}_silver.payments  : SCD Type 1 (MERGE, strict DDL, schema evolution)"
      echo "  - ${ENV_NAME}_silver.customers : SCD Type 0 (OVERWRITE from is_latest_ver=TRUE)"
      echo "  - ${ENV_NAME}_silver.dlq       : Bad-event capture table"
      run_dbt ls --select models/silver
      ;;
    deploy)
      echo "=== [silver][deploy] Running and testing dbt silver models ==="
      run_dbt run --select models/silver
      run_dbt test --select models/silver
      ;;
  esac
}

run_gold_step() {
  local s="$1"
  case "$s" in
    lint)
      echo "=== [gold][lint] Parsing and compiling dbt gold models ==="
      run_dbt parse
      run_dbt compile --select models/gold
      ;;
    plan)
      echo "=== [gold][plan] Gold layer execution plan (${ENV_NAME}_gold) ==="
      echo "  - ${ENV_NAME}_gold.f_orders              : Non-deleted current-state orders (+ payment_id)"
      echo "  - ${ENV_NAME}_gold.f_payments            : Non-deleted payments (+ is_payment_completed)"
      echo "  - ${ENV_NAME}_gold.d_customers           : PII-masked customer dimension"
      echo "  - ${ENV_NAME}_gold.finance_daily_revenue : Finance reference CSV ingested in Gold"
      echo "  - ${ENV_NAME}_gold.f_daily_revenue       : Finance daily revenue agg + truth validation"
      echo "  - ${ENV_NAME}_gold.f_agg_daily_orders  : Daily orders agg (APPEND)"
      echo "  - ${ENV_NAME}_gold.f_agg_weekly_orders : Weekly orders agg (APPEND)"
      echo "  - ${ENV_NAME}_gold.f_agg_monthly_orders: Monthly orders agg (APPEND)"
      echo "  - ${ENV_NAME}_gold.f_agg_orders_by_user: Orders by user (OVERWRITE)"
      echo "  - ${ENV_NAME}_gold.f_agg_orders_by_status: Orders by status (OVERWRITE)"
      run_dbt ls --select models/gold
      ;;
    deploy)
      echo "=== [gold][deploy] Running and testing dbt gold models ==="
      run_dbt run --select models/gold
      "$PYTHON_BIN" "$VALIDATE_GOLD_SCRIPT" --env "$ENV_NAME" --db "$DUCKDB_PATH"
      run_dbt test --select models/gold
      ;;
  esac
}

execute_layer() {
  local target_layer="$1"
  local steps_to_run=()
  if [[ "$STEP" == "all" ]]; then
    steps_to_run=(lint plan deploy)
  else
    steps_to_run=("$STEP")
  fi

  for s in "${steps_to_run[@]}"; do
    local log_file="$LOG_DIR/${RUN_TS}_${ENV_NAME}_batch${BATCH}_${target_layer}_${s}.log"
    case "$target_layer" in
      bronze) run_bronze_step "$s" 2>&1 | tee "$log_file"; exit_code="${PIPESTATUS[0]}" ;;
      silver) run_silver_step "$s" 2>&1 | tee "$log_file"; exit_code="${PIPESTATUS[0]}" ;;
      gold)   run_gold_step "$s"   2>&1 | tee "$log_file"; exit_code="${PIPESTATUS[0]}" ;;
      *)
        echo "Invalid layer: $target_layer" >&2
        exit 1
        ;;
    esac
    if [[ "$exit_code" -ne 0 ]]; then
      exit "$exit_code"
    fi
  done
}

case "$LAYER" in
  bronze|silver|gold)
    execute_layer "$LAYER"
    ;;
  all)
    execute_layer bronze
    execute_layer silver
    execute_layer gold
    ;;
  *)
    echo "Invalid layer: $LAYER (expected bronze|silver|gold|all)" >&2
    exit 1
    ;;
esac
