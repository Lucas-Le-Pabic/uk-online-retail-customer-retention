-- Cleaning rules validated on 2026-12-13 (see docs/cleaning_log.md).
-- Input: raw_transactions, ref_non_product_codes
-- Output: stg_transactions (all lines, deduplicated)
--         stg_purchases (rows used for retention)
--         stg_cancellations (kept apart, used for net revenue)

-- Rule 1: the two sheets overlap on 2010-12-01 to 2010-12-09.
--         Keep those days from the 'Year 2010-2011' sheet only.
-- Rule 5a: remove exact duplicate rows.
DROP TABLE IF EXISTS stg_transactions;
CREATE TABLE stg_transactions AS
SELECT DISTINCT
       invoice, stock_code, description, quantity, invoice_date, price, customer_id, country
FROM raw_transactions
WHERE NOT (source_sheet = 'Year 2009-2010' AND invoice_date >= '2010-12-01');

-- Rule 2: customer ID required.
-- Rule 4: non-product codes excluded (reviewed list in data/reference/).
-- Standard invoices only, with positive quantity and price.
DROP TABLE IF EXISTS stg_purchases;
CREATE TABLE stg_purchases AS
SELECT t.*,
       t.quantity * t.price AS line_revenue
FROM stg_transactions AS t
WHERE t.customer_id IS NOT NULL
  AND t.invoice NOT LIKE 'C%'
  AND t.invoice NOT LIKE 'A%'
  AND t.stock_code NOT IN (SELECT stock_code FROM ref_non_product_codes)
  AND t.quantity > 0
  AND t.price > 0;

-- Rule 3: cancellations kept in a separate table (not counted as purchases).
DROP TABLE IF EXISTS stg_cancellations;
CREATE TABLE stg_cancellations AS
SELECT t.*,
       t.quantity * t.price AS line_revenue   -- negative
FROM stg_transactions AS t
WHERE t.customer_id IS NOT NULL
  AND t.invoice LIKE 'C%'
  AND t.stock_code NOT IN (SELECT stock_code FROM ref_non_product_codes);
