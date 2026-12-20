-- =====================================================================
-- 03_customer_analysis.sql - Who are the customers, how often do they come
-- back, and who is at risk?   Analysis date: 31 Dec 2025.
-- =====================================================================
SET DEFINE OFF
SET MARKUP CSV ON QUOTE ON
SET PAGESIZE 50000 FEEDBACK OFF

PROMPT ### Q13 | Revenue by customer segment and age band (2025)
-- Technique: join a line-level view to a customer-level view; NULL birth dates
-- were already mapped to 'Unknown' in v_customer_summary (CASE WHEN ... IS NULL).
SELECT cs.customer_segment,
       cs.age_band,
       COUNT(DISTINCT sl.customer_id)                                    AS customers,
       ROUND(SUM(sl.net_revenue))                                        AS net_revenue_azn,
       ROUND(100 * RATIO_TO_REPORT(SUM(sl.net_revenue)) OVER (), 1)      AS revenue_share_pct,
       ROUND(SUM(sl.net_revenue) / COUNT(DISTINCT sl.customer_id))       AS revenue_per_customer_azn
FROM   v_sales_lines sl
JOIN   v_customer_summary cs ON cs.customer_id = sl.customer_id
WHERE  sl.order_status = 'COMPLETED' AND sl.order_year = 2025
GROUP  BY cs.customer_segment, cs.age_band
ORDER  BY cs.customer_segment DESC, cs.age_band;

PROMPT ### Q14 | Purchase frequency: how many customers come back? (2023-2025)
-- Technique: CASE buckets on a pre-aggregated view; window SUM() OVER () for shares.
SELECT CASE WHEN orders = 1 THEN '1 order'
            WHEN orders = 2 THEN '2 orders'
            WHEN orders BETWEEN 3 AND 5 THEN '3-5 orders'
            ELSE '6+ orders' END                                        AS frequency_band,
       COUNT(*)                                                         AS customers,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)                 AS customer_share_pct,
       ROUND(100 * SUM(net_revenue) / SUM(SUM(net_revenue)) OVER (), 1) AS revenue_share_pct
FROM   v_customer_summary
WHERE  orders > 0
GROUP  BY CASE WHEN orders = 1 THEN '1 order'
               WHEN orders = 2 THEN '2 orders'
               WHEN orders BETWEEN 3 AND 5 THEN '3-5 orders'
               ELSE '6+ orders' END
ORDER  BY frequency_band;

PROMPT ### Q15 | Top 10 customers by lifetime revenue
-- Technique: NVL to show the company name for Business customers and the person's
-- name otherwise; DENSE_RANK by number of orders shows ties (equal order counts
-- share a rank and no rank number is skipped).
SELECT *
FROM  (SELECT cs.customer_id,
              NVL(c.company_name, c.first_name || ' ' || c.last_name)  AS customer_name,
              cs.customer_segment,
              cs.city_name,
              cs.orders,
              DENSE_RANK() OVER (ORDER BY cs.orders DESC)               AS order_count_rank,
              ROUND(cs.net_revenue)                                     AS lifetime_revenue_azn,
              ROUND(100 * RATIO_TO_REPORT(cs.net_revenue) OVER (), 2)   AS share_of_revenue_pct
       FROM   v_customer_summary cs
       JOIN   customers c ON c.customer_id = cs.customer_id
       WHERE  cs.orders > 0
       ORDER  BY cs.net_revenue DESC)
FETCH FIRST 10 ROWS ONLY;

PROMPT ### Q16 | Revenue concentration: customer deciles (Pareto)
-- Technique: NTILE(10) splits buyers into ten equal groups by revenue; a running
-- SUM() OVER (ORDER BY ...) gives the cumulative share.
WITH deciles AS (
    SELECT customer_id, net_revenue,
           NTILE(10) OVER (ORDER BY net_revenue DESC) AS decile
    FROM   v_customer_summary
    WHERE  orders > 0
)
SELECT decile,
       COUNT(*)                                                                         AS customers,
       ROUND(SUM(net_revenue))                                                          AS net_revenue_azn,
       ROUND(100 * SUM(net_revenue) / SUM(SUM(net_revenue)) OVER (), 1)                 AS revenue_share_pct,
       ROUND(100 * SUM(SUM(net_revenue)) OVER (ORDER BY decile) / SUM(SUM(net_revenue)) OVER (), 1) AS cumulative_share_pct
FROM   deciles
GROUP  BY decile
ORDER  BY decile;

PROMPT ### Q17 | Retention of new customers by first-purchase year (cohorts)
-- Only customers who signed up in 2023 or later, so "first purchase" really is
-- their first (older customers bought before the data starts).
-- Technique: two CTEs + COUNT(DISTINCT CASE ...) for each later year.
WITH first_purchase AS (
    SELECT sl.customer_id, MIN(sl.order_year) AS cohort_year
    FROM   v_sales_lines sl
    JOIN   customers c ON c.customer_id = sl.customer_id
    WHERE  sl.order_status = 'COMPLETED'
    AND    c.signup_date >= DATE '2023-01-01'
    GROUP  BY sl.customer_id
),
activity AS (
    SELECT DISTINCT customer_id, order_year
    FROM   v_sales_lines
    WHERE  order_status = 'COMPLETED'
)
-- Years after 2025 are not observed yet, so the CASE returns NULL (empty) for them, not 0.
SELECT f.cohort_year,
       COUNT(DISTINCT f.customer_id)                                                    AS new_customers,
       CASE WHEN f.cohort_year + 1 <= 2025 THEN
       ROUND(100 * COUNT(DISTINCT CASE WHEN a.order_year = f.cohort_year + 1 THEN a.customer_id END)
                 / COUNT(DISTINCT f.customer_id), 1) END                                AS bought_again_next_year_pct,
       CASE WHEN f.cohort_year + 2 <= 2025 THEN
       ROUND(100 * COUNT(DISTINCT CASE WHEN a.order_year = f.cohort_year + 2 THEN a.customer_id END)
                 / COUNT(DISTINCT f.customer_id), 1) END                                AS bought_in_year_2_pct
