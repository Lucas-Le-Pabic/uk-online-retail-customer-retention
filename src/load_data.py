"""Load Online Retail II (UCI, id 502) from Excel into a single flat file.

Reads both sheets, keeps every row as-is (no cleaning here), adds the sheet
name, and writes data/processed/online_retail_raw.parquet.
Use --csv to write a gzipped CSV instead (if pyarrow is not installed).

Usage: python src/load_data.py [--csv]
"""
import sys
from pathlib import Path

import pandas as pd

RAW = Path("data/raw/online_retail_II.xlsx")
OUT_DIR = Path("data/processed")
EXPECTED_ROWS = 1_067_371  # figure published on the UCI dataset page

COLUMNS = {
    "Invoice": "invoice",
    "StockCode": "stock_code",
    "Description": "description",
    "Quantity": "quantity",
    "InvoiceDate": "invoice_date",
    "Price": "price",
    "Customer ID": "customer_id",
    "Country": "country",
}


def main(as_csv: bool) -> None:
    sheets = pd.read_excel(
        RAW,
        sheet_name=None,
        dtype={"Invoice": str, "StockCode": str, "Description": str, "Country": str},
    )
    frames = []
    for name, df in sheets.items():
        df = df.rename(columns=COLUMNS)
        df["source_sheet"] = name
        frames.append(df)
        print(f"{name}: {len(df):,} rows")

    data = pd.concat(frames, ignore_index=True)
    # Customer ID is read as float because of missing values: store as nullable integer
    data["customer_id"] = data["customer_id"].astype("Int64")

    print(f"Total: {len(data):,} rows (UCI page: {EXPECTED_ROWS:,})")
    assert len(data) == EXPECTED_ROWS, "Row count differs from the UCI page"

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if as_csv:
        path = OUT_DIR / "online_retail_raw.csv.gz"
        data.to_csv(path, index=False)
    else:
        path = OUT_DIR / "online_retail_raw.parquet"
        data.to_parquet(path, index=False)
    print(f"Written: {path}")


if __name__ == "__main__":
    main(as_csv="--csv" in sys.argv)
