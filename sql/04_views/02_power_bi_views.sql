-- =====================================================================
-- 02_power_bi_views.sql
-- Star-schema views that feed the Power BI report (separate repository).
--   facts: pbi_fact_sales (completed order lines), pbi_fact_returns,
--          pbi_fact_targets (monthly store targets)
--   dimensions: pbi_dim_product, pbi_dim_store, pbi_dim_customer
-- The date dimension is built in Power Query.
-- Same metric definitions as 01_reporting_views.sql.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE

-- Grain: one row per order line of a COMPLETED order.
CREATE OR REPLACE VIEW pbi_fact_sales AS
SELECT oi.order_item_id,
       o.order_id,
       o.order_date,
       o.customer_id,
       oi.product_id,
       o.store_id,
       oi.quantity,
       oi.discount_pct,
       -- not rounded: values have at most 4 decimals, which Power BI's fixed-decimal
       -- type stores exactly (rounding each line to 0.01 would bias the totals upwards)
       oi.quantity * oi.unit_price                                     AS gross_sales,
       oi.quantity * oi.unit_price * oi.discount_pct                   AS discount_amount,
       oi.quantity * oi.unit_price * (1 - oi.discount_pct)             AS net_revenue,
       oi.quantity * oi.unit_cost                                      AS cogs
FROM   order_items oi
JOIN   orders o ON o.order_id = oi.order_id
WHERE  o.order_status = 'COMPLETED';

-- Grain: one row per return. Product, store, customer and the sale date are
-- copied from the original sale so the returns fact joins to the same
-- dimensions, and a refund counts against the period of the sale (as in the
-- SQL return-rate analysis, Q29).
CREATE OR REPLACE VIEW pbi_fact_returns AS
SELECT r.return_id,
       r.return_date,
       o.order_date AS sale_date,
       r.order_item_id,
       oi.product_id,
       o.store_id,
       o.customer_id,
       r.quantity_returned,
       r.refund_amount,
       r.return_reason
FROM   product_returns r
JOIN   order_items oi ON oi.order_item_id = r.order_item_id
JOIN   orders o       ON o.order_id = oi.order_id;

-- Grain: one row per store and month.
CREATE OR REPLACE VIEW pbi_fact_targets AS
SELECT store_id, target_month, revenue_target
FROM   sales_targets;

CREATE OR REPLACE VIEW pbi_dim_product AS
SELECT p.product_id,
       p.sku,
       p.product_name,
       sc.subcategory_name,
       c.category_name,
       p.list_price,
       p.unit_cost,
       p.launch_date,
       p.discontinued_date,
       CASE WHEN p.discontinued_date IS NULL THEN 'Active' ELSE 'Discontinued' END AS product_status
FROM   products p
JOIN   subcategories sc ON sc.subcategory_id = p.subcategory_id
JOIN   categories c     ON c.category_id = sc.category_id;

CREATE OR REPLACE VIEW pbi_dim_store AS
SELECT s.store_id,
       s.store_name,
       s.store_type,
       s.sales_channel,
       NVL(ci.city_name, 'Online')   AS store_city,
       NVL(r.region_name, 'Online')  AS store_region,
       s.open_date
FROM   stores s
LEFT JOIN cities ci  ON ci.city_id = s.city_id
LEFT JOIN regions r  ON r.region_id = ci.region_id;

-- acquisition_date = first completed order, only for customers who signed up
-- in 2023 or later (older customers were acquired before the data starts).
CREATE OR REPLACE VIEW pbi_dim_customer AS
SELECT cs.customer_id,
       cs.customer_segment,
       cs.city_name    AS customer_city,
       cs.region_name  AS customer_region,
       cs.age_band,
       cs.signup_date,
       CASE WHEN cs.signup_date >= DATE '2023-01-01' THEN cs.first_order_date END AS acquisition_date
FROM   v_customer_summary cs;

PROMPT 6 Power BI views created.
