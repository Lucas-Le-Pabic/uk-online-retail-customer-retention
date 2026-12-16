# Data profile – raw data, before cleaning

Source: Online Retail II, UCI Machine Learning Repository (id 502), file `online_retail_II.xlsx`.
Queries: `sql/checks/01_profile_raw.sql` (plus follow-up checks noted below).

## Size and period

| Sheet | Rows | Invoices | First date | Last date |
| --- | ---: | ---: | --- | --- |
| Year 2009-2010 | 525,461 | 28,816 | 2009-12-01 07:45 | 2010-12-09 20:01 |
| Year 2010-2011 | 541,910 | 25,900 | 2010-12-01 08:26 | 2011-12-09 12:50 |
| **Total** | **1,067,371** | | | |

The total matches the row count published on the UCI page.

## Findings

| # | Finding | Rows | Note |
| --- | --- | ---: | --- |
| 1 | Sheets overlap on 2010-12-01 to 2010-12-09 | 22,523 per sheet | 22,202 distinct rows are identical in both sheets: same transactions loaded twice |
| 2 | Missing Customer ID | 243,007 (22.8%) | Unusable for retention |
| 3 | Cancellation invoices (prefix C) | 19,494 rows, 8,292 invoices | 19,493 with negative quantity |
| 4 | Adjustment invoices (prefix A) | 6 | |
| 5 | Standard invoices with quantity ≤ 0 | 3,457 | All have no Customer ID |
| 6 | Standard invoices with price = 0 | 6,202 | 6,131 have no Customer ID, 71 have one |
| 7 | Stock codes not starting with 5 digits | 62 codes | Mix of non-product codes (POST, DOT, M, C2, D, BANK CHARGES, AMAZONFEE, B, CRUK, TEST001…) and real products with letter codes (DCGS…, gift vouchers) |
| 8 | Exact duplicate rows within a sheet | 12,133 | Could be data-entry duplicates or the same item entered twice on one invoice |
| 9 | Customers linked to more than one country | 13 customers | |

Distinct customers (non-missing ID): 5,942. Countries: 43; United Kingdom holds 5,410 customers.

## Implications for cleaning

- Finding 1 must be fixed before any count: otherwise December 2010 is double-counted.
- Filtering on non-missing Customer ID also removes all rows of finding 5 and most of finding 6.
- Non-product codes need a reviewed list, not a pattern alone, because some letter codes are real products.
