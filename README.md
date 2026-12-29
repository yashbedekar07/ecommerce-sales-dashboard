# E-Commerce Sales Dashboard

An end-to-end analysis of 99,441 orders from Olist, a Brazilian e-commerce marketplace: cleaned in Python, analysed in MySQL and presented in a 3-page Power BI dashboard.

![Sales Overview page: revenue, orders, average order value and monthly trends](images/sales_overview.png)

## Goal

Answer three business questions:

1. **Sales:** how much is sold, and is it growing?
2. **Products and customers:** what sells, who buys, and do they come back?
3. **Delivery and reviews:** do orders arrive on time, and does it matter to customers?

## Key insights

All figures cover delivered orders. Revenue is the item price without freight, in Brazilian reais (R$).

| Finding | Evidence |
|---|---|
| **Sales grew strongly, then levelled off.** | January to August 2018 brought in 141% more revenue than the same months of 2017. Within 2018, monthly revenue stayed between R$826,437 and R$977,545. |
| **November 2017 was the best month.** | Revenue reached R$987,765, up 52.37% on October. That month, 12.40% of orders arrived late, against 4.18% in October. |
| **Customers rarely come back.** | Only 3.00% (2,801 of 93,358) bought more than once. |
| **Late orders get much lower scores.** | On-time orders average 4.29 stars and late ones 2.27. Orders 8 or more days late average 1.70. |
| **Rio de Janeiro has a delivery problem.** | 12.11% of its orders arrive late, against 4.49% in São Paulo. It has 12.8% of deliveries but 22.9% of all late orders. |
| **Sales are concentrated.** | São Paulo state brings in 38.3% of revenue. The top 5 categories bring in 39.8%. |

**Overall:** R$13,221,498.11 revenue, 96,478 orders, R$137.04 average order value, 6.77% late, 4.16 average review score.

## Recommendations

These are suggestions based on the patterns above. Each one should be tested before a full rollout.

1. **Fix delivery in Rio de Janeiro first.** Alagoas has a higher late rate (21.41%), but only 397 deliveries. Rio has 12,350, so an improvement there helps far more customers.
2. **Find out why deliveries slip in some months.** November 2017 was a sales peak, but the worst months were February and March 2018 (14.13% and 18.96% late), so volume alone doesn't explain it. Check couriers and estimated dates for those months, and plan extra capacity before November.
3. **Contact customers before a late order arrives.** Test whether an early message or a voucher improves review scores.
4. **Test a second-purchase offer.** With 3.00% repeat customers, even a small improvement would be easy to measure.
5. **Investigate office furniture.** It has the lowest score (3.64) of all categories with 100 or more reviews.

## Dashboard

The pictures use German number style: `13.221.498,11` is the same as 13,221,498.11.

### Products and Customers
![Products and Customers page: top categories, top states and repeat customers](images/products_and_customers.png)

### Delivery and Reviews
![Delivery and Reviews page: late deliveries and review scores](images/delivery_and_reviews.png)

## Tools

| Tool | Used for |
|---|---|
| Python (pandas) | Exploring and cleaning the 9 CSV files |
| MySQL 8.4 | Storing the data with keys, then analysing it with joins, CTEs and window functions |
| Power BI | Star schema, date table, 16 DAX measures and 3 report pages |

## Data

[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) on Kaggle: 9 CSV files with orders from September 2016 to October 2018. The data is not stored in this repository. See the Kaggle page for its licence.

## How it works

```mermaid
flowchart LR
    A[9 raw CSV files] --> B[Python cleaning]
    B --> C[MySQL tables]
    C --> D[SQL analysis]
    C --> E[Star schema views]
    E --> F[Power BI dashboard]
    D -. checks the numbers .-> F
```

The Power BI model has two fact tables, because one order can contain several items:

- **`fact_items`**, one row per item, for revenue and products.
- **`fact_orders`**, one row per order, for delivery and reviews.

They share the date and customer tables. `fact_items` also links to products and sellers.

### Decisions that affect the numbers

- **Customers** are counted with `customer_unique_id`, because `customer_id` is new for every order.
- **Revenue is never joined to payments.** An order can have several payments, which would count its items more than once.
- **Late** means delivered on a later date than estimated. The time of day is ignored.
- **Incomplete months** (September to December 2016, September and October 2018) are left out of the trend charts.
- **Several reviews for one order:** only the latest is kept.

## How to run it

You need Python 3, MySQL 8.4, Power BI Desktop and [MySQL Connector/NET](https://dev.mysql.com/downloads/connector/net/). The commands are for Windows PowerShell.

1. **Get the project and the Python packages:**
   ```powershell
   git clone https://github.com/yashbedekar07/ecommerce-sales-dashboard.git
   cd ecommerce-sales-dashboard
   python -m pip install pandas notebook mysql-connector-python python-dotenv
   ```
2. **Get the data:** download it from Kaggle and unzip the 9 CSV files into `data/raw`.
3. **Clean it:** open `notebooks/01_cleaning.ipynb` and run all cells. The results are saved in `data/clean`.
4. **Add your MySQL login:** copy `.env.example` to `.env` and fill in your password. Git ignores this file.
5. **Load MySQL.** This rebuilds the `olist` database and checks the row counts:
   ```powershell
   python sql/load_data.py
   ```
6. **Create the views:** open the MySQL command line client in the project folder and run:
   ```sql
   USE olist;
   SOURCE sql/03_star_schema.sql;
   ```
7. **Open the dashboard:** open `powerbi/ecommerce_dashboard.pbip`, click **Refresh** and sign in with your MySQL login (**Database** tab).

## Project files

| File | What it does |
|---|---|
| [notebooks/00_explore.py](notebooks/00_explore.py) | Reports rows, types, blanks, duplicates and table links |
| [notebooks/01_cleaning.ipynb](notebooks/01_cleaning.ipynb) | Cleans the data and explains each decision |
| [sql/01_schema.sql](sql/01_schema.sql) | Creates the tables with primary and foreign keys |
| [sql/load_data.py](sql/load_data.py) | Loads the clean data and checks row counts |
| [sql/02_analysis.sql](sql/02_analysis.sql) | 2 data checks and 9 commented business queries |
| [sql/03_star_schema.sql](sql/03_star_schema.sql) | Creates the 5 views that Power BI uses |
| [sql/04_dashboard_checks.sql](sql/04_dashboard_checks.sql) | Produces the numbers to check the dashboard against |
| [powerbi/build_guide.md](powerbi/build_guide.md) | Explains the model, every measure and the page layouts |
| `powerbi/ecommerce_dashboard.pbip` | The Power BI dashboard |

## Limitations

- The data ends in 2018 and covers one marketplace, so it doesn't describe e-commerce today.
- Late delivery and low scores go together, but this doesn't prove that lateness is the only cause.
- The data has no costs, so it shows revenue and not profit.
- Repeat customers may be undercounted, because the data covers only about two years.

## Licence

The code is under the [MIT License](LICENSE). The data belongs to its owners and has its own licence.
