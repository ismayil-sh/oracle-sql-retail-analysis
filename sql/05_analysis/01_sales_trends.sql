-- =====================================================================
-- 01_sales_trends.sql - How is the business performing over time?
-- Source: v_sales_lines (one row per order line, see sql/04_views).
-- Revenue KPIs count COMPLETED orders only.
-- =====================================================================
SET DEFINE OFF
SET MARKUP CSV ON QUOTE ON
SET PAGESIZE 50000 FEEDBACK OFF

PROMPT ### Q01 | Headline KPIs by year, with year-over-year growth
-- Technique: GROUP BY + aggregates in a CTE, then LAG() to compare each year
-- with the previous one. COUNT(DISTINCT ...) because one order has several lines.
WITH yearly AS (
    SELECT order_year,
           SUM(net_revenue)                       AS net_revenue,
           SUM(gross_profit)                      AS gross_profit,
           SUM(discount_amount)                   AS discount_amount,
           SUM(gross_sales)                       AS gross_sales,
           COUNT(DISTINCT order_id)               AS orders,
           COUNT(DISTINCT customer_id)            AS active_customers
    FROM   v_sales_lines
    WHERE  order_status = 'COMPLETED'
    GROUP  BY order_year
)
SELECT order_year,
       ROUND(net_revenue)                                                   AS net_revenue_azn,
       ROUND(100 * (net_revenue / LAG(net_revenue) OVER (ORDER BY order_year) - 1), 1) AS revenue_growth_pct,
       ROUND(gross_profit)                                                  AS gross_profit_azn,
       ROUND(100 * gross_profit / net_revenue, 1)                           AS gross_margin_pct,
       orders,
       active_customers,
       ROUND(net_revenue / orders, 2)                                       AS avg_order_value_azn,
       ROUND(100 * discount_amount / gross_sales, 1)                        AS avg_discount_pct
FROM   yearly
ORDER  BY order_year;

PROMPT ### Q02 | Monthly revenue: month-over-month, year-over-year and year-to-date
-- Technique: window functions on a monthly CTE.
--   LAG(x)      = previous month,   LAG(x, 12) = same month last year
--   SUM() OVER (PARTITION BY year ORDER BY month) = running total that restarts every January
-- LAG(x, 12) is safe here because every month from Jan 2023 to Dec 2025 has sales.
WITH monthly AS (
    SELECT order_month, SUM(net_revenue) AS revenue
    FROM   v_sales_lines
    WHERE  order_status = 'COMPLETED'
    GROUP  BY order_month
)
SELECT TO_CHAR(order_month, 'YYYY-MM')                                               AS month,
       ROUND(revenue)                                                                AS net_revenue_azn,
       ROUND(100 * (revenue / LAG(revenue) OVER (ORDER BY order_month) - 1), 1)      AS mom_growth_pct,
       ROUND(100 * (revenue / LAG(revenue, 12) OVER (ORDER BY order_month) - 1), 1)  AS yoy_growth_pct,
       ROUND(SUM(revenue) OVER (PARTITION BY EXTRACT(YEAR FROM order_month)
                                ORDER BY order_month))                               AS ytd_revenue_azn
FROM   monthly
ORDER  BY order_month;

PROMPT ### Q03 | Revenue by sales channel and year (PIVOT)
-- Technique: Oracle PIVOT turns the years into columns; the outer query adds growth
-- and the 2025 channel share (RATIO_TO_REPORT = value / total of all rows).
SELECT sales_channel,
       ROUND(rev_2023)                                             AS rev_2023_azn,
       ROUND(rev_2024)                                             AS rev_2024_azn,
       ROUND(rev_2025)                                             AS rev_2025_azn,
       ROUND(100 * (rev_2025 / rev_2024 - 1), 1)                   AS growth_2025_pct,
       ROUND(100 * RATIO_TO_REPORT(rev_2025) OVER (), 1)           AS share_2025_pct
FROM  (SELECT sales_channel, order_year, net_revenue
       FROM   v_sales_lines
       WHERE  order_status = 'COMPLETED')
PIVOT (SUM(net_revenue) FOR order_year IN (2023 AS rev_2023, 2024 AS rev_2024, 2025 AS rev_2025))
ORDER  BY rev_2025 DESC;

PROMPT ### Q04 | Cancellation rate by sales channel (2023-2025)
-- Technique: joins on the base tables + conditional aggregation (SUM/AVG of a CASE).
-- AVG(CASE ... 1 ELSE 0) is a quick way to get a rate.
SELECT s.sales_channel,
       COUNT(*)                                                             AS orders,
       SUM(CASE WHEN o.order_status = 'CANCELLED' THEN 1 ELSE 0 END)        AS cancelled_orders,
       ROUND(100 * AVG(CASE WHEN o.order_status = 'CANCELLED' THEN 1 ELSE 0 END), 1) AS cancellation_rate_pct
FROM   orders o
JOIN   stores s ON s.store_id = o.store_id
GROUP  BY s.sales_channel
ORDER  BY cancellation_rate_pct DESC;
