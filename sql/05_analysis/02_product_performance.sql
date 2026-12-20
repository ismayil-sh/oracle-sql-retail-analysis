-- =====================================================================
-- 02_product_performance.sql - Which products and categories make money,
-- and which are losing ground?
-- =====================================================================
SET DEFINE OFF
SET MARKUP CSV ON QUOTE ON
SET PAGESIZE 50000 FEEDBACK OFF

PROMPT ### Q05 | Top 10 products by net revenue in 2025
-- Technique: RANK() over an aggregate inside a subquery, then filter on the rank.
-- (A window function cannot be used in WHERE directly, hence the subquery.)
SELECT revenue_rank, product_name, category_name, units, net_revenue_azn, gross_margin_pct, revenue_share_pct
FROM  (SELECT product_name,
              category_name,
              SUM(quantity)                                          AS units,
              ROUND(SUM(net_revenue))                                AS net_revenue_azn,
              ROUND(100 * SUM(gross_profit) / SUM(net_revenue), 1)   AS gross_margin_pct,
              ROUND(100 * RATIO_TO_REPORT(SUM(net_revenue)) OVER (), 1) AS revenue_share_pct,
              RANK() OVER (ORDER BY SUM(net_revenue) DESC)           AS revenue_rank
       FROM   v_sales_lines
       WHERE  order_status = 'COMPLETED' AND order_year = 2025
       GROUP  BY product_name, category_name)
WHERE  revenue_rank <= 10
ORDER  BY revenue_rank;

PROMPT ### Q06 | Category scorecard 2025: revenue, profit, margin, discount
SELECT category_name,
       ROUND(SUM(net_revenue))                                     AS net_revenue_azn,
       ROUND(100 * RATIO_TO_REPORT(SUM(net_revenue)) OVER (), 1)   AS revenue_share_pct,
       ROUND(SUM(gross_profit))                                    AS gross_profit_azn,
       ROUND(100 * RATIO_TO_REPORT(SUM(gross_profit)) OVER (), 1)  AS profit_share_pct,
       ROUND(100 * SUM(gross_profit) / SUM(net_revenue), 1)        AS gross_margin_pct,
       ROUND(100 * SUM(discount_amount) / SUM(gross_sales), 1)     AS avg_discount_pct
FROM   v_sales_lines
WHERE  order_status = 'COMPLETED' AND order_year = 2025
GROUP  BY category_name
ORDER  BY net_revenue_azn DESC;

PROMPT ### Q07 | Products with a gross margin below 10% in 2025
-- Technique: HAVING filters groups after aggregation (WHERE filters rows before it).
SELECT product_name,
       ROUND(SUM(net_revenue))                                 AS net_revenue_azn,
       ROUND(100 * SUM(gross_profit) / SUM(net_revenue), 1)    AS gross_margin_pct,
       ROUND(100 * SUM(discount_amount) / SUM(gross_sales), 1) AS avg_discount_pct
FROM   v_sales_lines
WHERE  order_status = 'COMPLETED' AND order_year = 2025
GROUP  BY product_name
HAVING SUM(gross_profit) / SUM(net_revenue) < 0.10
ORDER  BY net_revenue_azn DESC;

PROMPT ### Q08 | Best two products in each category (2025 revenue)
-- Technique: ROW_NUMBER() OVER (PARTITION BY category ...) restarts the numbering in
-- every category. ROW_NUMBER never gives ties; RANK/DENSE_RANK would (see Q15).
SELECT category_name, rn AS position, product_name, net_revenue_azn
FROM  (SELECT category_name, product_name,
              ROUND(SUM(net_revenue)) AS net_revenue_azn,
              ROW_NUMBER() OVER (PARTITION BY category_name ORDER BY SUM(net_revenue) DESC) AS rn
       FROM   v_sales_lines
       WHERE  order_status = 'COMPLETED' AND order_year = 2025
       GROUP  BY category_name, product_name)
WHERE  rn <= 2
ORDER  BY category_name, rn;

