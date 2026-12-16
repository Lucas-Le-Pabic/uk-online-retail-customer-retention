-- Data-quality profile of the raw table, before any cleaning.
-- Each query returns one finding. Results are logged in docs/data_profile.md.
-- Table: raw_transactions (output of src/load_data.py)

-- 1. Size and period by sheet
SELECT source_sheet,
       COUNT(*)                  AS n_rows,
       COUNT(DISTINCT invoice)   AS n_invoices,
       MIN(invoice_date)         AS first_date,
       MAX(invoice_date)         AS last_date
FROM raw_transactions
GROUP BY source_sheet;

-- 2. Overlap between the two sheets (same date range in both?)
SELECT source_sheet, COUNT(*) AS n_rows
FROM raw_transactions
WHERE invoice_date >= '2010-12-01' AND invoice_date < '2010-12-10'
GROUP BY source_sheet;

-- 3. Rows that appear in both sheets (all business columns identical)
SELECT COUNT(*) AS n_rows_in_both_sheets
FROM (
    SELECT invoice, stock_code, description, quantity, invoice_date, price, customer_id, country
    FROM raw_transactions WHERE source_sheet = 'Year 2009-2010'
    INTERSECT
    SELECT invoice, stock_code, description, quantity, invoice_date, price, customer_id, country
    FROM raw_transactions WHERE source_sheet = 'Year 2010-2011'
);

-- 4. Missing customer ID
SELECT COUNT(*)                                             AS n_rows,
       SUM(CASE WHEN customer_id IS NULL THEN 1 ELSE 0 END) AS n_missing_customer,
       ROUND(100.0 * SUM(CASE WHEN customer_id IS NULL THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_missing
FROM raw_transactions;

-- 5. Invoice types: cancellations (C), adjustments (A), standard
SELECT CASE WHEN invoice LIKE 'C%' THEN 'C (cancellation)'
            WHEN invoice LIKE 'A%' THEN 'A (adjustment)'
            ELSE 'standard' END                       AS invoice_type,
       COUNT(*)                                       AS n_rows,
       COUNT(DISTINCT invoice)                        AS n_invoices,
       SUM(CASE WHEN quantity < 0 THEN 1 ELSE 0 END)  AS n_negative_qty
FROM raw_transactions
GROUP BY 1;

-- 6. Quantity and price anomalies on standard invoices
SELECT SUM(CASE WHEN quantity <= 0 THEN 1 ELSE 0 END) AS n_qty_le_0,
       SUM(CASE WHEN price = 0 THEN 1 ELSE 0 END)     AS n_price_0,
       SUM(CASE WHEN price < 0 THEN 1 ELSE 0 END)     AS n_price_lt_0
FROM raw_transactions
WHERE invoice NOT LIKE 'C%' AND invoice NOT LIKE 'A%';

-- 7. Non-product stock codes (codes without a leading 5-digit number), by revenue
SELECT stock_code,
       MIN(description)          AS example_description,
       COUNT(*)                  AS n_rows,
       ROUND(SUM(quantity * price), 0) AS revenue_gbp
FROM raw_transactions
WHERE NOT (stock_code GLOB '[0-9][0-9][0-9][0-9][0-9]*')   -- DuckDB: NOT regexp_matches(stock_code, '^[0-9]{5}')
GROUP BY stock_code
ORDER BY n_rows DESC;

-- 8. Exact duplicate rows within the same sheet
SELECT COUNT(*) - COUNT(DISTINCT invoice || '|' || stock_code || '|' || COALESCE(description, '') || '|' ||
                         quantity || '|' || invoice_date || '|' || price || '|' ||
                         COALESCE(CAST(customer_id AS TEXT), '') || '|' || country || '|' || source_sheet)
       AS n_exact_duplicates
FROM raw_transactions;

-- 9. Countries by number of customers
SELECT country,
       COUNT(DISTINCT customer_id) AS n_customers,
       COUNT(*)                    AS n_rows
FROM raw_transactions
GROUP BY country
ORDER BY n_customers DESC;
