-- Input table for the BG/NBD and Gamma-Gamma models (DuckDB syntax).
-- Input: mart_invoices, mart_customers
-- Output: model_bgnbd_input

-- Unit: purchase days (several invoices on the same day = one purchase), time in days.
-- Two periods:
--   calibration: history up to 183 days before the end of the data, plus what happened
--                in the 183 days after (holdout), used to test the models
--   full:        whole history up to 2011-12-09, used to score customers today
-- frequency = repeat purchases (purchase days - 1)
-- recency   = days between first and last purchase
-- age       = days between first purchase and the end of the period
-- monetary  = average value of the repeat purchases, first purchase excluded
--             (Gamma-Gamma convention), in GBP
CREATE OR REPLACE TABLE model_bgnbd_input AS
WITH bounds AS (
    SELECT CAST(MAX(invoice_date) AS DATE)       AS reference_date,
           CAST(MAX(invoice_date) AS DATE) - 183 AS calibration_end
    FROM mart_invoices
),
purchase_days AS (
    SELECT customer_id,
           CAST(invoice_date AS DATE) AS purchase_date,
           SUM(invoice_revenue)       AS value
    FROM mart_invoices
    GROUP BY customer_id, CAST(invoice_date AS DATE)
),
days AS (
    SELECT p.*,
           c.is_left_censored_cohort,
           MIN(p.purchase_date) OVER (PARTITION BY p.customer_id) AS first_date
    FROM purchase_days AS p
    JOIN mart_customers AS c USING (customer_id)
),
calibration AS (
    SELECT 'calibration'                                                       AS period,
           d.customer_id,
           d.is_left_censored_cohort,
           COUNT(*) FILTER (WHERE d.purchase_date <= b.calibration_end) - 1    AS frequency,
           DATE_DIFF('day', d.first_date,
                     MAX(d.purchase_date) FILTER (WHERE d.purchase_date <= b.calibration_end)) AS recency,
           DATE_DIFF('day', d.first_date, b.calibration_end)                   AS age,
           (SUM(d.value) FILTER (WHERE d.purchase_date <= b.calibration_end)
              - MAX(CASE WHEN d.purchase_date = d.first_date THEN d.value END))
             / NULLIF(COUNT(*) FILTER (WHERE d.purchase_date <= b.calibration_end) - 1, 0) AS monetary,
           COUNT(*) FILTER (WHERE d.purchase_date > b.calibration_end)         AS holdout_purchases,
           COALESCE(SUM(d.value) FILTER (WHERE d.purchase_date > b.calibration_end), 0) AS holdout_revenue
    FROM days AS d
    CROSS JOIN bounds AS b
    WHERE d.first_date <= b.calibration_end
    GROUP BY d.customer_id, d.is_left_censored_cohort, d.first_date, b.calibration_end
),
full_period AS (
    SELECT 'full',
           d.customer_id,
           d.is_left_censored_cohort,
           COUNT(*) - 1,
           DATE_DIFF('day', d.first_date, MAX(d.purchase_date)),
           DATE_DIFF('day', d.first_date, b.reference_date),
           (SUM(d.value) - MAX(CASE WHEN d.purchase_date = d.first_date THEN d.value END))
             / NULLIF(COUNT(*) - 1, 0),
           NULL,
           NULL
    FROM days AS d
    CROSS JOIN bounds AS b
    GROUP BY d.customer_id, d.is_left_censored_cohort, d.first_date, b.reference_date
)
SELECT * FROM calibration
UNION ALL
SELECT * FROM full_period;