FROM   first_purchase f
JOIN   activity a ON a.customer_id = f.customer_id
GROUP  BY f.cohort_year
ORDER  BY f.cohort_year;

PROMPT ### Q18 | Days from first to second purchase, by segment
-- Technique: ROW_NUMBER numbers each customer's orders; LEAD reads the next order
-- date on the same customer's timeline. MEDIAN is robust to a few very long gaps.
WITH ordered AS (
    SELECT o.customer_id,
           c.customer_segment,
           o.order_date,
           ROW_NUMBER() OVER (PARTITION BY o.customer_id ORDER BY o.order_date, o.order_id) AS order_seq,
           LEAD(o.order_date) OVER (PARTITION BY o.customer_id ORDER BY o.order_date, o.order_id) AS next_order_date
    FROM   orders o
    JOIN   customers c ON c.customer_id = o.customer_id
    WHERE  o.order_status = 'COMPLETED'
)
SELECT customer_segment,
       COUNT(*)                                            AS customers_with_2nd_order,
       ROUND(MEDIAN(next_order_date - order_date))         AS median_days,
       ROUND(AVG(next_order_date - order_date))            AS average_days,
       ROUND(100 * AVG(CASE WHEN next_order_date - order_date <= 90 THEN 1 ELSE 0 END), 1) AS within_90_days_pct
FROM   ordered
WHERE  order_seq = 1
AND    next_order_date IS NOT NULL
GROUP  BY customer_segment;

PROMPT ### Q19 | RFM segmentation of buyers (recency, frequency, monetary)
-- Technique: NTILE(4) scores each dimension 1-4 (4 = best), then CASE assigns a
-- business-friendly segment. Recency is measured at 31 Dec 2025.
WITH scored AS (
    SELECT customer_id, days_since_last_order, orders, net_revenue,
           NTILE(4) OVER (ORDER BY days_since_last_order DESC) AS r_score,  -- recent = 4
           NTILE(4) OVER (ORDER BY orders)                     AS f_score,
           NTILE(4) OVER (ORDER BY net_revenue)                AS m_score
    FROM   v_customer_summary
    WHERE  orders > 0
),
segmented AS (
    SELECT s.*,
           CASE WHEN r_score = 4 AND f_score >= 3                  THEN '1 Champions'
                WHEN r_score >= 3 AND f_score >= 3                 THEN '2 Loyal'
                WHEN r_score >= 3 AND f_score <= 2                 THEN '3 Recent / promising'
                WHEN r_score = 2 AND (f_score >= 3 OR m_score >= 3) THEN '4 At risk (valuable)'
                WHEN r_score = 2                                   THEN '5 Cooling down'
                ELSE                                                    '6 Lost (no purchase for a long time)'
           END AS rfm_segment
    FROM   scored s
)
SELECT rfm_segment,
       COUNT(*)                                                       AS customers,
       ROUND(AVG(days_since_last_order))                              AS avg_days_since_last_order,
       ROUND(AVG(orders), 1)                                          AS avg_orders,
       ROUND(SUM(net_revenue))                                        AS lifetime_revenue_azn,
       ROUND(100 * RATIO_TO_REPORT(SUM(net_revenue)) OVER (), 1)      AS revenue_share_pct
FROM   segmented
GROUP  BY rfm_segment
ORDER  BY rfm_segment;

PROMPT ### Q20 | Registered customers who never bought, by sign-up year
-- Technique: anti-join. LEFT JOIN keeps every customer; WHERE o.order_id IS NULL
-- keeps only those with no matching completed order. (NOT EXISTS gives the same result.)
-- Note: customers who signed up in the last weeks of 2025 have had little time to buy.
WITH never_bought AS (
    SELECT c.customer_id, EXTRACT(YEAR FROM c.signup_date) AS signup_year
    FROM   customers c
    LEFT JOIN orders o ON o.customer_id = c.customer_id
                      AND o.order_status = 'COMPLETED'
    WHERE  o.order_id IS NULL
    AND    c.signup_date >= DATE '2023-01-01'
),
signups AS (
    SELECT EXTRACT(YEAR FROM signup_date) AS signup_year, COUNT(*) AS registered
    FROM   customers
    WHERE  signup_date >= DATE '2023-01-01'
    GROUP  BY EXTRACT(YEAR FROM signup_date)
)
SELECT s.signup_year,
       s.registered                                          AS registered_customers,
       COUNT(nb.customer_id)                                 AS never_bought,
       ROUND(100 * COUNT(nb.customer_id) / s.registered, 1)  AS never_bought_pct
FROM   signups s
LEFT JOIN never_bought nb ON nb.signup_year = s.signup_year
GROUP  BY s.signup_year, s.registered
ORDER  BY s.signup_year;
