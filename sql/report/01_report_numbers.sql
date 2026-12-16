-- Every figure quoted in the report that is not read directly from a mart table.
-- Output: report_numbers (metric, value). Printed at the end of src/run_sql.py.

CREATE OR REPLACE TABLE report_numbers AS
WITH new_customers AS (
    SELECT * FROM mart_customers WHERE NOT is_left_censored_cohort
),
second_purchase AS (
    SELECT g.customer_id, g.days_since_previous
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY purchase_date) AS purchase_rank
        FROM mart_purchase_gaps
    ) AS g
    JOIN new_customers AS c USING (customer_id)
    WHERE g.purchase_rank = 2
),
-- New customers whose first purchase is at least 88 days (at-risk threshold)
-- before the end of the data, so the whole window is observable.
second_within_window AS (
    SELECT c.customer_id, g.days_since_previous AS days_to_second_purchase
    FROM new_customers AS c
    LEFT JOIN (
        SELECT customer_id, days_since_previous,
               ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY purchase_date) AS purchase_rank
        FROM mart_purchase_gaps
    ) AS g
      ON g.customer_id = c.customer_id AND g.purchase_rank = 2
    WHERE DATE_DIFF('day', CAST(c.first_purchase AS DATE),
                    (SELECT CAST(MAX(invoice_date) AS DATE) FROM mart_invoices))
          >= (SELECT at_risk_after_days FROM mart_churn_thresholds)
),
loyal_at_risk AS (
    SELECT * FROM mart_rfm WHERE rfm_segment = 'loyal' AND status = 'at_risk'
),
cannot_lose AS (
    SELECT * FROM mart_rfm WHERE rfm_segment = 'cannot_lose'
)
SELECT 'customers' AS metric, CAST(COUNT(*) AS DOUBLE) AS value FROM mart_customers
UNION ALL SELECT 'new_customers_excl_dec_2009', COUNT(*) FROM new_customers
UNION ALL SELECT 'new_customers_share_one_invoice', AVG(CASE WHEN n_invoices = 1 THEN 1.0 ELSE 0 END) FROM new_customers
UNION ALL SELECT 'new_customers_with_second_purchase', COUNT(*) FROM second_purchase
UNION ALL SELECT 'median_days_first_to_second_purchase', MEDIAN(days_since_previous) FROM second_purchase
UNION ALL SELECT 'share_second_purchase_within_at_risk_threshold',
       AVG(CASE WHEN days_since_previous <= (SELECT at_risk_after_days FROM mart_churn_thresholds) THEN 1.0 ELSE 0 END)
       FROM second_purchase
UNION ALL SELECT 'median_gap_days_all_repeat_purchases', MEDIAN(days_since_previous) FROM mart_purchase_gaps
UNION ALL SELECT 'dec_2009_cohort_customers', COUNT(*) FROM mart_customers WHERE is_left_censored_cohort
UNION ALL SELECT 'dec_2009_cohort_retention_m12', MAX(retention_rate) FROM mart_cohort_retention
       WHERE is_left_censored_cohort AND months_since_first = 12
UNION ALL SELECT 'new_customers_observable_88_days', COUNT(*) FROM second_within_window
UNION ALL SELECT 'new_customers_second_purchase_within_88_days',
       AVG(CASE WHEN days_to_second_purchase <= (SELECT at_risk_after_days FROM mart_churn_thresholds) THEN 1.0 ELSE 0 END)
       FROM second_within_window
UNION ALL SELECT 'loyal_share_of_at_risk_net_revenue',
       (SELECT SUM(net_revenue) FROM loyal_at_risk) / SUM(net_revenue) FROM mart_rfm WHERE status = 'at_risk'
UNION ALL SELECT 'loyal_at_risk_customers', COUNT(*) FROM loyal_at_risk
UNION ALL SELECT 'loyal_at_risk_median_invoices', MEDIAN(n_invoices) FROM loyal_at_risk
UNION ALL SELECT 'loyal_at_risk_median_net_revenue', MEDIAN(net_revenue) FROM loyal_at_risk
UNION ALL SELECT 'loyal_at_risk_total_net_revenue', SUM(net_revenue) FROM loyal_at_risk
UNION ALL SELECT 'cannot_lose_customers', COUNT(*) FROM cannot_lose
UNION ALL SELECT 'cannot_lose_median_days_since_last_purchase', MEDIAN(days_since_last_purchase) FROM cannot_lose
UNION ALL SELECT 'cannot_lose_median_invoices', MEDIAN(n_invoices) FROM cannot_lose
UNION ALL SELECT 'cannot_lose_total_net_revenue', SUM(net_revenue) FROM cannot_lose
UNION ALL SELECT 'top1_revenue_share_of_net_revenue',
       SUM(CASE WHEN is_top1_revenue THEN net_revenue ELSE 0 END) / SUM(net_revenue) FROM mart_large_accounts
UNION ALL SELECT 'bulk_buyers_share_of_net_revenue',
       SUM(CASE WHEN is_bulk_buyer THEN net_revenue ELSE 0 END) / SUM(net_revenue) FROM mart_large_accounts;
