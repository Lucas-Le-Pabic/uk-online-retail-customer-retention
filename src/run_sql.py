"""Run the project's SQL files, in order, against the local DuckDB database,
then run the data-quality checks.

Usage (from the repository root):
    python src/run_sql.py                   # full pipeline: load, staging, marts, checks
    python src/run_sql.py path/to/file.sql  # runs only the given file(s)
"""
import sys
from pathlib import Path

import duckdb

DB = "retail.duckdb"

# Load from Parquet if it exists, otherwise from the gzipped CSV
LOAD_FILE = (
    "sql/staging/00_load_duckdb.sql"
    if Path("data/processed/online_retail_raw.parquet").exists()
    else "sql/staging/00_load_duckdb_csv.sql"
)
DEFAULT_FILES = [
    LOAD_FILE,
    "sql/staging/01_clean_transactions.sql",
    "sql/marts/01_build_marts.sql",
    "sql/marts/02_customer_status.sql",
    "sql/marts/03_rfm.sql",
    "sql/marts/04_robustness.sql",
    "sql/marts/05_second_purchase_curve.sql",
    "sql/model/01_bgnbd_input.sql",
    "sql/report/01_report_numbers.sql",
]
CHECK_FILE = "sql/checks/02_check_marts.sql"
TABLES = [
    "raw_transactions", "stg_transactions", "stg_purchases", "stg_cancellations",
    "mart_invoices", "mart_customers", "mart_cohort_retention", "mart_purchase_gaps",
    "mart_churn_thresholds", "mart_customer_status",
    "mart_rfm_cutpoints", "mart_rfm", "mart_rfm_summary",
    "mart_large_accounts", "mart_robustness", "mart_second_purchase_curve", "model_bgnbd_input", "report_numbers",
]


def run_checks(con: duckdb.DuckDBPyConnection, path: str) -> None:
    print(f"\nChecks ({path}):")
    for statement in Path(path).read_text(encoding="utf-8").split(";"):
        if "SELECT" not in statement:
            continue
        cursor = con.execute(statement)
        name = cursor.description[0][0]
        value = cursor.fetchall()[0][0]
        print(f"  {name:45s} {value}")


def main(files: list[str], with_checks: bool) -> None:
    con = duckdb.connect(DB)
    for f in files:
        print(f"Running {f}")
        con.execute(Path(f).read_text(encoding="utf-8"))

    print("\nRow counts:")
    existing = {row[0] for row in con.execute("SHOW TABLES").fetchall()}
    for table in TABLES:
        if table in existing:
            n = con.execute(f"SELECT COUNT(*) FROM {table}").fetchall()[0][0]
            print(f"  {table:25s} {n:>10,}")

    if with_checks and "mart_robustness" in existing:
        run_checks(con, CHECK_FILE)

    if with_checks and "report_numbers" in existing:
        print("\nReport numbers:")
        for metric, value in con.execute("SELECT metric, value FROM report_numbers").fetchall():
            print(f"  {metric:50s} {value:,.4f}")
    con.close()


if __name__ == "__main__":
    args = sys.argv[1:]
    main(args or DEFAULT_FILES, with_checks=not args)
