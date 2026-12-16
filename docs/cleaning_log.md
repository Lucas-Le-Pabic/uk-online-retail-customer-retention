# Cleaning log

Rules validated on 2026-12-13. Query: `sql/staging/01_clean_transactions.sql`.
Reviewed list of non-product codes: `data/reference/non_product_codes.csv`.

## Rules

| # | Rule | Why |
| --- | --- | --- |
| 1 | For 2010-12-01 to 2010-12-09, keep rows from the 'Year 2010-2011' sheet only | Both sheets contain these days: without this rule, December 2010 is counted twice |
| 2 | Keep rows with a Customer ID only | Retention needs to follow a customer over time |
| 3 | Move cancellation invoices (prefix C) to `stg_cancellations` | A cancellation is not a purchase; it is kept to compute net revenue |
| 4 | Remove non-product codes from a reviewed list | Postage, fees, adjustments, manual entries, tests, discounts and vouchers are not merchandise |
| 5a | Remove exact duplicate rows | Treated as data-entry duplicates |
| – | Keep quantity > 0 and price > 0 in purchases | Guard against free or negative lines left after rules 1–5 |

## Rows before / after

| Step | Rows left | Change |
| --- | ---: | ---: |
| Raw data | 1,067,371 | |
| Rule 1 – sheet overlap | 1,044,848 | −22,523 |
| Rule 5a – exact duplicates | 1,033,036 | −11,812 |
| Rule 2 – Customer ID required | 797,885 | −235,151 |
| Rule 3 – cancellations moved out | 779,495 | −18,390 |
| Adjustment invoices (prefix A) | 779,495 | 0 |
| Rule 4 – non-product codes | 776,657 | −2,838 |
| Quantity > 0 and price > 0 | 776,596 | −61 |

Rule 4 removed, among rows with a Customer ID: shipping 2,067, manual 688, adjustment 35, fee 31, test 12, discount 5.
Adjustment invoices (prefix A) have no Customer ID, so rule 2 already removes them.

## Output tables

| Table | Rows | Invoices | Customers | Revenue (GBP) |
| --- | ---: | ---: | ---: | ---: |
| stg_purchases | 776,596 | 36,594 | 5,852 | 17,068,583 |
| stg_cancellations | 17,587 | 7,283 | 2,445 | −709,990 |

Period covered by `stg_purchases`: 2009-12-01 07:45 to 2011-12-09 12:50.
90 customers with an ID (5,942 → 5,852) have no line left in purchases: they only have cancellations or non-product lines.

## Open points

- Manual entries (code M) with a Customer ID are removed (688 rows): they may hide real sales, but the product is unknown.
- Gift-voucher and DCGS codes have no Customer ID, so they do not affect retention.
- 13 customers are linked to more than one country: to handle when analysing by country.
