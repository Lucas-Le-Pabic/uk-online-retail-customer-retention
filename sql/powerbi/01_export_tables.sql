-- Tables for the Power BI dashboard, exported as CSV to powerbi/data/ (DuckDB syntax).
-- Run with: python src/export_powerbi.py (after src/run_sql.py and src/bgnbd.py)

-- 1. One row per customer: everything the dashboard filters or ranks on
CREATE OR REPLACE TABLE pbi_customers AS
WITH second_purchase AS (
    SELECT customer_id, days_since_previous AS days_to_second_purchase
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY purchase_date) AS purchase_rank
        FROM mart_purchase_gaps
    )
    WHERE purchase_rank = 2
),
reference AS (
    SELECT CAST(MAX(invoice_date) AS DATE) AS reference_date FROM mart_invoices
)
SELECT c.customer_id,
       c.country,
       c.cohort_month,
       c.is_left_censored_cohort,
       CAST(c.first_purchase AS DATE)                     AS first_purchase_date,
       CAST(c.last_purchase AS DATE)                      AS last_purchase_date,
       c.n_invoices,
       ROUND(c.net_revenue, 2)                            AS net_revenue,
       r.days_since_last_purchase,
       r.status,
       r.r_score,
       r.f_score,
       r.m_score,
       r.rfm_segment,
       s.days_to_second_purchase,
       DATE_DIFF('day', CAST(c.first_purchase AS DATE), ref.reference_date)
           >= (SELECT at_risk_after_days FROM mart_churn_thresholds) AS observable_88_days,
       l.is_top1_revenue,
       l.is_bulk_buyer,
       ROUND(b.p_alive, 4)                                AS p_alive,
       ROUND(b.expected_purchases_90d, 3)                 AS expected_purchases_90d,
       ROUND(b.expected_revenue_90d, 2)                   AS expected_revenue_90d
FROM mart_customers AS c
JOIN mart_rfm AS r USING (customer_id)
JOIN mart_large_accounts AS l USING (customer_id)
LEFT JOIN model_bgnbd_scores AS b USING (customer_id)
LEFT JOIN second_purchase AS s USING (customer_id)
CROSS JOIN reference AS ref;

-- 2. One row per invoice: revenue over time
CREATE OR REPLACE TABLE pbi_invoices AS
SELECT invoice,
       customer_id,
       CAST(invoice_date AS DATE)      AS invoice_date,
       ROUND(invoice_revenue, 2)       AS invoice_revenue
FROM mart_invoices;

-- 3. Cohort retention matrix
CREATE OR REPLACE TABLE pbi_cohort_retention AS
SELECT cohort_month, months_since_first, active_customers, cohort_customers, is_left_censored_cohort
FROM mart_cohort_retention;

-- 4. Second-purchase curve and thresholds
CREATE OR REPLACE TABLE pbi_second_purchase_curve AS
SELECT day, ROUND(share_returned, 4) AS share_returned, customers_observed
FROM mart_second_purchase_curve;

CREATE OR REPLACE TABLE pbi_thresholds AS
SELECT at_risk_after_days, lapsed_after_days FROM mart_churn_thresholds;

COPY pbi_customers             TO 'powerbi/data/customers.csv'             (HEADER, DELIMITER ',');
COPY pbi_invoices              TO 'powerbi/data/invoices.csv'              (HEADER, DELIMITER ',');
COPY pbi_cohort_retention      TO 'powerbi/data/cohort_retention.csv'      (HEADER, DELIMITER ',');
COPY pbi_second_purchase_curve TO 'powerbi/data/second_purchase_curve.csv' (HEADER, DELIMITER ',');
COPY pbi_thresholds            TO 'powerbi/data/thresholds.csv'            (HEADER, DELIMITER ',');
