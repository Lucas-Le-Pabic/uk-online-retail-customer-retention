-- Checks on the analysis tables. Each query should return 0 (or TRUE).

-- 1. Each invoice belongs to one customer and one country
SELECT COUNT(*) AS invoices_with_several_customers_or_countries
FROM (
    SELECT invoice
    FROM stg_purchases
    GROUP BY invoice
    HAVING COUNT(DISTINCT customer_id) > 1 OR COUNT(DISTINCT country) > 1
);

-- 2. Revenue is the same in staging and in the invoice table
SELECT ABS((SELECT SUM(line_revenue) FROM stg_purchases)
         - (SELECT SUM(invoice_revenue) FROM mart_invoices)) < 0.01 AS revenue_reconciles;

-- 3. Cohort sizes add up to the number of customers
SELECT (SELECT SUM(cohort_customers)
        FROM (SELECT DISTINCT cohort_month, cohort_customers FROM mart_cohort_retention))
     = (SELECT COUNT(*) FROM mart_customers WHERE cohort_month <= DATE '2011-11-01') AS cohorts_reconcile;

-- 4. Month 0 retention is 100% for every cohort
SELECT COUNT(*) AS cohorts_not_at_100_pct_in_month_0
FROM mart_cohort_retention
WHERE months_since_first = 0 AND retention_rate <> 1;

-- 5. No negative or zero gap between purchase days
SELECT COUNT(*) AS gaps_le_0
FROM mart_purchase_gaps
WHERE days_since_previous <= 0;

-- 6. The at-risk threshold is lower than the lapsed threshold
SELECT at_risk_after_days < lapsed_after_days AS thresholds_ordered
FROM mart_churn_thresholds;

-- 7. Every customer has exactly one status
SELECT (SELECT COUNT(*) FROM mart_customer_status) = (SELECT COUNT(*) FROM mart_customers) AS one_status_per_customer;

-- 8. Every customer has one RFM score and one segment
SELECT (SELECT COUNT(*) FROM mart_rfm WHERE rfm_segment IS NOT NULL) = (SELECT COUNT(*) FROM mart_customers) AS one_segment_per_customer;

-- 9. Equal values never get different scores (ties respected)
SELECT COUNT(*) AS frequency_values_with_several_scores
FROM (SELECT n_invoices FROM mart_rfm GROUP BY n_invoices HAVING COUNT(DISTINCT f_score) > 1);

-- 10. Large-account groups have the expected size (about 1% and 5% of customers)
SELECT ROUND(AVG(CASE WHEN is_top1_revenue THEN 1 ELSE 0 END), 3) BETWEEN 0.009 AND 0.011
   AND ROUND(AVG(CASE WHEN is_bulk_buyer   THEN 1 ELSE 0 END), 3) BETWEEN 0.049 AND 0.051 AS large_account_groups_sized
FROM mart_large_accounts;
