-- =====================================================================
-- 01_data_quality_checks.sql
-- Constraints already guarantee keys, data types, allowed values and that every
-- foreign key points at an existing row. These checks cover the business rules
-- that span several tables and cannot be written as a CHECK constraint.
-- Each check counts violating rows: 0 = PASS.
-- =====================================================================
SET PAGESIZE 200 LINESIZE 160 FEEDBACK OFF TRIMSPOOL ON
COLUMN check_name FORMAT A70
COLUMN violations FORMAT 999,999
COLUMN status     FORMAT A6

PROMPT
PROMPT === 1. Row counts ===
SELECT 'regions' AS table_name, COUNT(*) AS row_count FROM regions UNION ALL
SELECT 'cities',          COUNT(*) FROM cities          UNION ALL
SELECT 'categories',      COUNT(*) FROM categories      UNION ALL
SELECT 'subcategories',   COUNT(*) FROM subcategories   UNION ALL
SELECT 'products',        COUNT(*) FROM products        UNION ALL
SELECT 'stores',          COUNT(*) FROM stores          UNION ALL
SELECT 'employees',       COUNT(*) FROM employees       UNION ALL
SELECT 'customers',       COUNT(*) FROM customers       UNION ALL
SELECT 'orders',          COUNT(*) FROM orders          UNION ALL
SELECT 'order_items',     COUNT(*) FROM order_items     UNION ALL
SELECT 'payments',        COUNT(*) FROM payments        UNION ALL
SELECT 'product_returns', COUNT(*) FROM product_returns UNION ALL
SELECT 'sales_targets',   COUNT(*) FROM sales_targets;

