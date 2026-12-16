-- Load the raw file and the reference list into DuckDB.
-- Run from the repository root: duckdb retail.duckdb < sql/staging/00_load_duckdb.sql

CREATE OR REPLACE TABLE raw_transactions AS
SELECT * FROM read_parquet('data/processed/online_retail_raw.parquet');

CREATE OR REPLACE TABLE ref_non_product_codes AS
SELECT * FROM read_csv('data/reference/non_product_codes.csv', header = true, all_varchar = true);
