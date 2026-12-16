# Power BI dashboard – build specification

**Purpose:** a working tool for the CRM manager, not a copy of the README. It follows the three north-star metrics and, above all, gives a **filterable contact list** of at-risk and "cannot lose" customers, ranked by expected revenue.

**Files:** data in `powerbi/data/` (produced by `python src/export_powerbi.py`), theme in `powerbi/theme.json`, result saved as `powerbi/customer_retention.pbix`.

![Data model](../powerbi/data_model.png)

---

## Step 1 – Load the data

1. Open Power BI Desktop, blank report.
2. **Set the import locale first.** On a PC with French settings, Power BI reads `375.9` as text or as 3759. Go to *File → Options and settings → Options → Current file → Regional settings* and set *Locale for import* to **English (United Kingdom)**.
3. *Home → Get data → Text/CSV*, select `powerbi/data/customers.csv`, then click **Transform Data** (not *Load*). Power Query opens.
4. In Power Query, *Home → New Source → Text/CSV* to add the four other files: `invoices.csv`, `cohort_retention.csv`, `second_purchase_curve.csv`, `thresholds.csv`.
5. Rename the queries without `.csv` (double-click the name on the left): `customers`, `invoices`, `cohort_retention`, `second_purchase_curve`, `thresholds`.
6. Check the types: click the icon at the left of each column header.

| Table | Column | Type |
| --- | --- | --- |
| customers | customer_id, n_invoices, days_since_last_purchase, r_score, f_score, m_score, days_to_second_purchase | Whole number |
| customers | cohort_month, first_purchase_date, last_purchase_date | Date |
| customers | is_left_censored_cohort, observable_88_days, is_top1_revenue, is_bulk_buyer | True/False |
| customers | net_revenue, p_alive, expected_purchases_90d, expected_revenue_90d | Decimal number |
| invoices | invoice | **Text** (some invoice numbers are not numeric) |
| invoices | customer_id | Whole number |
| invoices | invoice_date | Date |
| invoices | invoice_revenue | Decimal number |
| cohort_retention | cohort_month | Date |
| second_purchase_curve | share_returned | Decimal number |

7. *Home → Close & Apply*.

## Step 2 – Model

1. Open the **Model view** (third icon on the left bar).
2. Drag `customer_id` from `invoices` onto `customer_id` in `customers`. In the dialog: cardinality **Many to one (\*:1)**, cross-filter direction **Single**.
3. Create the date table: *Modeling → New table*, paste:

```DAX
Date =
ADDCOLUMNS (
    CALENDAR ( DATE ( 2009, 12, 1 ), DATE ( 2011, 12, 31 ) ),
    "Month", DATE ( YEAR ( [Date] ), MONTH ( [Date] ), 1 )
)
```

4. Select the `Date` table, *Table tools → Mark as date table*, choose the `Date` column.
5. Drag `invoice_date` from `invoices` onto `Date[Date]`: Many to one, Single.
6. Leave `cohort_retention`, `second_purchase_curve` and `thresholds` without relationships: they are already aggregated.

The result must look like the diagram at the top of this page.

## Step 3 – Measures

1. *Home → Enter data*, name the table `_Measures`, click *Load*.
2. Select `_Measures` in the Data pane, then *Home → New measure* for each measure below (one at a time).
3. When all measures exist, delete the default `Column1` of `_Measures`: the table moves to the top of the Data pane.

```DAX
Customers = COUNTROWS ( customers )

Net revenue = SUM ( customers[net_revenue] )

At-risk threshold (days) = MAX ( thresholds[at_risk_after_days] )

Customers at risk =
CALCULATE ( [Customers], customers[status] = "at_risk" )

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
DIVIDE ( [Customers], CALCULATE ( [Customers], ALLSELECTED ( customers ) ) )

Share of net revenue =
DIVIDE ( [Net revenue], CALCULATE ( [Net revenue], ALLSELECTED ( customers ) ) )

Expected revenue 90d (ranking only) = SUM ( customers[expected_revenue_90d] )
```

4. Formats (select the measure, *Measure tools*): percentages with 1 decimal for the three rates and two shares; `Net revenue` and `Expected revenue 90d` as currency **£ English (United Kingdom)**, 0 decimals. Same for the columns `customers[net_revenue]` and `customers[expected_revenue_90d]` (*Column tools*), and `customers[p_alive]` as decimal number with 2 decimals.

5. Add one calculated column for the contact list (*Table tools → New column* on `customers`):

```DAX
In contact list =
customers[status] = "at_risk" || customers[rfm_segment] = "cannot_lose"
```

## Step 4 – Theme and page set-up

1. *View → Themes → Browse for themes*, select `powerbi/theme.json`. Colours, fonts and the light grey page background are applied to every visual.
2. Rename the pages (double-click the tab at the bottom): `Retention overview`, `Who to contact`, `Segments and large accounts`.
3. On each page, a text box at the top with the page question in one sentence (*Insert → Text box*), for example "Are new customers coming back, and when?".

