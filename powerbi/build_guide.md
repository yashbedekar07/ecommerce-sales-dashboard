# Power BI build guide

This guide builds a 3-page dashboard by hand, click by click. Work from top to bottom, and save often with **Ctrl+S**.

**Contents**
1. [Definitions](#1-definitions)
2. [Before you start](#2-before-you-start)
3. [Import the data](#3-import-the-data)
4. [Date table](#4-date-table)
5. [Star schema and relationships](#5-star-schema-and-relationships)
6. [DAX measures](#6-dax-measures)
7. [Page 1: Sales Overview](#7-page-1-sales-overview)
8. [Page 2: Products and Customers](#8-page-2-products-and-customers)
9. [Page 3: Delivery and Reviews](#9-page-3-delivery-and-reviews)
10. [Checklist: compare with SQL](#10-checklist-compare-with-sql)
11. [If a number is wrong](#11-if-a-number-is-wrong)

---

## 1. Definitions

These are the same rules as in `sql/02_analysis.sql`.

| Term | Rule |
|---|---|
| Revenue | Item price only. **Freight is not included.** |
| Orders counted | **Delivered orders only** (`order_status = "delivered"`). |
| Customer | A real person (`customer_unique_id`), not `customer_id`, which is new for every order. |
| Late | Delivered on a later **date** than estimated. **The exact time is ignored**, so arriving on the promised day is on time. |
| Incomplete month | Orders on fewer than 25 different days: Sep, Oct and Dec 2016, and Sep and Oct 2018. Nov 2016 has no orders. **Trend charts leave these months out.** |
| Currency | Brazilian real (R$). |

Cards show **all** delivered orders. Trend charts show January 2017 to August 2018 only. So the chart months add up to R$13,181,027.13, while the Revenue card shows R$13,221,498.11. The difference, R$40,470.98, is the 2016 sales.

---

## 2. Before you start

### 2.1 Install the MySQL component
Power BI needs **MySQL Connector/NET** to read MySQL.

1. Close Power BI Desktop.
2. Go to <https://dev.mysql.com/downloads/connector/net/>, download the Windows installer and run it with the default options.
3. Restart the PC if Power BI does not find the component later.

### 2.2 Check that MySQL is running
In PowerShell, this should show `Running`:

```powershell
Get-Service MySQL84
```

### 2.3 Check that the views exist
The dashboard uses 5 views from `sql/03_star_schema.sql`. They are already in your `olist` database. On a new PC, run that file in MySQL after `sql/load_data.py`.

### 2.4 Turn off two automatic settings
1. Open Power BI Desktop and create a **Blank report**.
2. Click **File > Options and settings > Options**.
3. Under **CURRENT FILE**, click **Data Load**.
4. Untick **Auto date/time**. You will build your own date table.
5. Untick **Autodetect new relationships after data is loaded**. You will create them yourself, so you can explain them.
6. Click **OK**.
7. Click **File > Save as** and save it as `powerbi/ecommerce_dashboard.pbix`.

---

## 3. Import the data

### 3.1 Connect
1. Click **Home > Get data > More**.
2. Search for `MySQL`, select **MySQL database** and click **Connect**.
3. Server: `127.0.0.1:3306`. Database: `olist`. Click **OK**.
4. If asked for a login, choose the **Database** tab on the left (not Windows). Enter your MySQL user and password, then click **Connect**.
5. If Power BI says it cannot use an encrypted connection, click **OK**. This is acceptable here because MySQL is on your own PC.

### 3.2 Choose the tables
1. In the Navigator, tick only these 5 views:
   - `olist.dim_customer`
   - `olist.dim_product`
   - `olist.dim_seller`
   - `olist.fact_items`
   - `olist.fact_orders`
2. Click **Transform Data**, not Load.

### 3.3 Tidy up in Power Query
1. In the **Queries** list on the left, remove the `olist ` part of each name: right-click > **Rename**. The names must be exactly `dim_customer`, `dim_product`, `dim_seller`, `fact_items` and `fact_orders`.
2. Click `fact_items`. Click the icon to the left of the `purchase_date` heading and choose **Date**.
3. Do the same for `purchase_date` in `fact_orders`.
4. Check that `price` and `freight_value` are decimal numbers, and that `is_late`, `review_score` and `order_review_score` are whole numbers.
5. Click **Home > Close & Apply**. If asked about the storage mode, choose **Import**.

---

## 4. Date table

A date table has one row for every day. Month-over-month growth needs it, because orders alone may skip days.

> **Commas or semicolons?** The formulas here use commas. If your Power BI shows an error at a comma, your regional settings may need `;` instead.

### 4.1 Create it
1. Click **Modeling > New table**.
2. Replace the text in the formula bar with this, then press **Enter**:

```dax
dim_date =
ADDCOLUMNS (
    CALENDAR ( DATE ( 2016, 1, 1 ), DATE ( 2018, 12, 31 ) ),
    "Year", YEAR ( [Date] ),
    "Month Number", MONTH ( [Date] ),
    "Year Month", YEAR ( [Date] ) & "-" & RIGHT ( "0" & MONTH ( [Date] ), 2 ),
    "Month Status",
        IF (
            [Date] >= DATE ( 2017, 1, 1 ) && [Date] <= DATE ( 2018, 8, 31 ),
            "Complete",
            "Incomplete"
        )
)
```

- `Year Month` looks like `2017-11`, so it sorts correctly as text.
- `Month Status` is the flag for incomplete months. The dates come from Check A in `sql/02_analysis.sql`.

### 4.2 Finish it
1. In the **Data** pane, click `dim_date`, then its `Date` column. Under **Column tools**, set **Data type** to **Date**.
2. Click the `Year` column. Under **Column tools**, set **Summarization** to **Don't summarize**. Do the same for `Month Number`.
3. Right-click `dim_date` > **Mark as date table**. Turn it on, choose the `Date` column and save.

---

## 5. Star schema and relationships

**Fact** tables hold events and numbers. **Dimension** tables describe them and are used to filter.

```text
dim_date     ---+
dim_customer ---+
dim_product  ---+--->  fact_items    (one row per item)
dim_seller   ---+

dim_date     ---+
dim_customer ---+--->  fact_orders   (one row per order)
```

| Table | One row is | Used for |
|---|---|---|
| `fact_items` | One item in an order | Revenue, orders, customers |
| `fact_orders` | One order | Late delivery, review scores |
| `dim_date` | One day | Trends and the year slicer |
| `dim_customer` | One `customer_id` | State |
| `dim_product` | One product | Category |
| `dim_seller` | One seller | Extra analysis, not used on the 3 pages |

**Why two fact tables?** An order can have many items. If delivery and reviews were stored per item, an order with 5 items would count 5 times.

### 5.1 Create the relationships
1. Click the **Model view** icon on the left edge.
2. If you see any lines between tables, right-click each one > **Delete**.
3. Click **Home > Manage relationships > New relationship**.
4. Create these 6 relationships. For each one, choose the tables and columns, then set the options below.

| # | From (many side) | To (one side) | Column in "from" | Column in "to" |
|---|---|---|---|---|
| 1 | `fact_items` | `dim_date` | `purchase_date` | `Date` |
| 2 | `fact_orders` | `dim_date` | `purchase_date` | `Date` |
| 3 | `fact_items` | `dim_customer` | `customer_id` | `customer_id` |
| 4 | `fact_orders` | `dim_customer` | `customer_id` | `customer_id` |
| 5 | `fact_items` | `dim_product` | `product_id` | `product_id` |
| 6 | `fact_items` | `dim_seller` | `seller_id` | `seller_id` |

Options for **all 6**:
- **Cardinality:** Many to one (*:1)
- **Cross-filter direction:** Single
- **Make this relationship active:** ticked

> **Watch out for number 4.** Power BI may suggest **One to one**, because each `customer_id` has one order. Change it to **Many to one**, so filters only flow from the dimension to the fact.

**Do not connect `fact_items` to `fact_orders`.** They share filters through the dimensions.

---

## 6. DAX measures

A measure is a formula that is recalculated for every filter, chart bar and card.

### 6.1 Make a home for the measures
1. Click **Home > Enter data**. Name the table `_Measures` and click **Load**.
2. For each measure: right-click `_Measures` > **New measure**, paste the formula and press **Enter**.
3. Set the format under **Measure tools**.
4. After the first measure, right-click `Column1` in `_Measures` > **Delete from model**.

Create them in this order, because later measures use earlier ones.

### 6.2 Sales measures

**1. Revenue** is the total item price of delivered orders, without freight. *Format: Currency, R$, 2 decimals.*
```dax
Revenue =
CALCULATE (
    SUM ( fact_items[price] ),
    fact_items[order_status] = "delivered"
)
```

**2. Orders** is the number of different delivered orders. *Format: Whole number.*
```dax
Orders =
CALCULATE (
    DISTINCTCOUNT ( fact_items[order_id] ),
    fact_items[order_status] = "delivered"
)
```

**3. AOV** (average order value) is revenue divided by orders. *Format: Currency, R$, 2 decimals.*
```dax
AOV = DIVIDE ( [Revenue], [Orders] )
```

**4. Revenue Previous Month** is the revenue of the month before, but only if that month is complete. *Format: Currency, R$, 2 decimals.*
```dax
Revenue Previous Month =
IF (
    HASONEVALUE ( dim_date[Year Month] ),
    CALCULATE (
        [Revenue],
        DATEADD ( dim_date[Date], -1, MONTH ),
        dim_date[Month Status] = "Complete"
    )
)
```

**5. MoM Growth %** is the percentage change in revenue from the previous month, and is blank when either month is incomplete. *Format: Percentage, 2 decimals.*
```dax
MoM Growth % =
IF (
    SELECTEDVALUE ( dim_date[Month Status] ) = "Complete",
    DIVIDE ( [Revenue] - [Revenue Previous Month], [Revenue Previous Month] )
)
```

**6. Revenue Share %** is a category's percentage of the revenue of all products. *Format: Percentage, 2 decimals.*
```dax
Revenue Share % =
DIVIDE ( [Revenue], CALCULATE ( [Revenue], ALL ( dim_product ) ) )
```

### 6.3 Customer measures

**7. Customers** is the number of different people with a delivered order. *Format: Whole number.*
```dax
Customers =
CALCULATE (
    DISTINCTCOUNT ( fact_items[customer_unique_id] ),
    fact_items[order_status] = "delivered"
)
```

**8. Repeat Customers** is the number of people with at least 2 delivered orders in the selected period. *Format: Whole number.*
```dax
Repeat Customers =
COUNTROWS (
    FILTER ( VALUES ( fact_items[customer_unique_id] ), [Orders] >= 2 )
)
```

**9. Repeat Customer %** is the percentage of customers who are repeat customers. *Format: Percentage, 2 decimals.*
```dax
Repeat Customer % = DIVIDE ( [Repeat Customers], [Customers] )
```

### 6.4 Delivery measures

**10. Orders With Delivery Date** is the number of delivered orders that have a delivery date to measure. *Format: Whole number.*
```dax
Orders With Delivery Date =
CALCULATE (
    COUNT ( fact_orders[is_late] ),
    fact_orders[order_status] = "delivered"
)
```

**11. Late Orders** is the number of delivered orders that arrived on a later date than estimated. *Format: Whole number.*
```dax
Late Orders =
CALCULATE (
    SUM ( fact_orders[is_late] ),
    fact_orders[order_status] = "delivered"
)
```

**12. Late Delivery %** is late orders divided by delivered orders that have a delivery date. *Format: Percentage, 2 decimals.*
```dax
Late Delivery % = DIVIDE ( [Late Orders], [Orders With Delivery Date] )
```

### 6.5 Review measures

**13. Reviews** is the number of delivered orders that have a review. *Format: Whole number.*
```dax
Reviews =
CALCULATE (
    COUNT ( fact_orders[review_score] ),
    fact_orders[order_status] = "delivered"
)
```

**14. Average Review Score** is the average score, from 1 to 5, of delivered orders that have a review. *Format: Decimal number, 2 decimals.*
```dax
Average Review Score =
CALCULATE (
    AVERAGE ( fact_orders[review_score] ),
    fact_orders[order_status] = "delivered"
)
```

**15. Category Reviews** is the number of reviewed delivered orders that contain the category. *Format: Whole number.*
```dax
Category Reviews =
CALCULATE (
    COUNTX (
        SUMMARIZE ( fact_items, fact_items[order_id], fact_items[order_review_score] ),
        fact_items[order_review_score]
    ),
    fact_items[order_status] = "delivered"
)
```

**16. Category Review Score** is the average score of delivered orders that contain the category, counting each order once. *Format: Decimal number, 2 decimals.*
```dax
Category Review Score =
CALCULATE (
    AVERAGEX (
        SUMMARIZE ( fact_items, fact_items[order_id], fact_items[order_review_score] ),
        fact_items[order_review_score]
    ),
    fact_items[order_status] = "delivered"
)
```

> **Why do categories need their own review measures?** `dim_product` filters `fact_items`, not `fact_orders`. If you put *Average Review Score* on a category chart, every category would show the same number. `SUMMARIZE` makes one row per order, so an order with 5 items counts its review once.

---

## 7. Page 1: Sales Overview

**Question it answers:** how much do we sell, and is it growing?

### How to add any visual
1. Click an empty part of the page, so that nothing is selected.
2. Click the visual's icon in the **Visualizations** pane.
3. Drag fields from the **Data** pane into the boxes named in the tables below.
4. To set the exact position, click the visual, then **Format visual > General > Properties > Size** and **Position**.
5. To set a title, use **Format visual > General > Title**.

The page is 1280 x 720. Double-click the page tab at the bottom to rename it `Sales Overview`.

### Layout

```text
+------------------------------------------------------+
| Sales Overview                          [Year slicer] |
| [Revenue]     [Orders]      [AOV]        [Customers]  |
| [ Monthly revenue: line chart, full width           ] |
| [ MoM growth: columns     ] [ Monthly AOV: line     ] |
| Note about the data                                   |
+------------------------------------------------------+
```

| Visual | Fields | X | Y | Width | Height |
|---|---|---|---|---|---|
| Text box | `Sales Overview` | 20 | 15 | 900 | 45 |
| Slicer | Field: `dim_date[Year]` | 1040 | 10 | 220 | 60 |
| Card | `Revenue` | 20 | 75 | 295 | 90 |
| Card | `Orders` | 335 | 75 | 295 | 90 |
| Card | `AOV` | 650 | 75 | 295 | 90 |
| Card | `Customers` | 965 | 75 | 295 | 90 |
| Line chart, "Monthly revenue (R$)" | X-axis: `dim_date[Year Month]`, Y-axis: `Revenue` | 20 | 180 | 1240 | 245 |
| Clustered column chart, "Month-over-month revenue growth" | X-axis: `dim_date[Year Month]`, Y-axis: `MoM Growth %` | 20 | 440 | 610 | 225 |
| Line chart, "Average order value by month (R$)" | X-axis: `dim_date[Year Month]`, Y-axis: `AOV` | 650 | 440 | 610 | 225 |
| Text box | The note below | 20 | 675 | 1240 | 35 |

**Note text:** `Delivered orders only. Revenue excludes freight. Trend charts show complete months only (Jan 2017 to Aug 2018).`

### Settings
1. **Slicer:** Format visual > Visual > Slicer settings > Options > Style > **Dropdown**.
2. **Cards:** set **Display units** to **None**, so you can compare exact numbers with the checklist. You can shorten them afterwards.
3. **All 3 charts, incomplete months:** click the chart. In the **Filters** pane, drag `dim_date[Month Status]` to **Filters on this visual** and tick only **Complete**.
4. **All 3 charts, order of months:** click **...** on the chart > **Sort axis** > **Year Month**, then **Sort ascending**.

February 2017 shows growth of 109.51%, because January 2017 was very small. This is correct, but be ready to explain it.

---

## 8. Page 2: Products and Customers

**Question it answers:** what sells, who buys, and do they come back?

Click **+** next to the page tab and rename the new page `Products and Customers`.

```text
+--------------------------------------------------------------+
| Products and Customers              [Year]  [Customer state] |
| [Customers]  [Repeat customers]  [Repeat customer %]  [AOV]  |
| [ Top 10 categories ] [ Top 10 states   ] [ Top 10 states ]  |
| [ by revenue        ] [ by revenue      ] [ by customers  ]  |
| Note about the data                                          |
+--------------------------------------------------------------+
```

| Visual | Fields | X | Y | Width | Height |
|---|---|---|---|---|---|
| Text box | `Products and Customers`, with the page's question below it | 20 | 2 | 760 | 78 |
| Slicer | Field: `dim_date[Year]` | 800 | 10 | 220 | 62 |
| Slicer | Field: `dim_customer[customer_state]` | 1040 | 10 | 220 | 62 |
| Card | `Customers` | 20 | 82 | 295 | 86 |
| Card | `Repeat Customers` | 335 | 82 | 295 | 86 |
| Card | `Repeat Customer %` | 650 | 82 | 295 | 86 |
| Card | `AOV` | 965 | 82 | 295 | 86 |
| Clustered bar chart, "Top 10 categories by revenue (R$)" | Y-axis: `dim_product[category]`, X-axis: `Revenue`, Tooltips: `Revenue Share %` | 20 | 180 | 402 | 498 |
| Clustered bar chart, "Top 10 states by revenue (R$)" | Y-axis: `dim_customer[customer_state]`, X-axis: `Revenue` | 439 | 180 | 402 | 498 |
| Clustered bar chart, "Top 10 states by customers" | Y-axis: `dim_customer[customer_state]`, X-axis: `Customers` | 858 | 180 | 402 | 498 |
| Text box | The note below | 20 | 684 | 1240 | 30 |

**Note text:** `Delivered orders only. Revenue excludes freight. A customer is a unique person. If you pick a year, repeat customers are those who bought more than once within that year.`

The three charts stand side by side at full height, so all 10 bars fit without scrolling.

### Settings
1. **Slicers:** copy the year slicer from page 1 with Ctrl+C and Ctrl+V. If asked, choose **Sync**, so the year stays the same on every page. Do the same with the customer state slicer. If page 1 doesn't have one yet, add it there first.
2. **Top 10 on each chart:** in the **Filters** pane, open the category or state field. Set **Filter type** to **Top N**, show **Top 10**, drag the chart's measure into **By value** and click **Apply filter**.
3. **Sort each chart:** **...** > **Sort axis** > choose the measure > **Sort descending**.
4. **Data labels:** Format visual > Visual > Data labels > **On**.

**Year slicer and repeat customers:** when you choose a year, someone who bought once in 2017 and once in 2018 does not count as a repeat customer in either year. Use **All** years for the main figure.

**State slicer:** when you choose one state, both state charts show only that state. This is normal.

---

## 9. Page 3: Delivery and Reviews

**Question it answers:** do we deliver on time, and does it affect customer happiness?

Add a page and rename it `Delivery and Reviews`.

```text
+------------------------------------------------------+
| Delivery and Reviews                    [Year slicer] |
| [Late %] [Late Orders] [Orders measured] [Avg review] |
| [ Late % by month: line   ] [ Review score by delay  ]|
| [ Late % by state: bars   ] [ Lowest-rated categories]|
| Note about the data                                   |
+------------------------------------------------------+
```

| Visual | Fields | X | Y | Width | Height |
|---|---|---|---|---|---|
| Text box | `Delivery and Reviews` | 20 | 15 | 900 | 45 |
| Slicer | Field: `dim_date[Year]` | 1040 | 10 | 220 | 60 |
| Card | `Late Delivery %` | 20 | 75 | 295 | 90 |
| Card | `Late Orders` | 335 | 75 | 295 | 90 |
| Card | `Orders With Delivery Date` | 650 | 75 | 295 | 90 |
| Card | `Average Review Score` | 965 | 75 | 295 | 90 |
| Line chart, "Late delivery % by purchase month" | X-axis: `dim_date[Year Month]`, Y-axis: `Late Delivery %`, Tooltips: `Average Review Score` | 20 | 180 | 610 | 235 |
| Clustered column chart, "Average review score by delivery delay" | X-axis: `fact_orders[delivery_group]`, Y-axis: `Average Review Score`, Tooltips: `Reviews` | 650 | 180 | 610 | 235 |
| Clustered bar chart, "Late delivery % by state (100+ orders)" | Y-axis: `dim_customer[customer_state]`, X-axis: `Late Delivery %`, Tooltips: `Orders With Delivery Date` | 20 | 430 | 610 | 235 |
| Clustered bar chart, "Lowest-rated categories (100+ reviews)" | Y-axis: `dim_product[category]`, X-axis: `Category Review Score`, Tooltips: `Category Reviews` | 650 | 430 | 610 | 235 |
| Text box | The note below | 20 | 675 | 1240 | 35 |

**Note text:** `Delivered orders only. Late means delivered on a later date than estimated; the time of day is ignored. The link with reviews does not prove cause.`

### Settings
1. **Late % by month:** filter `dim_date[Month Status]` to **Complete** and sort by **Year Month** ascending, as on page 1.
2. **Review score by delay:** in the **Filters** pane, open `delivery_group` and untick **(Blank)**. Those orders have no delivery to measure. Sort by `delivery_group` ascending, and set the Y-axis to start at 0.
3. **Late % by state:** drag `Orders With Delivery Date` to **Filters on this visual**, choose **is greater than or equal to**, type `100` and click **Apply filter**. Sort by `Late Delivery %` descending.
4. **Lowest-rated categories:** drag `Category Reviews` to **Filters on this visual**, choose **is greater than or equal to**, type `100` and click **Apply filter**. Sort by `Category Review Score` **ascending**.

Do not add a Top N filter to the last two charts. It could pick small states or categories before the "100 or more" rule is applied. The chart scrolls instead.

**Do not add a category slicer to this page.** Category does not filter `fact_orders`, so the late delivery visuals would not change.

---

## 10. Checklist: compare with SQL

Clear the year slicer so that it shows **All**, unless a table says otherwise. The numbers are the MySQL results of `sql/04_dashboard_checks.sql`. Small differences in the last decimal are only rounding.

To see exact chart values, click **...** on the chart > **Show as a table**.

### 10.1 Rows imported
In **Table view**, click each table and read the row count at the bottom.

| Table | Rows | Match? |
|---|---|---|
| dim_customer | 99,441 | ☐ |
| dim_product | 32,951 | ☐ |
| dim_seller | 3,095 | ☐ |
| fact_items | 112,650 | ☐ |
| fact_orders | 99,441 | ☐ |

### 10.2 Sales cards (pages 1 and 2)
Use the slicer to test each year.

| Year | Revenue (R$) | Orders | AOV (R$) | Customers | Match? |
|---|---|---|---|---|---|
| 2016 | 40,470.98 | 267 | 151.58 | 264 | ☐ |
| 2017 | 5,962,902.01 | 43,428 | 137.31 | 42,136 | ☐ |
| 2018 | 7,218,125.12 | 52,783 | 136.75 | 51,612 | ☐ |
| All | 13,221,498.11 | 96,478 | 137.04 | 93,358 | ☐ |

Customers for each year add up to more than the total, because some people bought in more than one year.

### 10.3 Delivery and review cards (page 3)

| Year | Orders With Delivery Date | Late Orders | Late Delivery % | Average review score | Match? |
|---|---|---|---|---|---|
| 2016 | 267 | 3 | 1.12% | 4.00 | ☐ |
| 2017 | 43,426 | 2,453 | 5.65% | 4.17 | ☐ |
| 2018 | 52,777 | 4,078 | 7.73% | 4.14 | ☐ |
| All | 96,470 | 6,534 | 6.77% | 4.16 | ☐ |

### 10.4 Repeat customers (page 2)

| Repeat Customers | Repeat Customer % | Match? |
|---|---|---|
| 2,801 | 3.00% | ☐ |

### 10.5 Monthly sales (page 1)

| Month | Revenue (R$) | Orders | AOV (R$) | MoM Growth % | Match? |
|---|---|---|---|---|---|
| 2017-01 | 111,798.36 | 750 | 149.06 | blank | ☐ |
| 2017-02 | 234,223.40 | 1,653 | 141.70 | 109.51% | ☐ |
| 2017-03 | 359,198.85 | 2,546 | 141.08 | 53.36% | ☐ |
| 2017-04 | 340,669.68 | 2,303 | 147.92 | -5.16% | ☐ |
| 2017-05 | 489,338.25 | 3,546 | 138.00 | 43.64% | ☐ |
| 2017-06 | 421,923.37 | 3,135 | 134.58 | -13.78% | ☐ |
| 2017-07 | 481,604.52 | 3,872 | 124.38 | 14.15% | ☐ |
| 2017-08 | 554,699.70 | 4,193 | 132.29 | 15.18% | ☐ |
| 2017-09 | 607,399.67 | 4,150 | 146.36 | 9.50% | ☐ |
| 2017-10 | 648,247.65 | 4,478 | 144.76 | 6.73% | ☐ |
| 2017-11 | 987,765.37 | 7,289 | 135.51 | 52.37% | ☐ |
| 2017-12 | 726,033.19 | 5,513 | 131.69 | -26.50% | ☐ |
| 2018-01 | 924,645.00 | 7,069 | 130.80 | 27.36% | ☐ |
| 2018-02 | 826,437.13 | 6,555 | 126.08 | -10.62% | ☐ |
| 2018-03 | 953,356.25 | 7,003 | 136.14 | 15.36% | ☐ |
| 2018-04 | 973,534.09 | 6,798 | 143.21 | 2.12% | ☐ |
| 2018-05 | 977,544.69 | 6,749 | 144.84 | 0.41% | ☐ |
| 2018-06 | 856,077.86 | 6,099 | 140.36 | -12.43% | ☐ |
| 2018-07 | 867,953.46 | 6,159 | 140.92 | 1.39% | ☐ |
| 2018-08 | 838,576.64 | 6,351 | 132.04 | -3.38% | ☐ |

### 10.6 Monthly late delivery % (page 3)
The review score is in the tooltip.

| Month | Late Delivery % | Average review score | Match? |
|---|---|---|---|
| 2017-01 | 2.93% | 4.20 | ☐ |
| 2017-02 | 2.96% | 4.20 | ☐ |
| 2017-03 | 4.56% | 4.19 | ☐ |
| 2017-04 | 6.56% | 4.14 | ☐ |
| 2017-05 | 2.99% | 4.24 | ☐ |
| 2017-06 | 3.03% | 4.22 | ☐ |
| 2017-07 | 2.79% | 4.26 | ☐ |
| 2017-08 | 2.91% | 4.31 | ☐ |
| 2017-09 | 4.39% | 4.27 | ☐ |
| 2017-10 | 4.18% | 4.20 | ☐ |
| 2017-11 | 12.40% | 3.99 | ☐ |
| 2017-12 | 7.46% | 4.09 | ☐ |
| 2018-01 | 5.70% | 4.11 | ☐ |
| 2018-02 | 14.13% | 3.88 | ☐ |
| 2018-03 | 18.96% | 3.81 | ☐ |
| 2018-04 | 4.50% | 4.21 | ☐ |
| 2018-05 | 6.56% | 4.24 | ☐ |
| 2018-06 | 1.16% | 4.31 | ☐ |
| 2018-07 | 3.38% | 4.32 | ☐ |
| 2018-08 | 6.19% | 4.31 | ☐ |

### 10.7 Top 10 categories by revenue (page 2)
The share is in the tooltip.

| Category | Revenue (R$) | Revenue Share % | Match? |
|---|---|---|---|
| health_beauty | 1,233,131.72 | 9.33% | ☐ |
| watches_gifts | 1,166,176.98 | 8.82% | ☐ |
| bed_bath_table | 1,023,434.76 | 7.74% | ☐ |
| sports_leisure | 954,852.55 | 7.22% | ☐ |
| computers_accessories | 888,724.61 | 6.72% | ☐ |
| furniture_decor | 711,927.69 | 5.38% | ☐ |
| housewares | 615,628.69 | 4.66% | ☐ |
| cool_stuff | 610,204.10 | 4.62% | ☐ |
| auto | 578,966.65 | 4.38% | ☐ |
| toys | 471,286.48 | 3.56% | ☐ |

### 10.8 Top 10 states (page 2)
Both charts show these 10 states. The customers chart puts them in a slightly different order.

| State | Revenue (R$) | Customers | Match? |
|---|---|---|---|
| SP | 5,067,633.16 | 39,156 | ☐ |
| RJ | 1,759,651.13 | 11,917 | ☐ |
| MG | 1,552,481.83 | 11,001 | ☐ |
| RS | 728,897.47 | 5,168 | ☐ |
| PR | 666,063.51 | 4,769 | ☐ |
| SC | 507,012.13 | 3,449 | ☐ |
| BA | 493,584.14 | 3,158 | ☐ |
| DF | 296,498.41 | 2,019 | ☐ |
| GO | 282,836.70 | 1,895 | ☐ |
| ES | 268,643.45 | 1,928 | ☐ |

### 10.9 Late delivery % by state (page 3)
The first 10 bars.

| State | Orders With Delivery Date | Late Delivery % | Match? |
|---|---|---|---|
| AL | 397 | 21.41% | ☐ |
| MA | 717 | 17.43% | ☐ |
| SE | 335 | 15.22% | ☐ |
| PI | 476 | 13.87% | ☐ |
| CE | 1,279 | 13.76% | ☐ |
| BA | 3,256 | 12.16% | ☐ |
| RJ | 12,350 | 12.11% | ☐ |
| PA | 946 | 11.21% | ☐ |
| ES | 1,995 | 10.73% | ☐ |
| PB | 517 | 10.44% | ☐ |

### 10.10 Review score by delivery delay (page 3)

| Delivery group | Reviews | Average review score | Match? |
|---|---|---|---|
| 1. On time or early | 89,443 | 4.29 | ☐ |
| 2. 1-3 days late | 1,852 | 3.29 | ☐ |
| 3. 4-7 days late | 1,748 | 2.10 | ☐ |
| 4. 8+ days late | 2,781 | 1.70 | ☐ |

### 10.11 Lowest-rated categories (page 3)
The first 10 bars.

| Category | Reviews | Average review score | Match? |
|---|---|---|---|
| office_furniture | 1,244 | 3.64 | ☐ |
| fashion_male_clothing | 105 | 3.82 | ☐ |
| audio | 345 | 3.84 | ☐ |
| home_confort | 390 | 3.88 | ☐ |
| fixed_telephony | 209 | 3.97 | ☐ |
| construction_tools_safety | 158 | 3.97 | ☐ |
| home_construction | 481 | 3.99 | ☐ |
| bed_bath_table | 9,177 | 4.00 | ☐ |
| fashion_underwear_beach | 116 | 4.01 | ☐ |
| unknown | 1,382 | 4.01 | ☐ |

---

## 11. If a number is wrong

| What you see | Likely cause | Fix |
|---|---|---|
| Revenue card is 13,591,643.70 | The delivered filter is missing | Check the `Revenue` formula |
| Every bar shows the same number | A relationship is missing, or the wrong review measure is used | Check section 5.1; use the Category measures for categories |
| `MoM Growth %` is blank for every month | `dim_date` is not marked as a date table, or the chart uses `purchase_date` | Redo section 4.2; use `dim_date[Year Month]` on the axis |
| Trend charts show 2016 or September 2018 | The `Month Status` filter is missing | Filter it to **Complete** |
| Months are in a strange order | The chart is sorted by value | Sort by **Year Month**, ascending |
| Customers card is 96,478 | It counts `customer_id` | Use `customer_unique_id` |
| Power BI asks for a MySQL component | Connector/NET is missing | Redo section 2.1, then restart the PC |

**When everything matches:** save the file, and take a screenshot of each page for the `images` folder. Name them `sales_overview.png`, `products_customers.png` and `delivery_reviews.png`.

**Before sharing the `.pbix` file:** it contains a copy of the imported data, so do not commit it without deciding that first.
