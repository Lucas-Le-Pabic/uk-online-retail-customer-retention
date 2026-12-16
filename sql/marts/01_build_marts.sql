-- Analysis tables built from the staging tables (DuckDB syntax).
-- Input: stg_purchases, stg_cancellations
-- Output: mart_invoices, mart_customers, mart_cohort_retention, mart_purchase_gaps

-- 1. One row per invoice.
--    Each invoice has a single customer and country (checked in sql/checks/02_check_marts.sql).
--    64 invoices have lines with slightly different timestamps: the first one is kept.
CREATE OR REPLACE TABLE mart_invoices AS
SELECT invoice,
       customer_id,
       MIN(invoice_date)  AS invoice_date,
       MIN(country)       AS country,
       COUNT(*)           AS n_lines,
       SUM(line_revenue)  AS invoice_revenue
FROM stg_purchases
GROUP BY invoice, customer_id;

-- 2. One row per customer.
--    Cohort = month of the first purchase observed in the data.
--    Country = country of the first invoice (13 customers have more than one).
CREATE OR REPLACE TABLE mart_customers AS
WITH ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY invoice_date, invoice) AS invoice_rank
    FROM mart_invoices
),
cancellations AS (
    SELECT customer_id, SUM(line_revenue) AS cancelled_revenue
    FROM stg_cancellations
    GROUP BY customer_id
),
customers AS (
    SELECT customer_id,
           MIN(invoice_date)                                          AS first_purchase,
           MAX(invoice_date)                                          AS last_purchase,
           COUNT(*)                                                   AS n_invoices,
           SUM(invoice_revenue)                                       AS gross_revenue,
           MAX(CASE WHEN invoice_rank = 1 THEN country END)           AS country,
           MAX(CASE WHEN invoice_rank = 1 THEN invoice_revenue END)   AS first_invoice_revenue
    FROM ranked
    GROUP BY customer_id
)
SELECT c.*,
       CAST(DATE_TRUNC('month', c.first_purchase) AS DATE)   AS cohort_month,
       -- Decision 2026-12-13: the December 2009 cohort is left-censored.
       -- The data starts on 2009-12-01, so many of these customers were already
       -- buying before: they are existing customers, not new ones.
       -- Kept in the table, excluded from cohort comparisons.
       CAST(DATE_TRUNC('month', c.first_purchase) AS DATE) = DATE '2009-12-01'
                                                             AS is_left_censored_cohort,
       COALESCE(x.cancelled_revenue, 0)                      AS cancelled_revenue,
       c.gross_revenue + COALESCE(x.cancelled_revenue, 0)    AS net_revenue
FROM customers AS c
LEFT JOIN cancellations AS x USING (customer_id);

-- 3. Cohort retention: share of each cohort buying again n months after its first month.
--    December 2011 is excluded as an activity month: the data stops on 2011-12-09.
CREATE OR REPLACE TABLE mart_cohort_retention AS
WITH activity AS (
    SELECT DISTINCT
           i.customer_id,
           c.cohort_month,
           CAST(DATE_TRUNC('month', i.invoice_date) AS DATE) AS activity_month
    FROM mart_invoices AS i
    JOIN mart_customers AS c USING (customer_id)
),
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS cohort_customers
    FROM mart_customers
    GROUP BY cohort_month
)
SELECT a.cohort_month,
       DATE_DIFF('month', a.cohort_month, a.activity_month)     AS months_since_first,
       COUNT(*)                                                 AS active_customers,
       s.cohort_customers,
       ROUND(COUNT(*) / s.cohort_customers, 4)                  AS retention_rate,
       a.cohort_month = DATE '2009-12-01'                       AS is_left_censored_cohort
FROM activity AS a
JOIN cohort_size AS s USING (cohort_month)
WHERE a.activity_month <= DATE '2011-11-01'
GROUP BY a.cohort_month, months_since_first, s.cohort_customers, is_left_censored_cohort
ORDER BY a.cohort_month, months_since_first;

-- 4. Gaps between purchase days of the same customer.
--    Several invoices on the same day count as one purchase day,
--    so a split order does not create a 0-day gap.
CREATE OR REPLACE TABLE mart_purchase_gaps AS
WITH purchase_days AS (
    SELECT DISTINCT customer_id, CAST(invoice_date AS DATE) AS purchase_date
    FROM mart_invoices
)
SELECT customer_id,
       purchase_date,
       LAG(purchase_date) OVER (PARTITION BY customer_id ORDER BY purchase_date) AS previous_purchase_date,
       DATE_DIFF('day',
                 LAG(purchase_date) OVER (PARTITION BY customer_id ORDER BY purchase_date),
                 purchase_date)                                                 AS days_since_previous
FROM purchase_days;
