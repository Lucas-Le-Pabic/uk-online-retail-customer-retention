-- Inactivity thresholds and customer status (DuckDB syntax).
-- Input: mart_invoices, mart_customers, mart_purchase_gaps
-- Output: mart_churn_thresholds, mart_customer_status

-- Decision 2026-12-13: two thresholds, both derived from the data.
--   80th percentile of gaps between purchase days -> "at risk": time to contact
--   90th percentile                               -> "lapsed": unlikely to return
-- quantile_cont interpolates between values (same as pandas' default quantile).
CREATE OR REPLACE TABLE mart_churn_thresholds AS
SELECT ROUND(QUANTILE_CONT(days_since_previous, 0.80)) AS at_risk_after_days,
       ROUND(QUANTILE_CONT(days_since_previous, 0.90)) AS lapsed_after_days,
       COUNT(days_since_previous)                      AS n_gaps
FROM mart_purchase_gaps
WHERE days_since_previous IS NOT NULL;

-- Status of each customer on the last day of the data (2011-12-09).
CREATE OR REPLACE TABLE mart_customer_status AS
WITH reference AS (
    SELECT CAST(MAX(invoice_date) AS DATE) AS reference_date
    FROM mart_invoices
),
recency AS (
    SELECT c.customer_id,
           c.cohort_month,
           c.is_left_censored_cohort,
           c.n_invoices,
           c.net_revenue,
           DATE_DIFF('day', CAST(c.last_purchase AS DATE), r.reference_date) AS days_since_last_purchase
    FROM mart_customers AS c
    CROSS JOIN reference AS r
)
SELECT rc.*,
       CASE
           WHEN rc.days_since_last_purchase > t.lapsed_after_days   THEN 'lapsed'
           WHEN rc.days_since_last_purchase > t.at_risk_after_days  THEN 'at_risk'
           ELSE 'active'
       END AS status
FROM recency AS rc
CROSS JOIN mart_churn_thresholds AS t;