Rules for every visual: title written as the message, not the field name; no pie chart, no gauge; no decimal that carries no meaning; at most five visuals per page.

## Step 5 – Page 1: Retention overview

**Question:** are new customers coming back, and when?

1. **Three cards** in a row at the top (*Insert → Card*, one measure each):
   - `New-customer retention M+3` – title "New customers buying in month 3"
   - `Customers at risk` – title "Customers at risk (89–148 days)"
   - `Second-order rate` – title "New customers back within 88 days"
2. **Cohort heatmap** (*Matrix*):
   - Rows: `cohort_retention[cohort_month]`. Click the arrow next to the field in the well and choose `cohort_month` instead of *Date Hierarchy*.
   - Columns: `cohort_retention[months_since_first]`. Values: `Retention rate`.
   - Visual filters (Filters pane): `months_since_first` between 1 and 12; `is_left_censored_cohort` is False.
   - *Format → Cell elements → Background color → fx*: format style *Gradient*, lowest value white, highest value `#1757AC`.
   - Title: "Share of each cohort buying in a given month".
3. **Second-purchase curve** (*Line chart*):
   - X-axis: `second_purchase_curve[day]`, axis type *Continuous*. Y-axis: `share_returned` (sum), format %.
   - *Analytics pane* (magnifier icon) → *X-axis constant line* → value 88, data label on, name "At-risk threshold".
   - Title: "New customers who came back, by days since first purchase".
4. **Status bar chart** (*Clustered bar chart*): Y-axis `customers[status]`; X-axis `Share of customers` and `Share of net revenue`. Title: "One customer in two is active and brings four fifths of revenue".
5. **Country slicer** (*Slicer*, field `customers[country]`, style *Dropdown*), with a small text box: "Filters the cards on customers and the status chart. The cohort matrix and the curve cover all countries."

## Step 6 – Page 2: Who to contact

**Question:** which customers should the CRM team contact first?

1. **Page filter:** in the Filters pane, *Filters on this page* → drag `In contact list` → tick True.
2. **Slicers in one row at the top:** `status`, `rfm_segment`, `country` (style *Dropdown*).
3. **Two cards:** `Customers` (title "Customers in the list") and `Expected revenue 90d (ranking only)` (title "Expected revenue, next 90 days"). Text box under the second card: "Model estimate, about 25% below actual revenue in the test period: use it to rank, not to forecast."
4. **Contact table** (*Table*): `customer_id`, `rfm_segment`, `status`, `days_since_last_purchase`, `n_invoices`, `net_revenue`, `p_alive`, `expected_revenue_90d`.
   - Set each numeric field to *Don't summarize* (arrow next to the field in the well).
   - Rename the columns in the well: "Customer", "Segment", "Status", "Days since last purchase", "Orders", "Net revenue", "Probability active", "Expected revenue 90d".
   - Sort by "Expected revenue 90d", descending (click the column header).
   - *Format → Cell elements*: *Data bars* on "Expected revenue 90d".
   - Title: "Contact list, ranked by expected revenue".

## Step 7 – Page 3: Segments and large accounts

**Question:** where does revenue come from, and does it depend on a few accounts?

1. **Segment bar chart** (*Clustered bar chart*): Y-axis `rfm_segment`; X-axis `Share of net revenue` and `Share of customers`. Sort by `Share of net revenue` (*More options … → Sort axis*). Title: "Champions and loyal customers bring most of the revenue".
2. **Two slicers** (style *Tile*): `is_top1_revenue` and `is_bulk_buyer`. Text box: "Untick True to see the same view without the top 1% of customers by revenue, or without the bulk buyers (README section 5.5)."

## Step 8 – Check before saving

With no slicer applied (*Reset to default* at the top right if needed):

| Where | Measure | Expected |
| --- | --- | ---: |
| Page 1 | New customers buying in month 3 | 21.1% |
| Page 1 | Customers at risk | 409 |
| Page 1 | New customers back within 88 days | 40.7% |
| Page 2 | Customers in the list | 475 (409 at risk + 66 cannot lose) |
| Page 2, segment = loyal | Customers in the list | 174 |
| Page 3 | Champions, share of net revenue | 52.7% |
| Page 3, is_top1_revenue = False only | Champions, share of net revenue | 37.1% |

If a figure differs, check the import locale (step 1.2) and the column types first.

## Step 9 – Save and export

1. *File → Save as* → `powerbi/customer_retention.pbix`.
2. One screenshot per page (*Windows + Shift + S*, rectangle around the canvas), saved as `reports/figures/powerbi_page1.png`, `powerbi_page2.png`, `powerbi_page3.png`.
