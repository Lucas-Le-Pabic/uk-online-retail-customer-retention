-- Robustness check: do the conclusions hold without the largest accounts? (DuckDB syntax)
-- Input: stg_purchases, mart_customers, mart_invoices, mart_rfm
-- Output: mart_large_accounts, mart_robustness

-- Decision 2026-12-15: two separate tests, rules set before looking at their effect.
--   A. top 1% of customers by net revenue           -> "largest customers"
--   B. top 5% of customers by units per invoice      -> "bulk buyers" (wholesale behaviour)
-- RFM scores and segments are NOT recomputed: definitions stay fixed,
-- only the population changes.

-- 1. Flags per customer
CREATE OR REPLACE TABLE mart_large_accounts AS
WITH volume AS (
    SELECT customer_id,
           SUM(quantity) / COUNT(DISTINCT invoice) AS units_per_invoice
    FROM stg_purchases
    GROUP BY customer_id
),
base AS (
    SELECT c.customer_id, c.net_revenue, v.units_per_invoice
    FROM mart_customers AS c
    JOIN volume AS v USING (customer_id)
),
cut AS (
    SELECT QUANTILE_CONT(net_revenue, 0.99)       AS revenue_p99,
           QUANTILE_CONT(units_per_invoice, 0.95) AS units_per_invoice_p95
    FROM base
)
SELECT b.*,
       cut.revenue_p99,
       cut.units_per_invoice_p95,
       b.net_revenue >= cut.revenue_p99                 AS is_top1_revenue,
       b.units_per_invoice >= cut.units_per_invoice_p95 AS is_bulk_buyer
FROM base AS b
CROSS JOIN cut;

-- 2. Same indicators for three populations, in long format
CREATE OR REPLACE TABLE mart_robustness AS
WITH scenarios AS (
    SELECT 'all_customers' AS scenario, customer_id FROM mart_large_accounts
    UNION ALL
    SELECT 'without_top1_revenue', customer_id FROM mart_large_accounts WHERE NOT is_top1_revenue
    UNION ALL
    SELECT 'without_bulk_buyers', customer_id FROM mart_large_accounts WHERE NOT is_bulk_buyer
),
rfm AS (
    SELECT s.scenario, m.*
    FROM scenarios AS s
    JOIN mart_rfm AS m USING (customer_id)
),
customers AS (
    SELECT scenario, 'customers' AS indicator, 'all' AS category, COUNT(*) AS value
    FROM rfm
    GROUP BY scenario
),
status_share AS (
    SELECT scenario, 'status_share_customers', status,
           COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY scenario)
    FROM rfm
    GROUP BY scenario, status
),
segment_share_customers AS (
    SELECT scenario, 'segment_share_customers', rfm_segment,
           COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY scenario)
    FROM rfm
    GROUP BY scenario, rfm_segment
),
segment_share_revenue AS (
    SELECT scenario, 'segment_share_net_revenue', rfm_segment,
           SUM(net_revenue) / SUM(SUM(net_revenue)) OVER (PARTITION BY scenario)
    FROM rfm
    GROUP BY scenario, rfm_segment
),
at_risk_mix AS (
    SELECT scenario, 'at_risk_share_by_segment', rfm_segment,
           COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY scenario)
    FROM rfm
    WHERE status = 'at_risk'
    GROUP BY scenario, rfm_segment
),
-- Retention at M+3 and M+6, all cohorts pooled (weighted by cohort size).
-- December 2009 cohort excluded (left-censored), December 2011 excluded (partial month).
cohorts AS (
    SELECT s.scenario, c.cohort_month, COUNT(*) AS cohort_customers
    FROM scenarios AS s
    JOIN mart_customers AS c USING (customer_id)
    WHERE NOT c.is_left_censored_cohort
    GROUP BY s.scenario, c.cohort_month
),
activity AS (
    SELECT s.scenario, c.cohort_month,
           DATE_DIFF('month', c.cohort_month, CAST(DATE_TRUNC('month', i.invoice_date) AS DATE)) AS months_since_first,
           COUNT(DISTINCT i.customer_id) AS active_customers
    FROM scenarios AS s
    JOIN mart_invoices AS i USING (customer_id)
    JOIN mart_customers AS c USING (customer_id)
    WHERE NOT c.is_left_censored_cohort
      AND i.invoice_date < DATE '2011-12-01'
    GROUP BY s.scenario, c.cohort_month, months_since_first
),
horizons AS (
    SELECT * FROM (VALUES (3), (6)) AS h(months_since_first)
),
retention AS (
    SELECT co.scenario, 'retention_pooled', 'M+' || CAST(h.months_since_first AS VARCHAR),
           SUM(COALESCE(a.active_customers, 0)) / SUM(co.cohort_customers)
    FROM cohorts AS co
    CROSS JOIN horizons AS h
    LEFT JOIN activity AS a
           ON a.scenario = co.scenario
          AND a.cohort_month = co.cohort_month
          AND a.months_since_first = h.months_since_first
    WHERE co.cohort_month + TO_MONTHS(h.months_since_first) <= DATE '2011-11-01'
    GROUP BY co.scenario, h.months_since_first
)
SELECT scenario, indicator, category, ROUND(value, 4) AS value
FROM (
    SELECT * FROM customers
    UNION ALL SELECT * FROM status_share
    UNION ALL SELECT * FROM segment_share_customers
    UNION ALL SELECT * FROM segment_share_revenue
    UNION ALL SELECT * FROM at_risk_mix
    UNION ALL SELECT * FROM retention
)
ORDER BY indicator, category, scenario;
