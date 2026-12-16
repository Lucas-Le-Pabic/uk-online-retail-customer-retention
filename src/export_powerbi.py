"""Export the tables used by the Power BI dashboard to powerbi/data/ as CSV.

Usage (from the repository root, after src/run_sql.py and src/bgnbd.py):
    python src/export_powerbi.py
"""
from pathlib import Path

import duckdb

DB = "retail.duckdb"
SQL = Path("sql/powerbi/01_export_tables.sql")
OUT = Path("powerbi/data")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(DB)
    con.execute(SQL.read_text(encoding="utf-8"))
    for table in ["pbi_customers", "pbi_invoices", "pbi_cohort_retention",
                  "pbi_second_purchase_curve", "pbi_thresholds"]:
        n = con.execute(f"SELECT COUNT(*) FROM {table}").fetchall()[0][0]
        print(f"  {table:28s} {n:>8,} rows")
    con.close()
    print(f"CSV files written to {OUT}/")


if __name__ == "__main__":
    main()
