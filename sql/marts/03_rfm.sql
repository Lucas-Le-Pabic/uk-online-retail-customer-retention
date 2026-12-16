-- RFM scores, segments and crossing with customer status (DuckDB syntax).
-- Input: mart_customer_status
-- Output: mart_rfm_cutpoints, mart_rfm, mart_rfm_summary

-- Decision 2026-12-15: quintile scores that respect ties.
-- NTILE(5) splits customers with the same value across two scores
-- (e.g. one-order customers get score 1 or 2 depending on sort order).
-- Instead, cut points are the 20th/40th/60th/80th percentiles and every
-- customer is scored by the interval its value falls in: equal values, equal scores.

-- 1. Cut points, recomputed from the data on every run
CREATE OR REPLACE TABLE mart_rfm_cutpoints AS
SELECT 'recency_days' AS measure,
       QUANTILE_CONT(days_since_last_purchase, 0.2) AS p20,
       QUANTILE_CONT(days_since_last_purchase, 0.4) AS p40,
       QUANTILE_CONT(days_since_last_purchase, 0.6) AS p60,
       QUANTILE_CONT(days_since_last_purchase, 0.8) AS p80
FROM mart_customer_status
UNION ALL
SELECT 'frequency_invoices',
       QUANTILE_CONT(n_invoices, 0.2), QUANTILE_CONT(n_invoices, 0.4),
       QUANTILE_CONT(n_invoices, 0.6), QUANTILE_CONT(n_invoices, 0.8)
FROM mart_customer_status
UNION ALL
SELECT 'monetary_net_gbp',
       QUANTILE_CONT(net_revenue, 0.2), QUANTILE_CONT(net_revenue, 0.4),
       QUANTILE_CONT(net_revenue, 0.6), QUANTILE_CONT(net_revenue, 0.8)
FROM mart_customer_status;

-- 2. Scores and segments per customer
--    Recency is reversed: the more recent, the higher the score.
--    Segments use R and F (standard RF grid). M ranks customers within a segment.
CREATE OR REPLACE TABLE mart_rfm AS
WITH cut AS (
    SELECT
        MAX(CASE WHEN measure = 'recency_days'       THEN p20 END) AS r20,
        MAX(CASE WHEN measure = 'recency_days'       THEN p40 END) AS r40,
        MAX(CASE WHEN measure = 'recency_days'       THEN p60 END) AS r60,
        MAX(CASE WHEN measure = 'recency_days'       THEN p80 END) AS r80,
        MAX(CASE WHEN measure = 'frequency_invoices' THEN p20 END) AS f20,
        MAX(CASE WHEN measure = 'frequency_invoices' THEN p40 END) AS f40,
        MAX(CASE WHEN measure = 'frequency_invoices' THEN p60 END) AS f60,
        MAX(CASE WHEN measure = 'frequency_invoices' THEN p80 END) AS f80,
        MAX(CASE WHEN measure = 'monetary_net_gbp'   THEN p20 END) AS m20,
        MAX(CASE WHEN measure = 'monetary_net_gbp'   THEN p40 END) AS m40,
        MAX(CASE WHEN measure = 'monetary_net_gbp'   THEN p60 END) AS m60,
        MAX(CASE WHEN measure = 'monetary_net_gbp'   THEN p80 END) AS m80
    FROM mart_rfm_cutpoints
),
scored AS (
    SELECT s.*,
           CASE WHEN s.days_since_last_purchase <= c.r20 THEN 5
                WHEN s.days_since_last_purchase <= c.r40 THEN 4
                WHEN s.days_since_last_purchase <= c.r60 THEN 3
                WHEN s.days_since_last_purchase <= c.r80 THEN 2
                ELSE 1 END AS r_score,
           CASE WHEN s.n_invoices <= c.f20 THEN 1
                WHEN s.n_invoices <= c.f40 THEN 2
                WHEN s.n_invoices <= c.f60 THEN 3
                WHEN s.n_invoices <= c.f80 THEN 4
                ELSE 5 END AS f_score,
           CASE WHEN s.net_revenue <= c.m20 THEN 1
                WHEN s.net_revenue <= c.m40 THEN 2
                WHEN s.net_revenue <= c.m60 THEN 3
                WHEN s.net_revenue <= c.m80 THEN 4
                ELSE 5 END AS m_score
    FROM mart_customer_status AS s
    CROSS JOIN cut AS c
)
SELECT *,
       CAST(r_score AS VARCHAR) || CAST(f_score AS VARCHAR) || CAST(m_score AS VARCHAR) AS rfm_code,
       CASE
           WHEN r_score = 5 AND f_score >= 4             THEN 'champions'
           WHEN r_score IN (3, 4) AND f_score >= 4       THEN 'loyal'
           WHEN r_score >= 4 AND f_score IN (2, 3)       THEN 'potential_loyalists'
           WHEN r_score = 5 AND f_score = 1              THEN 'new_customers'
           WHEN r_score = 4 AND f_score = 1              THEN 'promising'
           WHEN r_score = 3 AND f_score = 3              THEN 'need_attention'
           WHEN r_score = 3 AND f_score <= 2             THEN 'about_to_sleep'
           WHEN r_score <= 2 AND f_score = 5             THEN 'cannot_lose'
           WHEN r_score <= 2 AND f_score IN (3, 4)       THEN 'regulars_slipping'
           ELSE 'hibernating'                            -- r_score <= 2 AND f_score <= 2
       END AS rfm_segment
FROM scored;

-- 3. Segment x status: customers and net revenue
CREATE OR REPLACE TABLE mart_rfm_summary AS
SELECT rfm_segment,
       status,
       COUNT(*)                         AS customers,
       ROUND(SUM(net_revenue), 0)       AS net_revenue_gbp,
       ROUND(MEDIAN(net_revenue), 0)    AS median_net_revenue_gbp,
       ROUND(MEDIAN(n_invoices), 1)     AS median_invoices
FROM mart_rfm
GROUP BY rfm_segment, status
ORDER BY rfm_segment, status;