PROMPT
PROMPT === 2. Business-rule checks (violations must be 0) ===
WITH order_totals AS (          -- net value of each order from its lines
    SELECT oi.order_id,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct)) AS net_total,
           COUNT(*) AS line_count
    FROM   order_items oi
    GROUP  BY oi.order_id
),
paid AS (
    SELECT order_id, SUM(amount) AS paid_total
    FROM   payments
    GROUP  BY order_id
),
checks AS (
    SELECT 'Every order has at least one order line' AS check_name,
           (SELECT COUNT(*) FROM orders o
            WHERE NOT EXISTS (SELECT 1 FROM order_items oi WHERE oi.order_id = o.order_id)) AS violations
    FROM dual
    UNION ALL
    SELECT 'Completed order is fully paid (difference <= 0.01 AZN per line)',
           (SELECT COUNT(*) FROM orders o
            JOIN order_totals t ON t.order_id = o.order_id
            LEFT JOIN paid p    ON p.order_id = o.order_id
            WHERE o.order_status = 'COMPLETED'
              AND ABS(t.net_total - NVL(p.paid_total, 0)) > 0.01 * t.line_count)
    FROM dual
    UNION ALL
    SELECT 'Cancelled order has no payment',
           (SELECT COUNT(*) FROM orders o JOIN paid p ON p.order_id = o.order_id
            WHERE o.order_status = 'CANCELLED')
    FROM dual
    UNION ALL
    SELECT 'Payment is not dated before its order',
           (SELECT COUNT(*) FROM payments p JOIN orders o ON o.order_id = p.order_id
            WHERE p.payment_date < o.order_date)
    FROM dual
    UNION ALL
    SELECT 'In-store order has a sales associate, online order has none',
           (SELECT COUNT(*) FROM orders o JOIN stores s ON s.store_id = o.store_id
            WHERE (s.store_type = 'PHYSICAL' AND o.employee_id IS NULL)
               OR (s.store_type = 'ONLINE'   AND o.employee_id IS NOT NULL))
    FROM dual
    UNION ALL
    SELECT 'Associate works at that store and was employed on the order date',
           (SELECT COUNT(*) FROM orders o JOIN employees e ON e.employee_id = o.employee_id
            WHERE e.store_id <> o.store_id
               OR o.order_date < e.hire_date
               OR o.order_date > NVL(e.termination_date, DATE '9999-12-31'))
    FROM dual
    UNION ALL
    SELECT 'Order placed while the store was open',
           (SELECT COUNT(*) FROM orders o JOIN stores s ON s.store_id = o.store_id
            WHERE o.order_date < s.open_date OR o.order_date > NVL(s.close_date, DATE '9999-12-31'))
    FROM dual
    UNION ALL
    SELECT 'Product sold only between launch and discontinuation',
           (SELECT COUNT(*) FROM order_items oi
            JOIN orders o   ON o.order_id = oi.order_id
            JOIN products p ON p.product_id = oi.product_id
            WHERE o.order_date < p.launch_date
               OR o.order_date > NVL(p.discontinued_date, DATE '9999-12-31'))
    FROM dual
    UNION ALL
    SELECT 'Customer signed up on or before the first order',
           (SELECT COUNT(*) FROM orders o JOIN customers c ON c.customer_id = o.customer_id
            WHERE o.order_date < c.signup_date)
    FROM dual
    UNION ALL
    SELECT 'Returned only from completed orders, within 30 days',
           (SELECT COUNT(*) FROM product_returns r
            JOIN order_items oi ON oi.order_item_id = r.order_item_id
            JOIN orders o       ON o.order_id = oi.order_id
            WHERE o.order_status <> 'COMPLETED'
               OR r.return_date < o.order_date
               OR r.return_date > o.order_date + 30)
    FROM dual
    UNION ALL
    SELECT 'Returned quantity does not exceed sold quantity',
           (SELECT COUNT(*) FROM (SELECT r.order_item_id, SUM(r.quantity_returned) AS qty_ret
                                  FROM product_returns r GROUP BY r.order_item_id) r
            JOIN order_items oi ON oi.order_item_id = r.order_item_id
            WHERE r.qty_ret > oi.quantity)
    FROM dual
    UNION ALL
    SELECT 'Refund = returned quantity x net unit price (+/- 0.01)',
           (SELECT COUNT(*) FROM product_returns r JOIN order_items oi ON oi.order_item_id = r.order_item_id
            WHERE ABS(r.refund_amount - r.quantity_returned * oi.unit_price * (1 - oi.discount_pct)) > 0.01)
    FROM dual
    UNION ALL
    SELECT 'Every store has a target for each month it was open in 2024-2025',
           (SELECT COUNT(*)
            FROM   stores s
            CROSS JOIN (SELECT ADD_MONTHS(DATE '2024-01-01', LEVEL - 1) AS m FROM dual CONNECT BY LEVEL <= 24) months
            WHERE  s.open_date <= months.m + 27          -- open by the 28th: the month gets a target
              AND  NOT EXISTS (SELECT 1 FROM sales_targets t WHERE t.store_id = s.store_id AND t.target_month = months.m))
    FROM dual
    UNION ALL
    SELECT 'Order lines priced at or below the current list price',
           (SELECT COUNT(*) FROM order_items oi JOIN products p ON p.product_id = oi.product_id
            WHERE oi.unit_price > p.list_price)
    FROM dual
)
SELECT check_name, violations, CASE WHEN violations = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM   checks;

PROMPT
PROMPT === 3. Missing values (expected, documented NULLs) ===
SELECT 'customers.gender'      AS column_name, COUNT(*) - COUNT(gender)      AS null_rows, ROUND(100 * (COUNT(*) - COUNT(gender)) / COUNT(*), 1)      AS null_pct, 'Business customers + not provided' AS reason FROM customers UNION ALL
SELECT 'customers.birth_date',  COUNT(*) - COUNT(birth_date),  ROUND(100 * (COUNT(*) - COUNT(birth_date)) / COUNT(*), 1),  'Business customers + not provided' FROM customers UNION ALL
SELECT 'customers.company_name',COUNT(*) - COUNT(company_name),ROUND(100 * (COUNT(*) - COUNT(company_name)) / COUNT(*), 1),'Retail customers' FROM customers UNION ALL
SELECT 'orders.employee_id',    COUNT(*) - COUNT(employee_id), ROUND(100 * (COUNT(*) - COUNT(employee_id)) / COUNT(*), 1), 'Online orders' FROM orders UNION ALL
SELECT 'payments.installment_months', COUNT(*) - COUNT(installment_months), ROUND(100 * (COUNT(*) - COUNT(installment_months)) / COUNT(*), 1), 'Not an instalment payment' FROM payments;
