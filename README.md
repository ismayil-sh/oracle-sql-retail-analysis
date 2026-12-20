# Caspian Lane Retail: Oracle SQL Sales Analysis

An Oracle SQL project on a 13-table retail database: about 40,000 orders, 66,000 order lines and 15,200 customers from January 2023 to December 2025. I designed the schema, loaded it with SQL\*Loader, checked data quality in SQL and answered 31 business questions with queries ranging from basic `GROUP BY` to window functions, `PIVOT` and hierarchical queries.

> **The data is synthetic.** *Caspian Lane* is a fictional electronics and home-goods retailer in Azerbaijan. Every row was created by [a seeded generator script](data/generator/generate_data.js). Names of people and companies are combined at random from lists of common names, and any resemblance to real people or businesses is coincidental.

**Tools:** Oracle Database 21c Express Edition, SQL\*Plus, SQL\*Loader, PowerShell (build runner), Node.js (data generator only).

---

## Contents

1. [Business problem](#1-business-problem)
2. [Objectives and business questions](#2-objectives-and-business-questions)
3. [Database design](#3-database-design)
4. [Dataset](#4-dataset)
5. [Data quality](#5-data-quality)
6. [Metric definitions and views](#6-metric-definitions-and-views)
7. [Analysis: queries and findings](#7-analysis-queries-and-findings)
8. [Recommendations](#8-recommendations)
9. [SQL techniques used](#9-sql-techniques-used)
10. [How to run it](#10-how-to-run-it)
11. [Limitations](#11-limitations)
12. [How this project was produced](#12-how-this-project-was-produced)
13. [How this project fits with the others](#13-how-this-project-fits-with-the-others)
14. [Repository structure](#14-repository-structure)

---

## 1. Business problem

Caspian Lane sells through 13 physical stores, a website, a mobile app (launched in June 2023) and a partner marketplace. Revenue is growing. Management is preparing the 2026 plan and needs to know:

- **what is behind the growth:** more customers, bigger baskets or new channels;
- **where profit is lost:** low-margin products, deep discounts and returns;
- **which customers matter most,** and which of them are slipping away;
- **which stores miss their targets, and why.** Is the store underperforming, or was the target unrealistic?

The data lives in an operational database (orders, order lines, payments, returns, staff and targets), so the analysis is done in SQL directly on that database.

## 2. Objectives and business questions

| # | Area | Business question | Query file |
|---|---|---|---|
| Q01–Q04 | Sales trends | How fast is revenue growing, and from customers, AOV or channels? How strong is seasonality? Which channels cancel most? | [01_sales_trends.sql](sql/05_analysis/01_sales_trends.sql) |
| Q05–Q12 | Products | Which products and categories drive revenue and profit? Which have a margin below 10%? What is declining? How did the new smartphone replace the old one? Do phone buyers add accessories? How do discounts hit margin? | [02_product_performance.sql](sql/05_analysis/02_product_performance.sql) |
| Q13–Q20 | Customers | Who buys (segment, age)? How many come back? How concentrated is revenue? How well are new customers retained? How long until a second purchase? Who is at risk (RFM)? How many registered customers never bought? | [03_customer_analysis.sql](sql/05_analysis/03_customer_analysis.sql) |
| Q21–Q24 | Stores and regions | Which regions grow? Which stores hit their targets? Did the new Khirdalan store take sales from Sumgait? How fast is each region moving online? | [04_store_region_performance.sql](sql/05_analysis/04_store_region_performance.sql) |
| Q25–Q28 | Staff | How do sales associates compare within their store? Who discounts much more than their colleagues? What does the reporting structure look like? Where is staff turnover high? | [05_employee_performance.sql](sql/05_analysis/05_employee_performance.sql) |
| Q29–Q31 | Returns and payments | What is returned, through which channel, and why? How do customers pay for large purchases? | [06_returns_payments.sql](sql/05_analysis/06_returns_payments.sql) |

The output of every query is saved, exactly as Oracle returned it, in [`results/`](results/).

## 3. Database design

```mermaid
erDiagram
    REGIONS        ||--o{ CITIES          : contains
    CITIES         ||--o{ STORES          : "hosts (physical only)"
    CITIES         ||--o{ CUSTOMERS       : "home city of"
    CATEGORIES     ||--o{ SUBCATEGORIES   : groups
    SUBCATEGORIES  ||--o{ PRODUCTS        : groups
    STORES         ||--o{ EMPLOYEES       : employs
    EMPLOYEES      |o--o{ EMPLOYEES       : manages
    STORES         ||--o{ SALES_TARGETS   : "has monthly"
    CUSTOMERS      ||--o{ ORDERS          : places
    STORES         ||--o{ ORDERS          : receives
    EMPLOYEES      |o--o{ ORDERS          : "serves (in-store)"
    ORDERS         ||--|{ ORDER_ITEMS     : contains
    PRODUCTS       ||--o{ ORDER_ITEMS     : "sold as"
    ORDERS         ||--o{ PAYMENTS        : "paid by"
    ORDER_ITEMS    ||--o{ PRODUCT_RETURNS : "returned as"

    ORDERS {
        NUMBER order_id PK
        NUMBER customer_id FK
        NUMBER store_id FK
        NUMBER employee_id FK "NULL for online"
        DATE order_date
        VARCHAR2 order_status "COMPLETED / CANCELLED"
    }
    ORDER_ITEMS {
        NUMBER order_item_id PK
        NUMBER order_id FK
        NUMBER line_number "UNIQUE with order_id"
        NUMBER product_id FK
        NUMBER quantity
        NUMBER unit_price "price at time of sale"
        NUMBER discount_pct "0 to 0.5"
        NUMBER unit_cost "cost at time of sale"
    }
    CUSTOMERS {
        NUMBER customer_id PK
        VARCHAR2 customer_segment "Retail / Business"
        VARCHAR2 company_name "Business only"
        CHAR gender "optional"
        DATE birth_date "optional"
        NUMBER city_id FK
        DATE signup_date
    }
    PRODUCTS {
        NUMBER product_id PK
        VARCHAR2 sku UK
        NUMBER subcategory_id FK
        NUMBER list_price
        NUMBER unit_cost
        DATE launch_date
        DATE discontinued_date
    }
    STORES {
        NUMBER store_id PK
        VARCHAR2 store_type "PHYSICAL / ONLINE"
        VARCHAR2 sales_channel
        NUMBER city_id FK "NULL for online"
        DATE open_date
    }
    EMPLOYEES {
        NUMBER employee_id PK
        VARCHAR2 job_title
        NUMBER store_id FK
        NUMBER manager_id FK "self-reference"
        DATE hire_date
        DATE termination_date
    }
    PAYMENTS {
        NUMBER payment_id PK
        NUMBER order_id FK
        VARCHAR2 payment_method
        NUMBER amount
        NUMBER installment_months "Installment Card only"
    }
    PRODUCT_RETURNS {
        NUMBER return_id PK
        NUMBER order_item_id FK
        DATE return_date
        NUMBER quantity_returned
        VARCHAR2 return_reason
        NUMBER refund_amount
    }
    SALES_TARGETS {
        NUMBER store_id PK, FK
        DATE target_month PK "1st of month"
        NUMBER revenue_target
    }
```

*Columns are shown for the main tables only. The full definitions, with every constraint, are in [01_create_tables.sql](sql/01_schema/01_create_tables.sql).*

**Design decisions**

- **Normalised to third normal form.** For example, a product holds a subcategory, which holds a category, so a category name is stored only once.
- **Price, discount and cost are copied onto each order line** at the moment of sale. Later price changes never rewrite past revenue or margin.
- **Rules about a single row are enforced by the database** with `CHECK` constraints. For example:
  - a physical store must have a city and an online store must not;
  - instalment months are allowed only for an *Installment Card* payment;
  - a Business customer must have a company name;
  - discount must be between 0 and 50%;
  - a target month must be the first day of a month.
- **Rules that span several tables** (for example, "a payment total equals the order total") cannot be `CHECK` constraints in Oracle, so they are tested in [the data-quality script](sql/03_data_quality/01_data_quality_checks.sql).
- **Composite keys:** `sales_targets` uses `(store_id, target_month)` as its primary key, and `order_items` has a `UNIQUE (order_id, line_number)` constraint.
- **Self-reference:** `employees.manager_id` points to another employee, which gives a reporting hierarchy (used in Q27).
- **Indexes on every foreign key** used in joins ([02_create_indexes.sql](sql/01_schema/02_create_indexes.sql)).
- **Documentation stored in the database:** `COMMENT ON TABLE/COLUMN` puts the key definitions in Oracle's data dictionary.

## 4. Dataset

| Table | Rows | Description |
|---|---:|---|
| regions / cities | 9 / 12 | Economic regions of Azerbaijan and the cities the company serves |
| categories / subcategories / products | 5 / 14 / 48 | Electronics, Home Appliances, Furniture, Office Supplies, Sports & Outdoors. Includes product launches and discontinuations. |
| stores | 16 | 13 physical stores (2 opened during the period), plus Website, Mobile App and Marketplace |
| employees | 153 | Head of Retail, store managers and sales associates, with hires and leavers |
| customers | 15,200 | 95% Retail and 5% Business customers. Some never bought anything. |
| orders | 39,734 | 2023–2025, completed and cancelled |
| order_items | 66,436 | Order lines |
| payments | 39,524 | Includes split payments (e.g. gift card + card) and instalments |
| product_returns | 2,591 | Item-level returns, including partial returns |
| sales_targets | 373 | Monthly revenue target per store, 2024–2025 |

Patterns built into the generator for the analysis to find include:
- seasonality (Novruz in March, Black Friday and New Year in Nov–Dec);
- growth of the mobile app;
- a store opening that takes sales from a nearby store;
- a product generation change;
- regional differences;
- discount-driven margin loss;
- differences in return reasons between categories.

The generator is deterministic (fixed seed): running `node data/generator/generate_data.js` recreates exactly the same CSV files.

## 5. Data quality

[`01_data_quality_checks.sql`](sql/03_data_quality/01_data_quality_checks.sql) runs after every load. Its full output is in [`results/data_quality_checks.txt`](results/data_quality_checks.txt). It has three parts:

1. **Row counts** per table. These match the CSV files; SQL\*Loader runs with `ERRORS=0`, so a single rejected row stops the build.
2. **14 cross-table business rules.** Each is a query that counts violating rows, and all 14 return 0 (PASS). Examples:
   - every completed order is fully paid and no cancelled order has a payment;
   - the sales associate on an order worked at that store on that date;
   - products are sold only between their launch and discontinuation dates;
   - returns come only from completed orders, within 30 days, and never exceed the quantity sold;
   - every refund equals returned quantity × net unit price;
   - every store has a target for each month it was open.
3. **NULL profile.** Missing values are expected and explained, not errors:

| Column | NULL % | Why |
|---|---:|---|
| customers.gender | 7.3% | Not collected for Business customers; some retail customers did not provide it |
| customers.birth_date | 9.6% | Same; shown as age band "Unknown" in the analysis |
| orders.employee_id | 43.9% | Online orders have no sales associate |
| payments.installment_months | 84.5% | Only instalment payments have a term |

## 6. Metric definitions and views

Every query uses the same definitions. My Power BI project uses exactly these. My Excel project uses them too, except for returns, because its data records them differently (see [section 13](#13-how-this-project-fits-with-the-others)):

| Metric | Definition |
|---|---|
| Net revenue | quantity × unit price × (1 − discount), **completed orders only** |
| Gross profit | net revenue − quantity × unit cost |
| Gross margin % | Σ gross profit ÷ Σ net revenue (a ratio of totals, not an average of line margins) |
| Average order value (AOV) | net revenue ÷ number of completed orders |
| Average discount % | Σ discount amount ÷ Σ gross sales (weighted by value) |
| Return rate | Σ refunds ÷ Σ net revenue (a share of value). Returns are recorded per item; the sale stays in net revenue and refunds are reported separately. |
| Cancellation rate | cancelled orders ÷ all orders |

To keep these definitions in one place, three views are created in [`sql/04_views`](sql/04_views/01_reporting_views.sql):

- **`v_sales_lines`:** one row per order line, joined to the customer, region, store, product and category. It carries the revenue, cost, profit and refund columns. Most analysis queries start here.
- **`v_store_month_performance`:** monthly targets `LEFT JOIN`ed to actual revenue, so a month with no sales still appears, with 0 revenue.
- **`v_customer_summary`:** one row per registered customer, including those who never bought. It holds first and last order date, number of orders, lifetime revenue, days since the last order and age band.

A second file, [`02_power_bi_views.sql`](sql/04_views/02_power_bi_views.sql), creates six `pbi_` views (three fact tables, three dimensions) for my Power BI project. They use the same definitions, and the report's figures were checked against these queries.

## 7. Analysis: queries and findings

Each SQL file starts with a comment block explaining the business question. Each query also has a short note on the technique it uses and why. Below are the headline results; the full tables are in [`results/`](results/).

### 7.1 Sales trends ([results](results/01_sales_trends.md))

| Year | Net revenue (AZN) | Growth | Gross margin | Orders | Active customers | AOV (AZN) |
|---|---:|---:|---:|---:|---:|---:|
| 2023 | 7,798,185 | – | 22.6% | 11,898 | 4,959 | 655 |
| 2024 | 8,689,508 | +11.4% | 23.3% | 12,872 | 5,431 | 675 |
| 2025 | 10,146,429 | +16.8% | 22.7% | 13,718 | 5,931 | 740 |

- **Growth comes from both more customers and larger baskets.** From 2023 to 2025, active customers rose by 19.6% and AOV by 12.9%. Margin stayed flat, at 22.6–23.3%.
- **Seasonality is strong (Q02).**
  - November and December brought 25% of 2025 revenue.
  - March, the Novruz holiday month, was 89% above February.
  - January is always the weakest month after the December peak (about −50% month over month).
- **The mobile app is the growth engine (Q03).** Its share of revenue rose from 2.9% in 2023 to 17.1% in 2025 (+72.9% in 2025 alone). The website grew 20.1%. The marketplace was the only channel to shrink (−6.4%).
- **Online channels cancel more (Q04).** Marketplace cancels 5.0% of orders and the website 4.5%, against 2.2% in stores.

### 7.2 Products ([results](results/02_product_performance.md))

- **Electronics brings revenue but not profit (Q06).** It is 39% of 2025 revenue but only 21.8% of gross profit, at a 12.7% margin. Furniture is 22.8% of revenue and 33.6% of profit, at a 33.4% margin.
- **The four best-selling products all earn less than 9% margin (Q05, Q07).** They are two laptops and two Nova X2 phones. Eight products, all in Electronics, are below a 10% margin.
- **Declining products (Q09):**
  - Smart TV 55" units fell 39% and Tablet Tab 11 units fell 25% in 2025.
  - Both are low-margin products, so this is a range decision, not only a sales problem.
  - The comparison counts units and only includes products on sale for both full years.
- **The phone generation change went smoothly (Q10).** Nova X2 overtook Nova X within one quarter of launch. The family sold 372 units in Q4 2025 against 306 in Q4 2024.
- **About 4 in 10 smartphone orders include an accessory (Q11).** The website has the lowest attach rate, at 39.2%.
- **Deep discounts destroy margin (Q12).**

  | Discount | 0% | 10% | 20% | 25% | 30% |
  |---|---:|---:|---:|---:|---:|
  | Gross margin | 28.7% | 20.4% | 8.8% | 3.1% | −4.3% |

  Lines with a discount of 20% or more made 9.8% of three-year revenue at margins of 9% and below. At 30%, the company loses money on every sale.

### 7.3 Customers ([results](results/03_customer_analysis.md))

- **Business customers are few but valuable (Q13).** In 2025, 390 Business customers (6.6% of buyers) generated 15.5% of revenue, about 4,000 AZN each, roughly 2.6× a retail customer. Retail customers aged 25–44 alone bring 49% of all revenue.
- **Repeat customers carry the business (Q14).** Customers with 6 or more orders are 19.3% of buyers but 54.8% of revenue. One-time buyers are 37.3% of buyers and 10.1% of revenue.
- **Revenue is concentrated (Q16).** The top 10% of buyers generate 41.2% of revenue, and the top 30% generate 73%. The single largest customer, though, is only 0.19% of revenue (Q15), so there is no dependence on one account.
- **Retention (Q17).**
  - 49.4% of customers acquired in 2023 bought again in 2024, and 32.8% were still buying in 2025.
  - The 2024 cohort repeated at a similar 47.6%.
- **Time to second purchase (Q18).** The median gap is 60 days for Business customers and 89 days for Retail. Half of retail repeat buyers return within about 3 months, so a 90-day reminder is the natural point for a follow-up offer.
- **RFM segmentation (Q19).**
  - **"At risk (valuable)":** 1,547 frequent or high-spending customers with no purchase for 436 days on average. They account for 18.8% of lifetime revenue (5.0M AZN) and are the clearest win-back target.
  - **"Champions":** 1,760 customers generate 36.9%.
- **Registered but never bought (Q20).** 13–16% of each year's sign-ups never placed an order.

### 7.4 Stores and regions ([results](results/04_store_region_performance.md))

- **Every region grew in 2025 (Q21).** Lankaran-Astara grew fastest (+29.8%). Baku is the largest region at 4.54M AZN (+13.8%).
- **Target attainment in 2025 (Q22) shows that targets also need review:**
  - **Mobile App, 154%:** above target in every month. Its targets were built on its short first year and badly underestimated growth.
  - **Baku Yasamal fell from 103.5% to 79.2%.** It also has the highest staff turnover in the company (Q28: 8 leavers in three years, with 5 staff at the end of 2025). This is a link worth investigating, though it does not prove cause.
  - **Marketplace, 83.6%:** below target and shrinking, with the highest cancellation and return rates.
  - **Guba store, 86.7%.** Yet revenue from customers living in the Guba-Khachmaz region rose 11.7%, and half of their spending is now online (Q24). Demand there is moving online, not disappearing.
- **The new Khirdalan store took sales from Sumgait (Q23).**

  | Sumgait Center store | 2023 | 2025 |
  |---|---:|---:|
  | Revenue from Khirdalan residents | 180,365 | 38,244 |
  | Revenue from all other customers | 461,847 | 496,259 |
  | Store total | 642,210 | 534,502 |

  The Sumgait store's decline is entirely explained by Khirdalan residents moving to their own new store (opened April 2024). Sales to everyone else grew 7.5%. Sumgait's 87.8% attainment is therefore partly a target problem, and Khirdalan reached 97.7% in its first full year.
- **Online share rose in almost every region (Q24).** Shirvan-Salyan went the other way (60.5% → 45.4%) after a physical store opened in Shirvan in September 2024. Customers there had shopped online because no store was nearby.

### 7.5 Staff ([results](results/05_employee_performance.md))

- **Revenue per associate (Q25)** differs widely within the same store. For example, at Baku 28 Mall the top associate sold 3.3× as much as the lowest-ranked one. Average order value and discount rate are shown next to revenue, so a high seller who relies on discounts is easy to spot.
- **Discount discipline (Q26).** Nine associates give discounts more than 30% above their store's average. The most extreme gives a 14.0% average discount against a store average of 7.6%, and earns a 16.9% margin.
- **Org chart (Q27)** comes from a hierarchical query: Head of Retail → 13 store managers → associates.

### 7.6 Returns and payments ([results](results/06_returns_payments.md))

- **Furniture has the highest return rate (Q29):** 7.8% of revenue refunded, rising to 14.3% through the marketplace. The marketplace has the highest return rate in every category.
- **Return reasons point to different fixes (Q30).**
  - Furniture: the most common reason is *damaged in delivery* (289 of 676 returns), followed by *not as described*. That is a logistics and product-content problem.
  - Electronics: mostly *defective* (39%) and *changed mind*.
- **Instalments make big purchases possible (Q31).**
  - Above 700 AZN, about 36% of orders are paid with an instalment card, against under 4% below 700 AZN.
  - Above 1,500 AZN, the average term is 9.7 months.
  - Cash is still used for 29% of orders under 700 AZN.

## 8. Recommendations

| # | Recommendation | Based on |
|---|---|---|
| 1 | **Cap discounts at 20%.** Make anything above 20% need manager approval, and review the associates in Q26 with their store managers. Lines at 25–30% discount earn 3% margin or less. | Q12, Q26 |
| 2 | **Improve Electronics margin rather than chase its volume.** Bundle accessories with laptops and phones (attach rate is about 40%, lowest on the website). Review Smart TV and Tablet in the range plan. | Q05–Q07, Q09, Q11 |
| 3 | **Win back the "At risk (valuable)" segment.** 1,547 customers worth 18.8% of lifetime revenue: a targeted offer, plus a reminder about 90 days after the first purchase. | Q18, Q19 |
| 4 | **Rebuild targets for 2026.** Base them on each store's catchment: lower Sumgait to reflect Khirdalan, raise the Mobile App to reflect its real growth, and plan Guba together with online sales from the same region. | Q22–Q24 |
| 5 | **Fix the marketplace or reduce reliance on it.** It shrinks, cancels the most and has the highest return rates (14% for furniture). Start with delivery packaging and product descriptions. | Q03, Q04, Q29, Q30 |
| 6 | **Look into staffing at Baku Yasamal.** High turnover alongside a sharp drop in target attainment. | Q22, Q28 |
| 7 | **Promote instalments on large baskets online,** where they matter most for orders above 700 AZN. | Q31 |

## 9. SQL techniques used

| Technique | Where |
|---|---|
| `SELECT`, `WHERE`, `ORDER BY`, `DISTINCT`, aliases | throughout |
| `GROUP BY`, `HAVING`, aggregates (`SUM`, `COUNT`, `COUNT(DISTINCT)`, `AVG`, `MIN`, `MAX`, `MEDIAN`) | Q01, Q07, Q18, Q25 |
| `CASE` expressions, conditional aggregation | Q04, Q09, Q14, Q21, Q22, Q29, Q31 |
| `INNER JOIN` across 5+ tables, `LEFT JOIN` | Q21, Q23, views |
| Anti-join (`LEFT JOIN … IS NULL`) | Q20 |
| Subqueries, correlated subqueries, `EXISTS` | Q05, Q11, Q26, Q27 |
| Common table expressions (`WITH`) | Q01, Q02, Q09, Q16–Q19 |
| `ROW_NUMBER`, `RANK`, `DENSE_RANK`, `NTILE` | Q05, Q08, Q15, Q16, Q19, Q22, Q25, Q31 |
| `LAG`, `LEAD` | Q01, Q02, Q18 |
| Running totals (`SUM() OVER (PARTITION BY … ORDER BY …)`), `RATIO_TO_REPORT` | Q02, Q03, Q16 |
| `PIVOT` | Q03, Q30 |
| Hierarchical query (`START WITH … CONNECT BY PRIOR`, `LEVEL`, `ORDER SIBLINGS BY`) | Q27 |
| Date functions (`EXTRACT`, `TRUNC(date,'MM')`, `TO_CHAR`, `MONTHS_BETWEEN`, date arithmetic) | Q02, Q10, Q18, Q23, views |
| NULL handling (`NVL`, `IS NULL` / `IS NOT NULL`, NULL instead of a misleading 0) | Q15, Q17, Q20, Q28, views |
| `FETCH FIRST n ROWS ONLY` | Q09, Q15 |
| Views | [sql/04_views](sql/04_views/01_reporting_views.sql) |
| DDL: `PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, `CHECK`, composite and self-referencing keys, indexes, `COMMENT ON` | [sql/01_schema](sql/01_schema/01_create_tables.sql) |
| Bulk loading with SQL\*Loader control files | [sql/02_load](sql/02_load/) |

## 10. How to run it

**You need:**
- Oracle Database with `sqlplus` and `sqlldr` on the PATH. The project was built and tested on the free [Oracle Database 21c Express Edition](https://www.oracle.com/database/technologies/appdev/xe.html);
- Windows PowerShell for the build runner. On other systems, run the SQL files in the order below with SQL\*Plus.

1. **Create the database user** (once, as an administrator). The script asks for a password for the new `CASPIAN` user; choose your own.
   ```powershell
   sqlplus / as sysdba "@sql/00_setup/01_create_schema_user.sql"
   ```
   The script switches to the `XEPDB1` pluggable database. Change that line if your PDB has another name.

2. **Build everything.** The runner drops and recreates the tables, loads the CSVs, runs the data-quality checks, creates the views and runs all analysis queries into `results/`. It asks for the `CASPIAN` password. It takes about two minutes.
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\run_all.ps1
   ```
   Options:
   - `-Service //host:port/service` for another database;
   - `-AnalysisOnly` to re-run only the views and queries.

3. **Or explore interactively.** Connect as `CASPIAN` in SQL Developer or SQL\*Plus and run any file from `sql/05_analysis`.

Optional: regenerate the data with `node data/generator/generate_data.js` (needs Node.js). The output is identical to the CSVs in `data/`.

## 11. Limitations

- **Synthetic data:** the patterns are realistic and internally consistent, but they describe no real company, so the findings show the method, not facts about the Azerbaijani market.
- **Gross profit** ignores delivery costs, marketplace commission, staff and rent, so channel profitability is overstated for online channels.
- **The analysis date is fixed at 31 Dec 2025.** Recency and "never bought" figures are measured against that date; customers who signed up late in 2025 have had little time to buy.
- **Q28 correlations are not causes.** Turnover and target attainment move together at one store, but the data cannot prove one causes the other.
- This is a separate, larger dataset for the same fictional company as my Excel project, so the figures in the two projects are not meant to match (see [section 13](#13-how-this-project-fits-with-the-others)).

## 12. How this project was produced

AI assistance (Claude) was used to write the data generator, the database scripts and the build runner. I chose the business questions, the KPI definitions and the analysis scope. Every script was run on a local Oracle Database 21c XE installation. The tables in `results/` and the figures in this README are the actual output of those runs, regenerated after every change. The data-quality checks in section 5 are the main safeguard that the data and the queries agree.

## 13. How this project fits with the others

This is one of three projects about the same fictional retailer, Caspian Lane. Each uses a different tool for a different job, so they are meant to be read together, not compared number by number.

| Project | Data | What it shows |
|---|---|---|
| [Excel sales analysis](https://github.com/ismayil-sh/excel-sales-analysis) | a messy export of 10,150 order lines, 2024–2025 | cleaning data with Power Query and formulas, PivotTables, an Excel dashboard |
| [Oracle SQL retail analysis](https://github.com/ismayil-sh/oracle-sql-retail-analysis) **(this project)** | a 13-table operational database, 2023–2025 (about 40,000 orders) | database design, data-quality checks in SQL, 31 business questions answered with queries |
| [Power BI retail performance](https://github.com/ismayil-sh/power-bi-retail-performance) | the same Oracle database, through reporting views | a star-schema model, DAX measures, an interactive report with store targets |

The Excel dataset was generated separately from the database and is smaller, so its totals differ from the other two. The SQL and Power BI projects use the same database, and the Power BI figures were checked against SQL value by value.

**Shared definitions.** All three projects calculate net revenue, gross profit, gross margin, average order value and average discount in the same way, and the Excel and SQL projects also define cancellation rate the same way (cancelled orders ÷ all orders). Returns are the one difference, because the two data sources record them differently:

| | Excel | SQL and Power BI |
|---|---|---|
| What the data records | the whole order gets the status "Returned" | the returned items, with the refund amount |
| Effect on net revenue | returned orders are left out | the sale stays in revenue; refunds are reported separately |
| Return rate | returned orders ÷ all orders | refunds ÷ net revenue |

## 14. Repository structure

```
oracle-sql-retail-analysis/
├── README.md
├── run_all.ps1                       build runner (schema → load → checks → views → analysis)
├── data/
│   ├── *.csv                         13 synthetic tables (UTF-8, header row)
│   └── generator/generate_data.js    seeded generator (Node.js)
├── sql/
│   ├── 00_setup/                     create the CASPIAN user (run once as DBA)
│   ├── 01_schema/                    drop, create tables with constraints, indexes
│   ├── 02_load/                      SQL*Loader control files (one per table)
│   ├── 03_data_quality/              row counts, 14 business-rule checks, NULL profile
│   ├── 04_views/                     reporting views with shared metric definitions
│   └── 05_analysis/                  31 business questions in 6 files
└── results/                          query output as Markdown tables + data-quality report
```

---

*Ismayil Mammadli · Junior Data Analyst candidate, MBA Business Analytics (UNEC)*
