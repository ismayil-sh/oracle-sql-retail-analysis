-- =====================================================================
-- 01_reporting_views.sql
-- Reusable views so that every analysis uses ONE definition of revenue,
-- cost and profit (the same definitions as the Excel and Power BI projects):
--   net revenue  = quantity x unit price x (1 - discount)
--   gross profit = net revenue - quantity x unit cost
--   revenue KPIs count COMPLETED orders only; returns are reported separately.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE

-- One row per order line, with every attribute an analyst usually needs.
CREATE OR REPLACE VIEW v_sales_lines AS
SELECT oi.order_item_id,
       o.order_id,
       o.order_date,
       EXTRACT(YEAR FROM o.order_date)                      AS order_year,
       TRUNC(o.order_date, 'MM')                            AS order_month,
       o.order_status,
       o.customer_id,
       c.customer_segment,
       cc.city_name                                         AS customer_city,
       cr.region_name                                       AS customer_region,
       o.store_id,
       s.store_name,
       s.store_type,
       s.sales_channel,
       o.employee_id,
       oi.product_id,
       p.sku,
       p.product_name,
       sc.subcategory_name,
       cat.category_name,
       oi.quantity,
       oi.unit_price,
       oi.discount_pct,
       oi.quantity * oi.unit_price                          AS gross_sales,
       oi.quantity * oi.unit_price * oi.discount_pct        AS discount_amount,
       oi.quantity * oi.unit_price * (1 - oi.discount_pct)  AS net_revenue,
       oi.quantity * oi.unit_cost                           AS cogs,
       oi.quantity * (oi.unit_price * (1 - oi.discount_pct) - oi.unit_cost) AS gross_profit,
       NVL(r.quantity_returned, 0)                          AS quantity_returned,
       NVL(r.refund_amount, 0)                              AS refund_amount
FROM   order_items oi
JOIN   orders o          ON o.order_id = oi.order_id
JOIN   customers c       ON c.customer_id = o.customer_id
JOIN   cities cc         ON cc.city_id = c.city_id
JOIN   regions cr        ON cr.region_id = cc.region_id
JOIN   stores s          ON s.store_id = o.store_id
JOIN   products p        ON p.product_id = oi.product_id
JOIN   subcategories sc  ON sc.subcategory_id = p.subcategory_id
JOIN   categories cat    ON cat.category_id = sc.category_id
LEFT JOIN (SELECT order_item_id,                         -- a line can be returned in several parts
                  SUM(quantity_returned) AS quantity_returned,
                  SUM(refund_amount)     AS refund_amount
           FROM   product_returns
           GROUP  BY order_item_id) r
       ON r.order_item_id = oi.order_item_id;

-- One row per store and month that has a target: actual vs plan.
CREATE OR REPLACE VIEW v_store_month_performance AS
WITH actual AS (
    SELECT store_id,
           order_month,
           SUM(net_revenue)          AS net_revenue,
           COUNT(DISTINCT order_id)  AS orders
    FROM   v_sales_lines
    WHERE  order_status = 'COMPLETED'
    GROUP  BY store_id, order_month
)
SELECT t.store_id,
       s.store_name,
       s.sales_channel,
       t.target_month,
       t.revenue_target,
       NVL(a.net_revenue, 0)                                  AS net_revenue,
       NVL(a.orders, 0)                                       AS orders,
       ROUND(NVL(a.net_revenue, 0) / t.revenue_target, 4)     AS attainment
FROM   sales_targets t
JOIN   stores s       ON s.store_id = t.store_id
LEFT JOIN actual a    ON a.store_id = t.store_id AND a.order_month = t.target_month;

-- One row per customer who has ever been registered (buyers and non-buyers).
CREATE OR REPLACE VIEW v_customer_summary AS
WITH purchases AS (
    SELECT o.customer_id,
           MIN(o.order_date)                                       AS first_order_date,
           MAX(o.order_date)                                       AS last_order_date,
           COUNT(*)                                                AS orders,
           SUM(t.net_revenue)                                      AS net_revenue
    FROM   orders o
    JOIN  (SELECT order_id, SUM(quantity * unit_price * (1 - discount_pct)) AS net_revenue
           FROM order_items GROUP BY order_id) t ON t.order_id = o.order_id
    WHERE  o.order_status = 'COMPLETED'
    GROUP  BY o.customer_id
)
SELECT c.customer_id,
       c.customer_segment,
       ci.city_name,
       r.region_name,
       c.signup_date,
       CASE
           WHEN c.birth_date IS NULL THEN 'Unknown'
           WHEN MONTHS_BETWEEN(DATE '2025-12-31', c.birth_date) / 12 < 25 THEN '18-24'
           WHEN MONTHS_BETWEEN(DATE '2025-12-31', c.birth_date) / 12 < 35 THEN '25-34'
           WHEN MONTHS_BETWEEN(DATE '2025-12-31', c.birth_date) / 12 < 45 THEN '35-44'
           WHEN MONTHS_BETWEEN(DATE '2025-12-31', c.birth_date) / 12 < 55 THEN '45-54'
           ELSE '55+'
       END                                                  AS age_band,
       p.first_order_date,
       p.last_order_date,
       NVL(p.orders, 0)                                     AS orders,
       NVL(p.net_revenue, 0)                                AS net_revenue,
       DATE '2025-12-31' - p.last_order_date                AS days_since_last_order   -- NULL if never purchased
FROM   customers c
JOIN   cities ci   ON ci.city_id = c.city_id
JOIN   regions r   ON r.region_id = ci.region_id
LEFT JOIN purchases p ON p.customer_id = c.customer_id;

PROMPT 3 reporting views created.
