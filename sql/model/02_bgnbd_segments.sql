-- Model scores crossed with the groups targeted by the recommendations (DuckDB syntax).
-- Input: model_bgnbd_scores (written by src/bgnbd.py), mart_rfm
-- Output: model_bgnbd_segments, model_priority_list

CREATE OR REPLACE TABLE model_priority_list AS
SELECT r.customer_id,
       r.rfm_segment,
       r.status,
       r.n_invoices,
       s.frequency                                                  AS repeat_purchase_days,
       r.net_revenue,
       s.p_alive,
       s.expected_purchases_90d,
       s.expected_value_per_purchase,
       s.expected_revenue_90d,
       ROW_NUMBER() OVER (PARTITION BY r.rfm_segment, r.status ORDER BY s.expected_revenue_90d DESC) AS rank_expected_revenue,
       ROW_NUMBER() OVER (PARTITION BY r.rfm_segment, r.status ORDER BY r.net_revenue DESC)          AS rank_past_revenue
FROM mart_rfm AS r
JOIN model_bgnbd_scores AS s USING (customer_id)
WHERE r.status = 'at_risk' OR r.rfm_segment = 'cannot_lose';

CREATE OR REPLACE TABLE model_bgnbd_segments AS
SELECT CASE WHEN rfm_segment = 'cannot_lose' THEN 'cannot_lose' ELSE 'at_risk' END AS population,
       rfm_segment                                               AS segment,
       COUNT(*)                                                  AS customers,
       SUM(CASE WHEN repeat_purchase_days = 0 THEN 1 ELSE 0 END) AS customers_with_one_purchase_day,
       MEDIAN(p_alive)                                           AS median_p_alive,
       SUM(CASE WHEN p_alive >= 0.5 THEN 1 ELSE 0 END)           AS customers_p_alive_50_or_more,
       MEDIAN(expected_purchases_90d)                            AS median_expected_purchases_90d,
       MEDIAN(expected_revenue_90d)                              AS median_expected_revenue_90d,
       SUM(expected_revenue_90d)                                 AS total_expected_revenue_90d,
       SUM(CASE WHEN rank_expected_revenue <= 50 AND rank_past_revenue <= 50 THEN 1 ELSE 0 END)
                                                                 AS top50_in_both_rankings
FROM model_priority_list
GROUP BY 1, 2;
