# Which customers should the CRM team contact first?

**Customer retention analysis of a UK online gift-ware retailer, on real public transaction data (December 2009 – December 2011).**
SQL (DuckDB) · Python (pandas, matplotlib)

> The business request is a portfolio framing: the CRM manager is fictional, the data is real and public ([Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii), UCI, CC BY 4.0). Every figure below comes from a query in this repository.

**[Full report](reports/en/report.md)**

---

## Decision

**Question:** which customers should a reactivation campaign target first, and when should they be contacted?

- **When:** once a repeat customer reaches **88 days without a purchase**. 80% of the gaps between two purchases are 88 days or less; only 10% are longer than 148 days, the point where a customer is counted as lapsed.
- **Who first:** the **174 loyal customers currently at risk**: a median of 7 orders and £2,265 in net revenue each, 75% of the at-risk group's net revenue.
- **Separately:** the **66 "cannot lose" customers**, former frequent buyers with no order for a median of 315 days, need an account-by-account review.
- These conclusions hold without the largest customers and without the bulk buyers.

## North-star metrics

| Metric | In plain words | Current value |
| --- | --- | ---: |
| New-customer retention | Share of new customers who buy again in the third month after their first order | 21.1% |
| Customers at risk | Customers with no purchase for 89 to 148 days | 409 (7.0%) |
| Second-order rate | Share of new customers who come back within 88 days of their first order | 40.7% |

## Recommendations

| Priority | Action | Team | Metric to follow (current value) |
| --- | --- | --- | --- |
| 1 | Contact repeat customers at 88 days without a purchase; count them as lapsed after 148 days | CRM | Customers at risk: 409 |
| 1 | Contact the 174 loyal customers at risk first, ordered by net revenue | CRM | Share who buy again before 148 days (no baseline in the data) |
| 2 | Review the 66 "cannot lose" customers one by one before any contact | Account management | Accounts reactivated, out of 66 |
| 2 | Test a follow-up after the first order, with a control group | CRM, Reporting / BI | Second-order rate: 40.7% |

![Gaps between purchases](reports/figures/fig2_purchase_gaps.png)

## How the analysis was made reliable

- **A double-counting trap in the source file, found and fixed.** The two Excel sheets overlap on 1–9 December 2010: 22,523 rows appear in both. Stacking them as they are counts that period twice.
- **Thresholds taken from the data, not set by hand.** The at-risk and lapsed thresholds are the 80th and 90th percentiles of the gaps between purchases, recomputed on every run.
- **RFM scores that treat equal customers equally.** 27.6% of customers have exactly one order; `NTILE(5)` would split them between two scores at random. Scores are cut at percentiles instead, so equal values always get equal scores.
- **A biased cohort excluded, with the reason documented.** The data starts on 1 December 2009, so many "new" customers of that month were already buying before (37.6% retention at 12 months, against 13–25% for later cohorts).
- **Two robustness tests.** Results are recomputed without the top 1% of customers by revenue and without the top 5% by units per invoice. Retention and the at-risk profile move by less than one point; only revenue concentration depends on a few accounts.
- **Automated checks.** Reconciliation of revenue across tables, one status and one segment per customer, cohort sizes, ties in scores: 10 checks run with the pipeline.

Every choice and its reason is logged in [`docs/decisions.md`](docs/decisions.md); every cleaning step and its row count in [`docs/cleaning_log.md`](docs/cleaning_log.md).

## Repository

```
├── README.md
├── reports/
│   ├── en/report.md            # full report
│   └── figures/                # charts used in the report
├── sql/
│   ├── staging/                # load and cleaning
│   ├── marts/                  # analysis tables
│   ├── checks/                 # data-quality checks
│   └── report/                 # figures quoted in the report
├── src/
│   ├── load_data.py            # Excel -> Parquet (or CSV)
│   ├── run_sql.py              # runs the SQL pipeline and the checks
│   └── make_figures.py         # builds the charts
├── data/
│   ├── reference/              # reviewed list of non-product codes
│   ├── raw/                    # source file (not committed)
│   └── processed/              # intermediate file (not committed)
└── docs/                       # data profile, cleaning log, decisions
```

## Reproduce

1. Download `online_retail_II.xlsx` from the [UCI page](https://archive.ics.uci.edu/dataset/502/online+retail+ii) and put it in `data/raw/`.
2. Install the packages (Python 3.12 recommended): `pip install -r requirements.txt`
3. Run:

```
python src/load_data.py        # add --csv if pyarrow is not available
python src/run_sql.py          # cleaning, analysis tables, checks, report numbers
python src/make_figures.py     # charts in reports/figures/
```

## Limitations

Many customers are wholesalers, so results describe a mixed B2B/B2C base. 22.8% of raw rows have no Customer ID. The data holds no marketing information (channel, campaign, cost): the analysis shows who leaves and when, not why, and does not estimate the return of a campaign. Details in the [report](reports/en/report.md#d-limitations).

## Data source

Chen, D. (2012). *Online Retail II* [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D. Licence CC BY 4.0.

---

**Lucas Le Pabic** – Data Analyst · Previous project: [EU food consumer survey](https://github.com/Lucas-Le-Pabic/eu-food-consumer-survey)
