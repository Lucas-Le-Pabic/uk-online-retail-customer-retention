# Which customers should the CRM team contact first?

**Customer retention analysis of a UK online gift-ware retailer, on real public transaction data (December 2009 – December 2011).**
SQL (DuckDB) · Python (pandas, scipy, matplotlib) · BG/NBD and Gamma-Gamma models

Data: [Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii), UCI Machine Learning Repository (CC BY 4.0). The business request is a portfolio framing: the stakeholder is fictional, the data is real and public. Every figure comes from a query in this repository (see appendix E).

**Contents:** [1. Context](#1-context) · [2. Decision](#2-decision) · [3. North-star metrics](#3-north-star-metrics) · [4. Recommendations](#4-recommendations) · [5. Evidence](#5-evidence) · [6. How the analysis was made reliable](#6-how-the-analysis-was-made-reliable) · [7. Assumptions and open questions](#7-assumptions-and-open-questions) · [Appendix](#appendix)

---

## 1. Context

The company is a UK-based online retailer with no physical store. It sells all-occasion gift-ware, and many of its customers are wholesalers. Between December 2009 and December 2011, 5,852 identified customers placed 36,594 orders.

The CRM manager acquires customers every month but does not know how many come back, when they drop off, or which groups are lost. Before planning a reactivation campaign, she needs to know who to target first and when.

| Team | Question |
| --- | --- |
| CRM | After how long without a purchase should a customer be contacted? Which customers first? |
| Account management | Which high-value customers have already stopped buying? |
| Reporting / BI | Which indicators should be followed to see whether retention improves? |

---

## 2. Decision

**Which customers should a reactivation campaign target first, and when should they be contacted?**

- **When:** once a repeat customer reaches **88 days without a purchase**. 80% of the gaps between two purchases are 88 days or less; only 10% are longer than 148 days, the point where a customer is counted as lapsed.
- **Who first:** the **174 loyal customers currently at risk**. They placed a median of 7 orders and generated a median of £2,265 in net revenue each. A purchase model gives 173 of them at least a 50% chance of still being active.
- **Separately:** the **66 "cannot lose" customers**, former frequent buyers with no order for a median of 315 days, need an account-by-account review rather than a standard message, starting with the 20 that the model still sees as likely active.
- These conclusions hold when the largest customers or the bulk buyers are removed from the data.

---

## 3. North-star metrics

| Metric | In plain words | Current value |
| --- | --- | ---: |
| New-customer retention | Share of new customers who buy again in the third month after their first order | 21.1% |
| Customers at risk | Customers with no purchase for 89 to 148 days on the last day of the data | 409 (7.0% of customers) |
| Second-order rate | Share of new customers who come back within 88 days of their first order | 40.7% |

Full definitions: appendix A.

---

## 4. Recommendations

| Priority | Action | Why (data) | Team | Metric to follow (current value) |
| --- | --- | --- | --- | --- |
| 1 | Contact repeat customers when they reach 88 days without a purchase; count them as lapsed after 148 days | 80% of gaps between purchases are ≤ 88 days, 90% are ≤ 148 days (5.2) | CRM | Customers at risk: 409 |
| 1 | Contact the 174 loyal customers at risk first, ordered by expected revenue over the next 90 days | 43% of at-risk customers but 75% of the at-risk group's net revenue; median 7 orders (5.4); 173 of 174 likely still active (5.6) | CRM | Share of these 174 who buy again before reaching 148 days (no baseline: the data holds no campaign history) |
| 2 | Review the 66 "cannot lose" customers one by one before any contact, starting with the 20 most likely still active | Median 12 orders, no purchase for a median 315 days, 2.8% of total net revenue (5.4); median probability of being active 0.16 (5.6) | Account management | Accounts reviewed and reactivated, out of 66 |
| 2 | Test a follow-up message after the first order, with a control group, before any rollout | 31.3% of new customers placed only one order; 30.8% are back within 60 days, after which the pace slows (5.1) | CRM, with Reporting / BI for the test design | Second-order rate: 40.7% |

Thresholds should be recomputed when new data arrives rather than kept fixed.

---

## 5. Evidence

### 5.1 Around one in five new customers buys in any given month after acquisition

![Cohort retention](reports/figures/fig1_cohort_retention.png)

- Pooled over all comparable cohorts, 21.0% of new customers buy in the first month after acquisition, 21.1% in the third, and 18.4% in both the sixth and the twelfth.
- Retention at M+1 ranges from 9% (December 2010 cohort) to 32% (October 2011 cohort).
- **Likely explanation for the variation:** darker cells line up along diagonals that match September to November of each year. Part of the difference between cohorts reflects the seasonal peak in activity, not only the quality of the cohort.
- **So what:** the first two months after a first order matter most.

![Second purchase](reports/figures/fig4_second_purchase.png)

- Among the 3,334 new customers observed for at least a year, 16.0% came back within 30 days and 30.8% within 60 days. Between day 60 and day 90, only 9.8 more points came back, then 6.7 between day 90 and day 120.
- After a year, 69.7% had placed a second order; 30.3% had not.
- Over all new customers, 31.3% placed only one order. Among the 3,313 who came back on a later day, the median wait was 67 days.

### 5.2 Repeat purchases follow a short rhythm, with a long tail

![Gaps between purchases](reports/figures/fig2_purchase_gaps.png)

- Half of the gaps between two purchase days are 32 days or less.
- The 80th percentile (88 days) and the 90th percentile (148 days) set the at-risk and lapsed thresholds.
- **So what:** a customer who passes 88 days without buying is already outside the usual rhythm of 4 repeat purchases out of 5. Contacting at that point leaves time before the 148-day mark.

### 5.3 One customer in two is active, and generates four fifths of net revenue

| Status on 2011-12-09 | Customers | Share of customers | Share of net revenue |
| --- | ---: | ---: | ---: |
| Active (≤ 88 days) | 2,871 | 49.1% | 80.8% |
| At risk (89–148 days) | 409 | 7.0% | 4.7% |
| Lapsed (> 148 days) | 2,572 | 44.0% | 14.5% |

Lapsed customers have accumulated over two years, including customers who stopped buying in 2010. This is not an annual churn rate.

### 5.4 Loyal customers are the largest and most valuable group at risk

![RFM segments](reports/figures/fig3_segments.png)

| Segment | At-risk customers | Net revenue (total) | Net revenue (median per customer) |
| --- | ---: | ---: | ---: |
| Loyal | 174 | £570,000 | £2,265 |
| About to sleep | 138 | £72,400 | £360 |
| Need attention | 97 | £119,900 | £1,028 |

- **So what:** loyal customers at risk have a history of regular purchases and have only just left their usual rhythm. They are the group where a reminder at the right time is most plausible.
- The 66 "cannot lose" customers are not in this table: they are already past 148 days.

### 5.5 The conclusions hold without the largest accounts

| Indicator | All customers | Without top 1% by revenue | Without bulk buyers |
| --- | ---: | ---: | ---: |
| Customers | 5,852 | 5,793 | 5,558 |
| Active / at risk / lapsed | 49.1 / 7.0 / 44.0% | 48.6 / 7.1 / 44.3% | 48.8 / 6.9 / 44.3% |
| Retention at M+3 (pooled) | 21.1% | 20.9% | 21.1% |
| Retention at M+6 (pooled) | 18.4% | 18.3% | 18.6% |
| At-risk customers | 409 | 409 | 385 |
| Loyal share of at-risk customers | 42.5% | 42.5% | 43.4% |
| Champions' share of net revenue | 52.7% | 37.1% | 45.8% |

- Retention, statuses and the profile of at-risk customers move by less than one point.
- **Revenue concentration depends on a handful of accounts:** champions hold 52.7% of net revenue, but 37.1% once 59 customers are removed. Any report on concentration should show both figures.

Top 1% by revenue: 59 customers with net revenue ≥ £26,490. Bulk buyers: top 5% by units per invoice, 294 customers buying ≥ 551 units per invoice on average. Only 27 customers are in both groups.

### 5.6 A purchase model confirms the priorities and sorts the "cannot lose" list

Two standard models for customers without a contract were fitted on new customers: **BG/NBD** (probability that a customer is still active, expected number of purchases) and **Gamma-Gamma** (expected value per purchase). Expected revenue = expected purchases × expected value per purchase.

![Model test](reports/figures/fig5_bgnbd_holdout.png)

**Test before use.** Fitted on purchases up to 2011-06-09, the models were asked to predict the next 183 days:

| | Actual | Predicted | Rank correlation (Spearman) |
| --- | ---: | ---: | ---: |
| Purchases | 4,898 | 4,553 | 0.56 |
| Value per purchase (mean) | £426 | £401 | 0.70 |
| Revenue | £2.44M | £1.82M | 0.57 |

The models rank customers well but predict a revenue level 25% too low. A likely reason is that the test period includes the September–November peak, while the models assume a steady buying rhythm. **They are used to rank customers, not to forecast revenue.**

| Group | Customers | Median probability of being active | Likely active (≥ 0.5) | Median expected revenue, next 90 days |
| --- | ---: | ---: | ---: | ---: |
| Loyal, at risk | 174 | 0.93 | 173 | £268 |
| Need attention, at risk | 97 | 0.93 | 97 | £159 |
| About to sleep, at risk | 138 | 1.00* | 138* | £119 |
| Cannot lose (lapsed) | 66 | 0.16 | 20 | £59 |

\* 81 of these 138 customers bought on a single day. The BG/NBD model always gives such customers a probability of 1, so the figures for this group say little.

- **So what for the loyal list:** the model sees almost all of these customers as still active, so contacting them now is consistent. Ranking by expected revenue changes little: 44 of the top 50 are also in the top 50 by past revenue. Past revenue was already a good guide; the model refines the order.
- **So what for the "cannot lose" list:** this is where the model adds most. It separates 20 customers who are likely still active from 46 who have probably left.

---

## 6. How the analysis was made reliable

- **A double-counting trap in the source file, found and fixed.** The two Excel sheets overlap on 1–9 December 2010: 22,523 rows appear in both. Stacking them as they are counts that period twice.
- **Thresholds taken from the data, not set by hand.** The at-risk and lapsed thresholds are the 80th and 90th percentiles of the gaps between purchases, recomputed on every run.
- **RFM scores that treat equal customers equally.** 27.6% of customers have exactly one order; `NTILE(5)` would split them between two scores at random. Scores are cut at percentiles instead, so equal values always get equal scores.
- **A biased cohort excluded, with the reason documented.** The data starts on 1 December 2009, so many "new" customers of that month were already buying before (37.6% retention at 12 months, against 13–25% for later cohorts).
- **Two robustness tests** (section 5.5): without the top 1% of customers by revenue, and without the top 5% by units per invoice.
- **Models tested before use.** The BG/NBD and Gamma-Gamma models are fitted on the first period and checked against the last 183 days before their scores are used (section 5.6). Each fit is run from several starting points, after a single run was found to stop on a poor solution.
- **Automated checks.** Reconciliation of revenue across tables, one status and one segment per customer, cohort sizes, ties in scores: 10 checks run with the pipeline.

Every choice and its reason is logged in [`docs/decisions.md`](docs/decisions.md); every cleaning step and its row count in [`docs/cleaning_log.md`](docs/cleaning_log.md).

---

## 7. Assumptions and open questions

**Assumptions**

- A Customer ID identifies the same customer over the two years.
- Several invoices on the same day count as one purchase.
- Statuses are measured on the last day of the data, 2011-12-09.

**Open questions for the business**

- Are wholesale customers followed by account managers rather than CRM campaigns? This decides who acts on the "cannot lose" list.
- Have customers agreed to be contacted by email?
- Were any campaigns run in 2009–2011? Without that history, returns cannot be linked to a contact.
- What do manual entries (code M, 688 rows with a Customer ID, removed from the analysis) cover?
- Should thresholds be shorter before the September–November peak?

---

## Appendix

### A. Metric definitions

| Metric | Definition |
| --- | --- |
| Customer | Customer ID with at least one valid purchase |
| Cohort | Month of a customer's first purchase in the data; December 2009 excluded from comparisons (appendix D) |
| Retention at M+n | Share of a cohort buying in the n-th month after its first month; activity counted up to November 2011 |
| Pooled retention | Same, all comparable cohorts added together, weighted by size |
| Gap between purchases | Days between two purchase days of the same customer (27,026 gaps) |
| Active / at risk / lapsed | Last purchase ≤ 88 days / 89–148 days / > 148 days before 2011-12-09 (80th and 90th percentiles of gaps) |
| Second-order rate | New customers with a second purchase day within 88 days of the first, among the 4,319 whose first purchase is at least 88 days before the end of the data |
| R, F, M scores | 1 to 5, cut at the 20th/40th/60th/80th percentiles of recency, number of invoices and net revenue; equal values get equal scores |
| Segment | Named cell of the R × F grid, e.g. loyal = R 3–4 and F 4–5 (10 segments) |
| Probability of being active | BG/NBD estimate that a customer has not stopped buying, given how often and how recently they bought |
| Expected revenue (90 days) | Expected purchases in the next 90 days × expected value per purchase (Gamma-Gamma) |
| Net revenue | Purchases minus cancellations, in GBP |

### B. Data model

```mermaid
flowchart LR
    X[online_retail_II.xlsx] --> R[raw_transactions]
    R --> S[stg_transactions]
    S --> P[stg_purchases]
    S --> CA[stg_cancellations]
    P --> I[mart_invoices]
    I --> C[mart_customers]
    CA --> C
    I --> CR[mart_cohort_retention]
    C --> CR
    I --> G[mart_purchase_gaps]
    G --> T[mart_churn_thresholds]
    C --> ST[mart_customer_status]
    T --> ST
    ST --> RFM[mart_rfm]
    RFM --> RS[mart_rfm_summary]
    P --> L[mart_large_accounts]
    C --> L
    L --> RB[mart_robustness]
    RFM --> RB
    C --> SP[mart_second_purchase_curve]
    G --> SP
    I --> MI[model_bgnbd_input]
    MI --> MS[model_bgnbd_scores]
    MS --> PL[model_priority_list]
    RFM --> PL
```

| Table | One row per | Key | Built from |
| --- | --- | --- | --- |
| raw_transactions | Invoice line, as in the Excel file | – | Excel file (two sheets) |
| stg_transactions | Invoice line, sheet overlap and duplicates removed | – | raw_transactions |
| stg_purchases | Valid purchase line | – | stg_transactions |
| stg_cancellations | Cancellation line | – | stg_transactions |
| mart_invoices | Invoice | invoice | stg_purchases |
| mart_customers | Customer | customer_id | mart_invoices, stg_cancellations |
| mart_cohort_retention | Cohort × months since first purchase | cohort_month, months_since_first | mart_invoices, mart_customers |
| mart_purchase_gaps | Customer × purchase day | customer_id, purchase_date | mart_invoices |
| mart_churn_thresholds | – (one row) | – | mart_purchase_gaps |
| mart_customer_status | Customer | customer_id | mart_customers, mart_churn_thresholds |
| mart_rfm | Customer | customer_id | mart_customer_status |
| mart_rfm_summary | Segment × status | rfm_segment, status | mart_rfm |
| mart_large_accounts | Customer | customer_id | stg_purchases, mart_customers |
| mart_robustness | Population × indicator × category | scenario, indicator, category | mart_rfm, mart_customers, mart_invoices |
| mart_second_purchase_curve | Day since first purchase (0 to 365) | day | mart_customers, mart_purchase_gaps |
| model_bgnbd_input | Customer × period (calibration, full) | customer_id, period | mart_invoices, mart_customers |
| model_bgnbd_scores | Customer | customer_id | model_bgnbd_input (via `src/bgnbd.py`) |
| model_priority_list | Customer at risk or "cannot lose" | customer_id | mart_rfm, model_bgnbd_scores |
| report_numbers | Figure quoted in the report | metric | several marts |

Tables are joined on `customer_id`, and on `invoice` between purchase lines and invoices.

### C. Data and cleaning

| Step | Rows left |
| --- | ---: |
| Raw data (two Excel sheets) | 1,067,371 |
| Overlap between sheets removed (2010-12-01 to 2010-12-09 present in both) | 1,044,848 |
| Exact duplicates removed | 1,033,036 |
| Rows without Customer ID removed | 797,885 |
| Cancellations moved to a separate table | 779,495 |
| Non-product codes removed (postage, fees, adjustments, tests…) | 776,657 |
| Quantity and price > 0 | 776,596 |

Details: `docs/data_profile.md`, `docs/cleaning_log.md`. All analysis choices and their reasons: `docs/decisions.md`.

### D. Limitations

- **Mixed customer base:** many customers are wholesalers. Results describe a mixed B2B/B2C base, not end consumers only.
- **Missing customer IDs:** 22.8% of raw rows have no Customer ID and cannot be used for retention.
- **Left-censoring:** the data starts on 2009-12-01, so many "new" customers of December 2009 were already buying before. This cohort (951 customers, 37.6% retention at M+12) is excluded from cohort comparisons.
- **Right-censoring:** recent cohorts have little follow-up, and long gaps are less likely to be observed in a two-year window. The 88- and 148-day thresholds are probably underestimated.
- **No marketing data:** no channel, campaign or cost. The analysis describes who leaves and when, not why, and does not estimate any return on a campaign.
- **Model limits:** the purchase models assume a steady buying rhythm and underestimate revenue in the test period by 25%. They give any customer with a single purchase a probability of 1 of being active.
- **One retailer, 2009–2011:** thresholds and shares are specific to this business and period.

### E. Repository, reproduction and sources

```
├── README.md                   # this report
├── reports/figures/            # charts used in this report
├── sql/
│   ├── staging/                # load and cleaning
│   ├── marts/                  # analysis tables
│   ├── checks/                 # data-quality checks
│   ├── model/                  # model input and priority lists
│   └── report/                 # figures quoted in this report
├── src/
│   ├── load_data.py            # Excel -> Parquet (or CSV)
│   ├── run_sql.py              # runs the SQL pipeline and the checks
│   ├── bgnbd.py                # BG/NBD and Gamma-Gamma models
│   └── make_figures.py         # builds the charts
├── data/
│   ├── reference/              # reviewed list of non-product codes
│   ├── raw/                    # source file (not committed)
│   └── processed/              # intermediate file (not committed)
└── docs/                       # data profile, cleaning log, decisions
```

To reproduce:

1. Download `online_retail_II.xlsx` from the [UCI page](https://archive.ics.uci.edu/dataset/502/online+retail+ii) and put it in `data/raw/`.
2. Install the packages (Python 3.12 recommended): `pip install -r requirements.txt`
3. Run:

```
python src/load_data.py        # add --csv if pyarrow is not available
python src/run_sql.py          # cleaning, analysis tables, checks, report numbers
python src/make_figures.py     # charts in reports/figures/
python src/bgnbd.py            # models, holdout test, priority lists (about 1 minute)
```

Where each figure comes from:

| Section | Source |
| --- | --- |
| 1, 3 | `mart_customers`, `mart_invoices`, `mart_robustness`, `mart_customer_status`, `report_numbers` |
| 4 | Figures from section 5 and `report_numbers` |
| 5.1 | `mart_cohort_retention`, `mart_robustness` (retention_pooled), `mart_second_purchase_curve`, `report_numbers` |
| 5.2 | `mart_purchase_gaps`, `mart_churn_thresholds` |
| 5.3 | `mart_rfm_summary` (summed by status) |
| 5.4 | `mart_rfm`, `mart_rfm_summary`, `report_numbers` |
| 5.5 | `mart_robustness`, `mart_large_accounts` |
| 5.6 | `model_bgnbd_params`, `model_bgnbd_validation`, `model_bgnbd_summary`, `model_bgnbd_segments` |

Data source: Chen, D. (2012). *Online Retail II* [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D. Licence CC BY 4.0.

---

**Lucas Le Pabic** – Data Analyst · Previous project: [EU food consumer survey](https://github.com/Lucas-Le-Pabic/eu-food-consumer-survey)
