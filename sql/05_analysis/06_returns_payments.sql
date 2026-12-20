-- =====================================================================
-- 06_returns_payments.sql - What comes back, why, and how do customers pay?
-- =====================================================================
SET DEFINE OFF
SET MARKUP CSV ON QUOTE ON
SET PAGESIZE 50000 FEEDBACK OFF

PROMPT ### Q29 | Return rate by category and channel (2024-2025, share of net revenue refunded)
-- Technique: v_sales_lines already carries the refund per line (LEFT JOIN, NVL to 0),
-- so lines without a return still count in the denominator.
SELECT category_name,
       ROUND(100 * SUM(CASE WHEN sales_channel = 'In-Store'    THEN refund_amount END) / SUM(CASE WHEN sales_channel = 'In-Store'    THEN net_revenue END), 1) AS in_store_pct,
       ROUND(100 * SUM(CASE WHEN sales_channel = 'Website'     THEN refund_amount END) / SUM(CASE WHEN sales_channel = 'Website'     THEN net_revenue END), 1) AS website_pct,
       ROUND(100 * SUM(CASE WHEN sales_channel = 'Mobile App'  THEN refund_amount END) / SUM(CASE WHEN sales_channel = 'Mobile App'  THEN net_revenue END), 1) AS mobile_app_pct,
       ROUND(100 * SUM(CASE WHEN sales_channel = 'Marketplace' THEN refund_amount END) / SUM(CASE WHEN sales_channel = 'Marketplace' THEN net_revenue END), 1) AS marketplace_pct,
       ROUND(100 * SUM(refund_amount) / SUM(net_revenue), 1)                                                                                                  AS all_channels_pct,
       ROUND(SUM(refund_amount))                                                                                                                              AS refunded_azn
FROM   v_sales_lines
WHERE  order_status = 'COMPLETED' AND order_year >= 2024
GROUP  BY category_name
ORDER  BY all_channels_pct DESC;

PROMPT ### Q30 | Why are products returned? Reasons by category (number of returns)
-- Technique: PIVOT with COUNT turns the five reasons into columns.
SELECT *
FROM  (SELECT cat.category_name, r.return_reason
       FROM   product_returns r
       JOIN   order_items oi    ON oi.order_item_id = r.order_item_id
       JOIN   products p        ON p.product_id = oi.product_id
       JOIN   subcategories sc  ON sc.subcategory_id = p.subcategory_id
       JOIN   categories cat    ON cat.category_id = sc.category_id)
PIVOT (COUNT(*) FOR return_reason IN ('Defective' AS defective, 'Damaged in delivery' AS damaged_in_delivery,
                                      'Not as described' AS not_as_described, 'Wrong item' AS wrong_item,
                                      'Changed mind' AS changed_mind))
ORDER  BY category_name;

PROMPT ### Q31 | How customers pay, by order value (2025)
-- An order can be split over two payments (e.g. gift card + card). The main method
-- is the payment with the largest amount: ROW_NUMBER() ... WHERE rn = 1 picks it.
WITH main_payment AS (
    SELECT order_id, payment_method, installment_months,
           SUM(amount) OVER (PARTITION BY order_id)                          AS order_amount,
           ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY amount DESC, payment_id) AS rn
    FROM   payments
    WHERE  payment_date >= DATE '2025-01-01'
)
SELECT CASE WHEN order_amount < 200  THEN '1: under 200 AZN'
            WHEN order_amount < 700  THEN '2: 200-699 AZN'
            WHEN order_amount < 1500 THEN '3: 700-1,499 AZN'
            ELSE                          '4: 1,500+ AZN' END                         AS order_value_band,
       COUNT(*)                                                                       AS orders,
       ROUND(100 * AVG(CASE WHEN payment_method IN ('Cash', 'Cash on Delivery') THEN 1 ELSE 0 END), 1) AS cash_pct,
       ROUND(100 * AVG(CASE WHEN payment_method IN ('Debit Card', 'Credit Card', 'Mobile Wallet') THEN 1 ELSE 0 END), 1) AS card_wallet_pct,
       ROUND(100 * AVG(CASE WHEN payment_method = 'Installment Card' THEN 1 ELSE 0 END), 1) AS installment_pct,
       ROUND(100 * AVG(CASE WHEN payment_method = 'Bank Transfer' THEN 1 ELSE 0 END), 1)    AS bank_transfer_pct,
       ROUND(AVG(installment_months), 1)                                              AS avg_installment_months
FROM   main_payment
WHERE  rn = 1
GROUP  BY CASE WHEN order_amount < 200  THEN '1: under 200 AZN'
               WHEN order_amount < 700  THEN '2: 200-699 AZN'
               WHEN order_amount < 1500 THEN '3: 700-1,499 AZN'
               ELSE                          '4: 1,500+ AZN' END
ORDER  BY order_value_band;
