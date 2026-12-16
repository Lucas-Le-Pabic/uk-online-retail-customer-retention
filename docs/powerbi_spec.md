# Power BI dashboard – build specification

**Purpose:** a working tool for the CRM manager, not a copy of the README. It follows the three north-star metrics and, above all, gives a **filterable contact list** of at-risk and "cannot lose" customers, ranked by expected revenue.

**File:** `powerbi/customer_retention.pbix`. **Data:** the five CSV files in `powerbi/data/`, produced by `python src/export_powerbi.py`.

## 1. Load the data

Get Data → Text/CSV, for each file in `powerbi/data/`. In Power Query, check the types:

| Table | Column | Type |
| --- | --- | --- |
| customers | customer_id | Whole number |
| customers | cohort_month, first_purchase_date, last_purchase_date | Date |
| customers | is_left_censored_cohort, observable_88_days, is_top1_revenue, is_bulk_buyer | True/False |
| customers | net_revenue, p_alive, expected_purchases_90d, expected_revenue_90d | Decimal number |
| customers | days_to_second_purchase | Whole number (empty for one-purchase customers) |
| invoices | invoice | Text (some invoice numbers are not numeric) |
| invoices | invoice_date | Date |
| cohort_retention | cohort_month | Date |

Add a date table (Modeling → New table):

```DAX
Date =
ADDCOLUMNS (
    CALENDAR ( DATE ( 2009, 12, 1 ), DATE ( 2011, 12, 31 ) ),
    "Month", DATE ( YEAR ( [Date] ), MONTH ( [Date] ), 1 )
)
```

Mark it as a date table.

## 2. Model

| From | To | Cardinality |
| --- | --- | --- |
| invoices[customer_id] | customers[customer_id] | Many to one, single direction |
| invoices[invoice_date] | Date[Date] | Many to one, single direction |

`cohort_retention`, `second_purchase_curve` and `thresholds` stay unrelated: they are already aggregated. Customer slicers do not filter them (stated on the page).

## 3. Measures

Create an empty table `_Measures` (Enter data) to hold them.

```DAX
Customers = COUNTROWS ( customers )

Net revenue = SUM ( customers[net_revenue] )

At-risk threshold (days) = MAX ( thresholds[at_risk_after_days] )

Customers at risk =
CALCULATE ( [Customers], customers[status] = "at_risk" )

Share of customers at risk =
DIVIDE ( [Customers at risk], [Customers] )

Second-order rate =
VAR t = [At-risk threshold (days)]
VAR observable =
    CALCULATE (
        [Customers],
        customers[observable_88_days] = TRUE (),
        customers[is_left_censored_cohort] = FALSE ()
    )
VAR returned =
    CALCULATE (
        [Customers],
        customers[observable_88_days] = TRUE (),
        customers[is_left_censored_cohort] = FALSE (),
        customers[days_to_second_purchase] <= t
    )
RETURN DIVIDE ( returned, observable )

Retention rate =
DIVIDE ( SUM ( cohort_retention[active_customers] ), SUM ( cohort_retention[cohort_customers] ) )

New-customer retention M+3 =
CALCULATE (
    [Retention rate],
    cohort_retention[months_since_first] = 3,
    cohort_retention[is_left_censored_cohort] = FALSE ()
)

Share of customers =
DIVIDE ( [Customers], CALCULATE ( [Customers], ALLSELECTED ( customers[rfm_segment] ) ) )

Share of net revenue =
DIVIDE ( [Net revenue], CALCULATE ( [Net revenue], ALLSELECTED ( customers[rfm_segment] ) ) )

Expected revenue 90d (ranking only) = SUM ( customers[expected_revenue_90d] )

Monthly revenue = SUM ( invoices[invoice_revenue] )
```

Formats: percentages with 1 decimal, revenue in £ with no decimals, probability with 2 decimals.

## 4. Pages

Same palette as the report: dark blue `#1757AC` for the main measure, light blue `#84B9F3` for the comparison, greys for text. No pie charts, no gauges, no decimals that carry no meaning.

### Page 1 – Retention overview

| Visual | Fields | Notes |
| --- | --- | --- |
| 3 cards | New-customer retention M+3 · Customers at risk · Second-order rate | Title of each card in plain words, as in the README |
| Matrix (heatmap) | Rows: cohort_month (filter is_left_censored_cohort = False) · Columns: months_since_first (1 to 12) · Values: Retention rate | Conditional formatting: background, one blue scale |
| Line chart | Axis: second_purchase_curve[day] · Values: share_returned | Constant line at 88 days, labelled "At-risk threshold" |
| Clustered bar | Axis: customers[status] · Values: Share of customers, Share of net revenue | |
| Slicer | customers[country] | Affects cards 2 and 3 and the bar chart only: write it in a text box |

### Page 2 – Who to contact

| Visual | Fields | Notes |
| --- | --- | --- |
| Slicers | status (at_risk preselected) · rfm_segment · country | Horizontal, in one row at the top |
| Cards | Customers · Expected revenue 90d (ranking only) | Text box under the second card: "Model estimate, about 25% below actual revenue in the test period: use to rank, not to forecast." |
| Table | customer_id · rfm_segment · status · days_since_last_purchase · n_invoices · net_revenue · p_alive · expected_revenue_90d | Sorted by expected_revenue_90d, descending. Data bars on expected_revenue_90d. |

Add a page-level filter: status = at_risk **or** rfm_segment = cannot_lose (advanced filtering, or a calculated column `In contact list`).

### Page 3 – Segments and large accounts

| Visual | Fields | Notes |
| --- | --- | --- |
| Clustered bar | Axis: rfm_segment · Values: Share of net revenue, Share of customers | Sorted by Share of net revenue |
| Slicers | is_top1_revenue · is_bulk_buyer | Text box: "Untick True to see the analysis without the largest customers or the bulk buyers (README section 5.5)." |

## 5. Check before publishing

With no slicer applied, the dashboard must show the README figures:

| Measure | Expected |
| --- | ---: |
| Customers | 5,852 |
| Customers at risk | 409 |
| New-customer retention M+3 | 21.1% |
| Second-order rate | 40.7% |
| Page 2, loyal at-risk customers | 174 |
| Page 3, champions' share of net revenue (all customers) | 52.7% |
| Page 3, same without top 1% (is_top1_revenue = False) | 37.1% |

Then save `powerbi/customer_retention.pbix` and export one screenshot per page to `reports/figures/powerbi_page1.png`, `powerbi_page2.png`, `powerbi_page3.png`.