PROMPT ### Q09 | Declining products: units and revenue 2025 vs 2024
-- Technique: conditional aggregation puts two years side by side; a join to PRODUCTS
-- keeps only products on sale for the whole of both years (a launch or a
-- discontinuation would distort the comparison). Units are the cleaner signal,
-- because revenue also contains the yearly price increase.
WITH yearly AS (
    SELECT product_id, product_name, category_name,
           SUM(CASE WHEN order_year = 2024 THEN quantity END)    AS units_2024,
           SUM(CASE WHEN order_year = 2025 THEN quantity END)    AS units_2025,
           SUM(CASE WHEN order_year = 2024 THEN net_revenue END) AS rev_2024,
           SUM(CASE WHEN order_year = 2025 THEN net_revenue END) AS rev_2025
    FROM   v_sales_lines
    WHERE  order_status = 'COMPLETED' AND order_year IN (2024, 2025)
    GROUP  BY product_id, product_name, category_name
)
SELECT y.product_name,
       y.category_name,
       y.units_2024,
       y.units_2025,
       ROUND(100 * (y.units_2025 / y.units_2024 - 1), 1)  AS units_change_pct,
       ROUND(100 * (y.rev_2025 / y.rev_2024 - 1), 1)      AS revenue_change_pct
FROM   yearly y
JOIN   products p ON p.product_id = y.product_id
WHERE  p.launch_date < DATE '2024-01-01'
AND    p.discontinued_date IS NULL
ORDER  BY units_change_pct
FETCH FIRST 8 ROWS ONLY;

PROMPT ### Q10 | Product replacement: Nova X vs Nova X2 smartphones, units per quarter
-- Technique: date formatting with TO_CHAR (quarter = 'Q'), CASE + LIKE to group
-- products into families, conditional aggregation for the columns.
SELECT TO_CHAR(order_date, 'YYYY') || '-Q' || TO_CHAR(order_date, 'Q')                 AS quarter,
       SUM(CASE WHEN product_name LIKE 'Smartphone Nova X %'  THEN quantity ELSE 0 END)  AS nova_x_units,
       SUM(CASE WHEN product_name LIKE 'Smartphone Nova X2%'  THEN quantity ELSE 0 END)  AS nova_x2_units,
       SUM(CASE WHEN product_name LIKE 'Smartphone Nova X%'   THEN quantity ELSE 0 END)  AS family_total_units
FROM   v_sales_lines
WHERE  order_status = 'COMPLETED' AND order_year >= 2024
GROUP  BY TO_CHAR(order_date, 'YYYY') || '-Q' || TO_CHAR(order_date, 'Q')
ORDER  BY quarter;

PROMPT ### Q11 | Accessory attach rate on smartphone orders, by channel (2025)
-- Technique: correlated subqueries with EXISTS. For every order the subquery is
-- evaluated against that order's lines (oi.order_id = o.order_id).
WITH phone_orders AS (
    SELECT o.order_id,
           s.sales_channel,
           CASE WHEN EXISTS (SELECT 1
                             FROM   order_items oi
                             JOIN   products p       ON p.product_id = oi.product_id
                             JOIN   subcategories sc ON sc.subcategory_id = p.subcategory_id
                             WHERE  oi.order_id = o.order_id
                             AND    sc.subcategory_name = 'Accessories')
                THEN 1 ELSE 0 END AS has_accessory
    FROM   orders o
    JOIN   stores s ON s.store_id = o.store_id
    WHERE  o.order_status = 'COMPLETED'
    AND    o.order_date >= DATE '2025-01-01'
    AND    EXISTS (SELECT 1
                   FROM   order_items oi
                   JOIN   products p       ON p.product_id = oi.product_id
                   JOIN   subcategories sc ON sc.subcategory_id = p.subcategory_id
                   WHERE  oi.order_id = o.order_id
                   AND    sc.subcategory_name = 'Mobile Phones')
)
SELECT sales_channel,
       COUNT(*)                              AS phone_orders,
       SUM(has_accessory)                    AS with_accessory,
       ROUND(100 * AVG(has_accessory), 1)    AS attach_rate_pct
FROM   phone_orders
GROUP  BY sales_channel
ORDER  BY attach_rate_pct DESC;

PROMPT ### Q12 | Gross margin by discount level (2023-2025)
-- Same question as the Excel project, answered on the larger database.
SELECT ROUND(100 * discount_pct) || '%'                        AS discount_level,
       COUNT(*)                                                AS order_lines,
       ROUND(SUM(net_revenue))                                 AS net_revenue_azn,
       ROUND(100 * SUM(gross_profit) / SUM(net_revenue), 1)    AS gross_margin_pct
FROM   v_sales_lines
WHERE  order_status = 'COMPLETED'
GROUP  BY discount_pct
ORDER  BY discount_pct;
