# Analysis decisions

Each decision is taken before reading the results it affects.

## 2026-12-13 – December 2009 cohort excluded from cohort comparisons

**Decision:** the December 2009 cohort stays in the tables, flagged `is_left_censored_cohort`, and is left out of every comparison between cohorts. It is reported separately as "existing customers".

**Why:** the data starts on 2009-12-01, so a customer's "first purchase" in December 2009 is only the first one *observed*. Many of these customers were already buying before. The cohort behaves differently from the others:

| Cohort | Customers | Retention at month 12 |
| --- | ---: | ---: |
| December 2009 | 951 | 37.6% |
| January 2010 to November 2010 | 163 to 441 per cohort | 13.0% to 25.2% |

Comparing it with true new-customer cohorts would overstate early retention.

**Not done:** excluding the first months of 2010 as well. It is stricter, but removes cohorts for a bias that mainly affects December 2009. To revisit if early-2010 cohorts look unusual.

## 2026-12-13 – Two inactivity thresholds

**Decision:** two thresholds, both derived from the gaps between purchase days of the same customer (27,026 gaps, `mart_churn_thresholds`):

| Status | Rule | Threshold |
| --- | --- | ---: |
| Active | Last purchase within the 80th percentile of gaps | ≤ 88 days |
| At risk | Between the 80th and 90th percentile: time to contact | 89 to 148 days |
| Lapsed | Beyond the 90th percentile: unlikely to return | > 148 days |

Status is measured on the last day of the data, 2011-12-09.

**Why:** one threshold forces a choice between reacting early (more false alarms) and being sure (acting too late). Two thresholds turn that trade-off into a sequence the CRM team can use: contact customers when they become at risk, before they lapse.

**Limit:** the data covers two years, so very long gaps are less likely to be observed in full. The percentiles are probably underestimated; this is stated in the report.

## 2026-12-15 – RFM scores: quintiles that respect ties

**Decision:** each customer gets a score from 1 to 5 on recency, frequency and net revenue. Cut points are the 20th, 40th, 60th and 80th percentiles, recomputed on every run (`mart_rfm_cutpoints`). A customer is scored by the interval its value falls in.

| Measure | Cut points | Score direction |
| --- | --- | --- |
| Recency (days since last purchase) | 19 / 58 / 186 / 408 | Lower is better (5 = most recent) |
| Frequency (invoices) | 1 / 2 / 4 / 8 | Higher is better |
| Net revenue (GBP) | 272 / 591 / 1,178 / 2,827 | Higher is better |

**Why not `NTILE(5)`:** 27.6% of customers have exactly one invoice. `NTILE` fills groups by count and splits these identical customers between scores 1 and 2 (1,171 and 447) depending on sort order. With interval scoring, equal values always get equal scores (checked in `sql/checks/02_check_marts.sql`). Frequency groups become 1 / 2 / 3–4 / 5–8 / 9+ invoices.

**Alternatives considered:** fixed business thresholds (readable but arbitrary without a real stakeholder), 3 levels instead of 5 (loses the 1 vs 2 orders step), k-means clustering (harder to explain), R and F only, BG/NBD model (kept as an appendix after the main report).

## 2026-12-15 – Segments built on R and F, M used for ranking

**Decision:** ten named segments from a standard R × F grid (champions, loyal, potential loyalists, new customers, promising, need attention, about to sleep, cannot lose, regulars slipping, hibernating). Net revenue ranks customers inside a segment.

**Why:** frequency and net revenue are strongly linked (Spearman correlation 0.86), so adding M to the grid would mostly repeat F. The usual name "at risk" for the R ≤ 2, F 3–4 cell is renamed `regulars_slipping` to avoid confusion with the at-risk status (89 to 148 days without purchase).

## 2026-12-15 – Robustness: two separate large-account tests

**Decision:** the main indicators are recomputed on three populations: all customers, without the top 1% by net revenue (59 customers, 31.2% of net revenue), and without the top 5% by units per invoice (294 customers, ≥ 551 units per invoice on average). Only 27 customers are in both groups. RFM scores and segments are not recomputed, so definitions stay fixed. Results: `mart_robustness`.

**Why two tests:** the top 1% by revenue are the largest customers over two years, frequent or not; the top 5% by units per invoice buy in bulk at each order, which is the closest proxy for wholesalers. The top 5% by revenue was not used: it removes 51.2% of net revenue.

**Rules set before looking at their effect on the results.**

## 2026-12-16 – BG/NBD model: own implementation, tested on a holdout period

**Decision:** the BG/NBD model (Fader, Hardie and Lee, 2005) is implemented in `src/bgnbd.py` with numpy and scipy, from the closed-form likelihood of the paper, rather than with the `lifetimes` library.

**Why:** `lifetimes` is in maintenance mode and its authors point to PyMC-Marketing; it may not install with recent versions of pandas and numpy. PyMC-Marketing is a much heavier Bayesian stack. The model has four parameters and a closed-form likelihood, so a short implementation is easy to read and to check.

**How it is checked:** the model is fitted on purchases up to 2011-06-09 and asked to predict the next 183 days, then compared with what happened (`model_bgnbd_validation`, figure 5).

**Other choices:**

- Unit: purchase days, consistent with the gaps used for the thresholds.
- The December 2009 cohort is excluded from the fits (its first observed purchase is not its first purchase) and scored with the parameters of the other customers.
- Known limit of the model: a customer with a single purchase always gets a probability of being active of 1. The probability is only used for repeat customers.

## 2026-12-16 – Gamma-Gamma value model added; priority lists ranked by expected revenue

**Assumption check:** the Gamma-Gamma model requires the average value per purchase to be independent of the number of purchases. Among 3,313 repeat customers: Pearson correlation 0.01, Spearman 0.15. The assumption is acceptable.

**Decision:** expected revenue over 90 days (expected purchases × expected value per purchase) replaces expected purchases as the ranking criterion within the at-risk and cannot-lose lists (`model_priority_list`). Expected purchases stay in the holdout test, where the BG/NBD model is checked.

**Why:** the CRM question is which customers are worth contacting first. A customer who buys often but small, and one who buys less often but large, do not have the same value; expected revenue combines both. Showing two rankings side by side would leave the choice to the reader.

**How it is checked:** on the 183-day holdout, the predicted value per purchase ranks customers well (Spearman 0.70 against the actual value), and predicted revenue ranks customers as well as predicted purchases do (Spearman 0.57). In level, predicted revenue is 25% below actual revenue, so the model is used to rank customers, not to forecast revenue.

**Fitting:** each model is fitted from several starting points with two methods, keeping the best likelihood. A single Nelder-Mead run stopped in a poor local solution on the full-period Gamma-Gamma fit (log-likelihood −22,771 against −22,206 for the best fit).
