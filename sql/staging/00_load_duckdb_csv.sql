-- Alternative to 00_load_duckdb.sql when the raw data is in gzipped CSV
-- (output of: python src/load_data.py --csv). Types are set explicitly
-- because invoice and stock_code mix digits and letters.

CREATE OR REPLACE TABLE raw_transactions AS
SELECT * FROM read_csv(
    'data/processed/online_retail_raw.csv.gz',
    header = true,
    types = {
        'invoice': 'VARCHAR',
        'stock_code': 'VARCHAR',
        'description': 'VARCHAR',
        'quantity': 'BIGINT',
        'invoice_date': 'TIMESTAMP',
        'price': 'DOUBLE',
        'customer_id': 'BIGINT',
        'country': 'VARCHAR',
        'source_sheet': 'VARCHAR'
    }
);

CREATE OR REPLACE TABLE ref_non_product_codes AS
SELECT * FROM read_csv('data/reference/non_product_codes.csv', header = true, all_varchar = true);
