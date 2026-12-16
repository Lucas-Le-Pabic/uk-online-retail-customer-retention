-- Cumulative share of new customers who made a second purchase, by days since the first one.
-- Input: mart_customers, mart_purchase_gaps, mart_invoices
-- Output: mart_second_purchase_curve (one row per day, 0 to 365)

-- Population: new customers (December 2009 cohort excluded) whose first purchase is
-- at least 365 days before the end of the data, so the whole year is observable
-- for every customer and the curve is not biased by recent customers.
CREATE OR REPLACE TABLE mart_second_purchase_curve AS
WITH reference AS (
    SELECT CAST(MAX(invoice_date) AS DATE) AS reference_date
    FROM mart_invoices
),
second_purchase AS (
    SELECT customer_id, days_since_previous AS days_to_second_purchase
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY purchase_date) AS purchase_rank
        FROM mart_purchase_gaps
    )
    WHERE purchase_rank = 2
),
population AS (
    SELECT c.customer_id, s.days_to_second_purchase
    FROM mart_customers AS c
    CROSS JOIN reference AS r
    LEFT JOIN second_purchase AS s USING (customer_id)
    WHERE NOT c.is_left_censored_cohort
      AND DATE_DIFF('day', CAST(c.first_purchase AS DATE), r.reference_date) >= 365
),
days AS (
    SELECT range AS day FROM range(0, 366)
)
SELECT d.day,
       COUNT(*) FILTER (WHERE p.days_to_second_purchase <= d.day) / COUNT(*) AS share_returned,
       COUNT(*)                                                             AS customers_observed
FROM days AS d
CROSS JOIN population AS p
GROUP BY d.day
ORDER BY d.day;
