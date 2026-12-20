-- =====================================================================
-- 04_store_region_performance.sql - Where is demand growing, and which
-- stores deliver their targets?
-- =====================================================================
SET DEFINE OFF
SET MARKUP CSV ON QUOTE ON
SET PAGESIZE 50000 FEEDBACK OFF

PROMPT ### Q21 | Revenue by customer region, 2025 vs 2024
-- Region = where the CUSTOMER lives (not where the store is), so online orders
-- are counted in the customer's region too.
-- Technique: a multi-table join written out on the base tables:
-- order_items -> orders -> customers -> cities -> regions.
SELECT r.region_name,
       ROUND(SUM(CASE WHEN EXTRACT(YEAR FROM o.order_date) = 2024
                      THEN oi.quantity * oi.unit_price * (1 - oi.discount_pct) END))          AS rev_2024_azn,
       ROUND(SUM(CASE WHEN EXTRACT(YEAR FROM o.order_date) = 2025
                      THEN oi.quantity * oi.unit_price * (1 - oi.discount_pct) END))          AS rev_2025_azn,
       ROUND(100 * (SUM(CASE WHEN EXTRACT(YEAR FROM o.order_date) = 2025 THEN oi.quantity * oi.unit_price * (1 - oi.discount_pct) END)
                  / SUM(CASE WHEN EXTRACT(YEAR FROM o.order_date) = 2024 THEN oi.quantity * oi.unit_price * (1 - oi.discount_pct) END) - 1), 1) AS growth_pct,
       COUNT(DISTINCT CASE WHEN EXTRACT(YEAR FROM o.order_date) = 2025 THEN o.customer_id END) AS active_customers_2025
FROM   order_items oi
JOIN   orders o     ON o.order_id = oi.order_id
JOIN   customers c  ON c.customer_id = o.customer_id
JOIN   cities ci    ON ci.city_id = c.city_id
JOIN   regions r    ON r.region_id = ci.region_id
WHERE  o.order_status = 'COMPLETED'
AND    o.order_date >= DATE '2024-01-01'
GROUP  BY r.region_name
ORDER  BY rev_2025_azn DESC;

PROMPT ### Q22 | Store target attainment, 2024 and 2025
-- Technique: conditional aggregation over the store-month view; months on target
-- counted with SUM(CASE ...); DENSE_RANK orders the stores by 2025 attainment.
SELECT store_name,
       ROUND(100 * SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2024 THEN net_revenue END)
                 / SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2024 THEN revenue_target END), 1) AS attainment_2024_pct,
       ROUND(SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2025 THEN revenue_target END))          AS target_2025_azn,
       ROUND(SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2025 THEN net_revenue END))             AS actual_2025_azn,
       ROUND(100 * SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2025 THEN net_revenue END)
                 / SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2025 THEN revenue_target END), 1) AS attainment_2025_pct,
       SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2025 AND attainment >= 1 THEN 1 ELSE 0 END)   AS months_on_target_2025,
       DENSE_RANK() OVER (ORDER BY SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2025 THEN net_revenue END)
                                 / SUM(CASE WHEN EXTRACT(YEAR FROM target_month) = 2025 THEN revenue_target END) DESC) AS rank_2025
FROM   v_store_month_performance
GROUP  BY store_name
ORDER  BY rank_2025;

PROMPT ### Q23 | Did the new Khirdalan store take customers from Sumgait?
-- Sumgait store revenue split by where its customers live, per half-year.
-- Khirdalan store opened 15 Apr 2024.
-- Technique: TO_CHAR + EXTRACT + CASE build a half-year label from the order date.
SELECT TO_CHAR(o.order_date, 'YYYY') || CASE WHEN EXTRACT(MONTH FROM o.order_date) <= 6 THEN '-H1' ELSE '-H2' END AS half_year,
       ROUND(SUM(CASE WHEN ci.city_name = 'Khirdalan' THEN oi.quantity * oi.unit_price * (1 - oi.discount_pct) ELSE 0 END)) AS from_khirdalan_residents_azn,
       ROUND(SUM(CASE WHEN ci.city_name <> 'Khirdalan' THEN oi.quantity * oi.unit_price * (1 - oi.discount_pct) ELSE 0 END)) AS from_other_customers_azn,
       ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct)))                                                      AS sumgait_store_total_azn
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
JOIN   stores s       ON s.store_id = o.store_id
JOIN   customers c    ON c.customer_id = o.customer_id
JOIN   cities ci      ON ci.city_id = c.city_id
WHERE  s.store_name = 'Sumgait Center'
AND    o.order_status = 'COMPLETED'
GROUP  BY TO_CHAR(o.order_date, 'YYYY') || CASE WHEN EXTRACT(MONTH FROM o.order_date) <= 6 THEN '-H1' ELSE '-H2' END
ORDER  BY half_year;

PROMPT ### Q24 | Online share of each region's revenue, 2023 vs 2025
-- Technique: conditional aggregation with two conditions (year AND store type).
SELECT customer_region,
       ROUND(100 * SUM(CASE WHEN order_year = 2023 AND store_type = 'ONLINE' THEN net_revenue END)
                 / SUM(CASE WHEN order_year = 2023 THEN net_revenue END), 1)   AS online_share_2023_pct,
       ROUND(100 * SUM(CASE WHEN order_year = 2025 AND store_type = 'ONLINE' THEN net_revenue END)
                 / SUM(CASE WHEN order_year = 2025 THEN net_revenue END), 1)   AS online_share_2025_pct,
       ROUND(100 * SUM(CASE WHEN order_year = 2025 AND sales_channel = 'Mobile App' THEN net_revenue END)
                 / SUM(CASE WHEN order_year = 2025 THEN net_revenue END), 1)   AS app_share_2025_pct
FROM   v_sales_lines
WHERE  order_status = 'COMPLETED'
GROUP  BY customer_region
ORDER  BY online_share_2025_pct DESC;
