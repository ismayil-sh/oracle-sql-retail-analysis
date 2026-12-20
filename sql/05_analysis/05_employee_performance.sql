-- =====================================================================
-- 05_employee_performance.sql - How do sales associates compare, and is
-- discounting under control in the stores?
-- =====================================================================
SET DEFINE OFF
SET MARKUP CSV ON QUOTE ON
SET PAGESIZE 50000 FEEDBACK OFF

PROMPT ### Q25 | Sales associates in 2025: revenue, basket and rank within their store
-- Technique: aggregate per employee in a CTE, then window functions:
-- RANK() OVER (PARTITION BY store) ranks inside each store, AVG() OVER (PARTITION BY store)
-- puts the store average on every row without collapsing the rows.
-- Only associates with at least 100 orders, so small samples do not mislead.
WITH per_employee AS (
    SELECT o.store_id,
           o.employee_id,
           COUNT(DISTINCT o.order_id)                                       AS orders,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct))         AS net_revenue,
           SUM(oi.quantity * oi.unit_price * oi.discount_pct)
             / SUM(oi.quantity * oi.unit_price)                             AS discount_rate
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.order_status = 'COMPLETED'
    AND    o.order_date BETWEEN DATE '2025-01-01' AND DATE '2025-12-31'
    AND    o.employee_id IS NOT NULL
    GROUP  BY o.store_id, o.employee_id
    HAVING COUNT(DISTINCT o.order_id) >= 100
)
SELECT s.store_name,
       e.first_name || ' ' || e.last_name                                         AS associate,
       e.job_title,
       pe.orders,
       ROUND(pe.net_revenue)                                                       AS net_revenue_azn,
       ROUND(pe.net_revenue / pe.orders)                                           AS avg_order_value_azn,
       ROUND(AVG(pe.net_revenue / pe.orders) OVER (PARTITION BY pe.store_id))      AS store_avg_order_value_azn,
       ROUND(100 * pe.discount_rate, 1)                                            AS discount_rate_pct,
       RANK() OVER (PARTITION BY pe.store_id ORDER BY pe.net_revenue DESC)         AS rank_in_store
FROM   per_employee pe
JOIN   employees e ON e.employee_id = pe.employee_id
JOIN   stores s    ON s.store_id = pe.store_id
WHERE  s.store_name LIKE 'Baku%'
ORDER  BY s.store_name, rank_in_store;

PROMPT ### Q26 | Associates who discount much more than their store (2024-2025)
-- Technique: correlated subquery. For each associate the inner query computes the
-- discount rate of ALL orders in the same store (s2.store_id = per_emp.store_id).
WITH per_emp AS (
    SELECT o.store_id, o.employee_id,
           COUNT(DISTINCT o.order_id)                                                   AS orders,
           SUM(oi.quantity * oi.unit_price * oi.discount_pct) / SUM(oi.quantity * oi.unit_price) AS discount_rate,
           SUM(oi.quantity * (oi.unit_price * (1 - oi.discount_pct) - oi.unit_cost))
             / SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct))                  AS gross_margin
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.order_status = 'COMPLETED'
    AND    o.order_date >= DATE '2024-01-01'
    AND    o.employee_id IS NOT NULL
    GROUP  BY o.store_id, o.employee_id
    HAVING COUNT(DISTINCT o.order_id) >= 100
)
SELECT s.store_name,
       e.first_name || ' ' || e.last_name                 AS associate,
       per_emp.orders,
       ROUND(100 * per_emp.discount_rate, 1)              AS discount_rate_pct,
       ROUND(100 * (SELECT SUM(oi2.quantity * oi2.unit_price * oi2.discount_pct) / SUM(oi2.quantity * oi2.unit_price)
                    FROM   orders o2
                    JOIN   order_items oi2 ON oi2.order_id = o2.order_id
                    WHERE  o2.store_id = per_emp.store_id
                    AND    o2.order_status = 'COMPLETED'
                    AND    o2.order_date >= DATE '2024-01-01'), 1) AS store_discount_rate_pct,
       ROUND(100 * per_emp.gross_margin, 1)               AS gross_margin_pct
FROM   per_emp
JOIN   employees e ON e.employee_id = per_emp.employee_id
JOIN   stores s    ON s.store_id = per_emp.store_id
WHERE  per_emp.discount_rate > 1.3 *
       (SELECT SUM(oi2.quantity * oi2.unit_price * oi2.discount_pct) / SUM(oi2.quantity * oi2.unit_price)
        FROM   orders o2
        JOIN   order_items oi2 ON oi2.order_id = o2.order_id
        WHERE  o2.store_id = per_emp.store_id
        AND    o2.order_status = 'COMPLETED'
        AND    o2.order_date >= DATE '2024-01-01')
ORDER  BY discount_rate_pct DESC;

PROMPT ### Q27 | Organisation chart: who reports to whom (active staff, 31 Dec 2025)
-- Technique: Oracle hierarchical query. START WITH picks the top of the tree,
-- CONNECT BY PRIOR follows employee -> manager links, LEVEL is the depth.
-- Only the top two levels are listed; associates are counted per manager.
SELECT LPAD('-', 3 * (LEVEL - 1), '-') || ' ' || e.first_name || ' ' || e.last_name AS employee,
       e.job_title,
       NVL(s.store_name, 'Head office')                                      AS store,
       LEVEL                                                                 AS org_level,
       (SELECT COUNT(*) FROM employees r
        WHERE  r.manager_id = e.employee_id
        AND    (r.termination_date IS NULL OR r.termination_date > DATE '2025-12-31')) AS active_direct_reports
FROM   employees e
LEFT JOIN stores s ON s.store_id = e.store_id
WHERE  LEVEL <= 2
START WITH e.manager_id IS NULL
CONNECT BY PRIOR e.employee_id = e.manager_id
       AND (e.termination_date IS NULL OR e.termination_date > DATE '2025-12-31')
ORDER SIBLINGS BY s.store_name;

PROMPT ### Q28 | Staff turnover per store, 2023-2025
-- Technique: conditional counts on date columns; NVL treats "no termination date"
-- as still employed.
SELECT s.store_name,
       SUM(CASE WHEN e.hire_date BETWEEN DATE '2023-01-01' AND DATE '2025-12-31' THEN 1 ELSE 0 END)        AS hires_2023_2025,
       SUM(CASE WHEN e.termination_date BETWEEN DATE '2023-01-01' AND DATE '2025-12-31' THEN 1 ELSE 0 END) AS leavers_2023_2025,
       SUM(CASE WHEN e.hire_date <= DATE '2025-12-31'
                 AND NVL(e.termination_date, DATE '9999-12-31') > DATE '2025-12-31' THEN 1 ELSE 0 END)    AS headcount_end_2025
FROM   employees e
JOIN   stores s ON s.store_id = e.store_id
GROUP  BY s.store_name
ORDER  BY leavers_2023_2025 DESC, s.store_name;
