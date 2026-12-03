-- =====================================================================
-- OLIST E-COMMERCE: WHY DON'T CUSTOMERS COME BACK?
-- Database: SQLite (DB Browser for SQLite)
--
-- SETUP: Import the Kaggle CSVs and name the tables like this:
--   olist_customers_dataset.csv              -> customers
--   olist_orders_dataset.csv                 -> orders
--   olist_order_items_dataset.csv            -> order_items
--   olist_order_payments_dataset.csv         -> payments
--   olist_order_reviews_dataset.csv          -> reviews
--   olist_products_dataset.csv               -> products
--   olist_sellers_dataset.csv                -> sellers
--   product_category_name_translation.csv    -> category_translation
--
-- NOTE: In DB Browser, tick "Treat empty values as NULL" when importing.
-- If you do not have product_category_name_translation.csv, import
-- data/category_translation.csv from this repo (same columns).
-- =====================================================================


-- ---------------------------------------------------------------------
-- SECTION 1: GET TO KNOW THE DATA
-- ---------------------------------------------------------------------

-- Q1. How many rows in each table? (sanity check after import)
SELECT 'customers' AS tbl, COUNT(*) AS n FROM customers
UNION ALL SELECT 'orders', COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL SELECT 'reviews', COUNT(*) FROM reviews
UNION ALL SELECT 'products', COUNT(*) FROM products
UNION ALL SELECT 'sellers', COUNT(*) FROM sellers;

-- Q2. How many orders per status?
SELECT order_status, COUNT(*) AS orders
FROM orders
GROUP BY order_status
ORDER BY orders DESC;

-- Q3. Date range of the data
SELECT MIN(order_purchase_timestamp) AS first_order,
       MAX(order_purchase_timestamp) AS last_order
FROM orders;


-- ---------------------------------------------------------------------
-- SECTION 2: BUSINESS OVERVIEW (for dashboard page 1)
-- ---------------------------------------------------------------------

-- Q4. Headline KPIs (delivered orders only)
SELECT COUNT(DISTINCT o.order_id)            AS total_orders,
       COUNT(DISTINCT c.customer_unique_id)  AS unique_customers,
       ROUND(SUM(oi.price), 2)               AS total_revenue,
       ROUND(SUM(oi.price) / COUNT(DISTINCT o.order_id), 2) AS avg_order_value
FROM orders o
JOIN customers c   ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered';

-- Q5. Monthly orders and revenue trend
SELECT strftime('%Y-%m', o.order_purchase_timestamp) AS month,
       COUNT(DISTINCT o.order_id) AS orders,
       ROUND(SUM(oi.price), 2)    AS revenue
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY month
ORDER BY month;

-- Q6. Top 10 product categories by revenue (English names)
SELECT COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category,
       COUNT(DISTINCT oi.order_id) AS orders,
       ROUND(SUM(oi.price), 2)     AS revenue
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN category_translation t ON p.product_category_name = t.product_category_name
GROUP BY category
ORDER BY revenue DESC
LIMIT 10;

-- Q7. Revenue by customer state
SELECT c.customer_state,
       COUNT(DISTINCT o.order_id) AS orders,
       ROUND(SUM(oi.price), 2)    AS revenue
FROM orders o
JOIN customers c    ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY revenue DESC;

-- Q8. Top 3 categories inside each of the top states (WINDOW FUNCTION: RANK)
WITH state_cat AS (
    SELECT c.customer_state AS state,
           COALESCE(t.product_category_name_english, 'unknown') AS category,
           SUM(oi.price) AS revenue
    FROM orders o
    JOIN customers c    ON o.customer_id = c.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    JOIN products p     ON oi.product_id = p.product_id
    LEFT JOIN category_translation t ON p.product_category_name = t.product_category_name
    WHERE o.order_status = 'delivered'
    GROUP BY state, category
),
ranked AS (
    SELECT *, RANK() OVER (PARTITION BY state ORDER BY revenue DESC) AS rnk
    FROM state_cat
)
SELECT state, category, ROUND(revenue, 2) AS revenue, rnk
FROM ranked
WHERE rnk <= 3
ORDER BY state, rnk;


-- ---------------------------------------------------------------------
-- SECTION 3: THE CORE PROBLEM - RETENTION
-- IMPORTANT: customer_id changes with every order in this dataset.
-- customer_unique_id is the real person. Always use customer_unique_id!
-- ---------------------------------------------------------------------

-- Q9. What % of customers bought only once vs came back?
WITH cust AS (
    SELECT c.customer_unique_id,
           COUNT(DISTINCT o.order_id) AS num_orders
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT COUNT(*)                                   AS total_customers,
       SUM(CASE WHEN num_orders = 1 THEN 1 ELSE 0 END) AS one_time_customers,
       SUM(CASE WHEN num_orders > 1 THEN 1 ELSE 0 END) AS repeat_customers,
       ROUND(100.0 * SUM(CASE WHEN num_orders > 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_rate_pct
FROM cust;

-- Q10. Monthly cohort retention
-- Cohort = month of a customer's first purchase.
-- month_offset = how many months later they bought again (0 = first purchase).
WITH ords AS (
    SELECT c.customer_unique_id AS uid,
           o.order_purchase_timestamp AS ts
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
first_purchase AS (
    SELECT uid, MIN(strftime('%Y-%m', ts)) AS cohort
    FROM ords
    GROUP BY uid
),
activity AS (
    SELECT o.uid,
           f.cohort,
           (CAST(strftime('%Y', o.ts) AS INT) - CAST(substr(f.cohort, 1, 4) AS INT)) * 12
         + (CAST(strftime('%m', o.ts) AS INT) - CAST(substr(f.cohort, 6, 2) AS INT)) AS month_offset
    FROM ords o
    JOIN first_purchase f ON o.uid = f.uid
)
SELECT cohort, month_offset, COUNT(DISTINCT uid) AS active_customers
FROM activity
GROUP BY cohort, month_offset
ORDER BY cohort, month_offset;

-- Q11. Which category of a customer's FIRST order leads to the most repeat buyers?
WITH ords AS (
    SELECT c.customer_unique_id AS uid, o.order_id, o.order_purchase_timestamp AS ts
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
ranked AS (
    SELECT uid, order_id, ts,
           ROW_NUMBER() OVER (PARTITION BY uid ORDER BY ts) AS rn,
           COUNT(*)      OVER (PARTITION BY uid)            AS total_orders
    FROM ords
),
first_order AS (
    SELECT * FROM ranked WHERE rn = 1
),
first_cat AS (
    SELECT fo.uid, fo.total_orders,
           COALESCE(t.product_category_name_english, 'unknown') AS category
    FROM first_order fo
    JOIN order_items oi ON fo.order_id = oi.order_id AND oi.order_item_id = 1
    JOIN products p     ON oi.product_id = p.product_id
    LEFT JOIN category_translation t ON p.product_category_name = t.product_category_name
)
SELECT category,
       COUNT(*) AS customers,
       ROUND(100.0 * SUM(CASE WHEN total_orders > 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_rate_pct
FROM first_cat
GROUP BY category
HAVING customers >= 200            -- ignore tiny categories
ORDER BY repeat_rate_pct DESC;


-- ---------------------------------------------------------------------
-- SECTION 4: THE ROOT CAUSE - DELIVERY AND REVIEWS
-- ---------------------------------------------------------------------

-- Q12. Delivery delay per order (positive = late, negative = early)
-- Delay in days = actual delivery date - promised delivery date
SELECT order_id,
       ROUND(julianday(order_delivered_customer_date)
           - julianday(order_estimated_delivery_date), 1) AS delay_days
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
LIMIT 20;

-- Q13. Overall late-delivery rate
SELECT COUNT(*) AS delivered_orders,
       SUM(CASE WHEN order_delivered_customer_date > order_estimated_delivery_date THEN 1 ELSE 0 END) AS late_orders,
       ROUND(100.0 * SUM(CASE WHEN order_delivered_customer_date > order_estimated_delivery_date THEN 1 ELSE 0 END)
             / COUNT(*), 2) AS late_rate_pct
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL;

-- Q14. *** KEY QUERY *** Does lateness hurt review scores?
-- Some orders have more than one review, so we average per order first.
WITH delay AS (
    SELECT order_id,
           julianday(order_delivered_customer_date) - julianday(order_estimated_delivery_date) AS delay_days
    FROM orders
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date IS NOT NULL
),
review AS (
    SELECT order_id, AVG(review_score) AS score
    FROM reviews
    GROUP BY order_id
)
SELECT CASE WHEN d.delay_days <= 0 THEN '1. On time or early'
            WHEN d.delay_days <= 3 THEN '2. 1-3 days late'
            WHEN d.delay_days <= 7 THEN '3. 4-7 days late'
            ELSE '4. 8+ days late' END AS delivery_bucket,
       COUNT(*)              AS orders,
       ROUND(AVG(r.score), 2) AS avg_review_score
FROM delay d
JOIN review r ON d.order_id = r.order_id
GROUP BY delivery_bucket
ORDER BY delivery_bucket;

-- Q15. *** KEY QUERY *** Do customers with a bad FIRST experience come back?
WITH ords AS (
    SELECT c.customer_unique_id AS uid, o.order_id, o.order_purchase_timestamp AS ts
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
ranked AS (
    SELECT uid, order_id,
           ROW_NUMBER() OVER (PARTITION BY uid ORDER BY ts) AS rn,
           COUNT(*)      OVER (PARTITION BY uid)            AS total_orders
    FROM ords
),
first_order AS (
    SELECT * FROM ranked WHERE rn = 1
),
review AS (
    SELECT order_id, AVG(review_score) AS score
    FROM reviews
    GROUP BY order_id
)
SELECT CASE WHEN r.score < 3 THEN '1. Low (1-2 stars)'
            WHEN r.score < 4 THEN '2. Medium (3 stars)'
            ELSE '3. High (4-5 stars)' END AS first_order_rating,
       COUNT(*) AS customers,
       ROUND(100.0 * SUM(CASE WHEN f.total_orders > 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_rate_pct
FROM first_order f
JOIN review r ON f.order_id = r.order_id
GROUP BY first_order_rating
ORDER BY first_order_rating;

-- Q16. Which states have the worst delivery performance?
SELECT c.customer_state,
       COUNT(*) AS delivered_orders,
       ROUND(100.0 * SUM(CASE WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date THEN 1 ELSE 0 END)
             / COUNT(*), 2) AS late_rate_pct,
       ROUND(AVG(julianday(o.order_delivered_customer_date) - julianday(o.order_purchase_timestamp)), 1) AS avg_delivery_days
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING delivered_orders >= 100
ORDER BY late_rate_pct DESC;

-- Q17. Worst sellers: high volume, high late rate, low reviews
WITH review AS (
    SELECT order_id, AVG(review_score) AS score FROM reviews GROUP BY order_id
),
seller_orders AS (
    SELECT DISTINCT oi.seller_id, o.order_id,
           CASE WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date THEN 1 ELSE 0 END AS is_late
    FROM order_items oi
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT so.seller_id,
       s.seller_state,
       COUNT(*)                         AS orders,
       ROUND(100.0 * SUM(so.is_late) / COUNT(*), 2) AS late_rate_pct,
       ROUND(AVG(r.score), 2)           AS avg_review
FROM seller_orders so
JOIN sellers s ON so.seller_id = s.seller_id
LEFT JOIN review r ON so.order_id = r.order_id
GROUP BY so.seller_id, s.seller_state
HAVING orders >= 50
ORDER BY late_rate_pct DESC
LIMIT 20;


-- ---------------------------------------------------------------------
-- SECTION 5: DEEPER QUESTIONS (added after seeing the first results)
-- ---------------------------------------------------------------------

-- Q18. How much more is a repeat customer worth?
WITH ords AS (
    SELECT c.customer_unique_id AS uid, o.order_id
    FROM orders o JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
per_cust AS (
    SELECT uid, COUNT(*) AS num_orders FROM ords GROUP BY uid
),
rev AS (
    SELECT o.uid, SUM(oi.price) AS revenue
    FROM ords o JOIN order_items oi ON o.order_id = oi.order_id
    GROUP BY o.uid
)
SELECT CASE WHEN p.num_orders > 1 THEN 'Repeat customers' ELSE 'One-time customers' END AS segment,
       COUNT(*) AS customers,
       ROUND(AVG(r.revenue), 2) AS avg_revenue_per_customer,
       ROUND(SUM(r.revenue), 2) AS total_revenue,
       ROUND(100.0 * SUM(r.revenue) / (SELECT SUM(revenue) FROM rev), 2) AS pct_of_revenue
FROM per_cust p JOIN rev r ON p.uid = r.uid
GROUP BY segment;

-- Q19. How long until a repeat customer buys again?
WITH ords AS (
    SELECT c.customer_unique_id AS uid, o.order_purchase_timestamp AS ts
    FROM orders o JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
ranked AS (
    SELECT uid, ts, ROW_NUMBER() OVER (PARTITION BY uid ORDER BY ts) AS rn FROM ords
),
gap AS (
    SELECT a.uid, julianday(b.ts) - julianday(a.ts) AS days_to_second
    FROM ranked a JOIN ranked b ON a.uid = b.uid AND a.rn = 1 AND b.rn = 2
)
SELECT CASE WHEN days_to_second < 1   THEN '1. Same day'
            WHEN days_to_second < 30  THEN '2. 1-29 days'
            WHEN days_to_second < 90  THEN '3. 30-89 days'
            WHEN days_to_second < 180 THEN '4. 90-179 days'
            ELSE '5. 180+ days' END AS time_to_second_order,
       COUNT(*) AS customers,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM gap), 1) AS pct_of_repeat_customers
FROM gap
GROUP BY time_to_second_order
ORDER BY time_to_second_order;

-- Q20. Does a late FIRST delivery reduce the chance of a second order?
WITH ords AS (
    SELECT c.customer_unique_id AS uid, o.order_purchase_timestamp AS ts,
           julianday(o.order_delivered_customer_date) - julianday(o.order_estimated_delivery_date) AS delay_days
    FROM orders o JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
),
ranked AS (
    SELECT uid, delay_days,
           ROW_NUMBER() OVER (PARTITION BY uid ORDER BY ts) AS rn,
           COUNT(*)      OVER (PARTITION BY uid)            AS total_orders
    FROM ords
)
SELECT CASE WHEN delay_days <= 0 THEN '1. On time or early'
            WHEN delay_days <= 7 THEN '2. 1-7 days late'
            ELSE '3. 8+ days late' END AS first_delivery,
       COUNT(*) AS customers,
       ROUND(100.0 * SUM(CASE WHEN total_orders > 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_rate_pct
FROM ranked
WHERE rn = 1
GROUP BY first_delivery
ORDER BY first_delivery;

-- Q21. Share of bad (1-2 star) reviews by delivery bucket
WITH delay AS (
    SELECT order_id,
           julianday(order_delivered_customer_date) - julianday(order_estimated_delivery_date) AS delay_days
    FROM orders
    WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
),
review AS (
    SELECT order_id, AVG(review_score) AS score FROM reviews GROUP BY order_id
)
SELECT CASE WHEN d.delay_days <= 0 THEN '1. On time or early'
            WHEN d.delay_days <= 3 THEN '2. 1-3 days late'
            WHEN d.delay_days <= 7 THEN '3. 4-7 days late'
            ELSE '4. 8+ days late' END AS delivery_bucket,
       COUNT(*) AS orders,
       ROUND(100.0 * SUM(CASE WHEN r.score < 3 THEN 1 ELSE 0 END) / COUNT(*), 1) AS bad_review_pct
FROM delay d JOIN review r ON d.order_id = r.order_id
GROUP BY delivery_bucket
ORDER BY delivery_bucket;

-- Q22. How much of all bad reviews come from late orders?
WITH delay AS (
    SELECT order_id,
           julianday(order_delivered_customer_date) - julianday(order_estimated_delivery_date) AS delay_days
    FROM orders
    WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
),
review AS (
    SELECT order_id, AVG(review_score) AS score FROM reviews GROUP BY order_id
)
SELECT COUNT(*) AS reviewed_orders,
       ROUND(100.0 * SUM(CASE WHEN d.delay_days > 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS late_share_of_orders_pct,
       SUM(CASE WHEN r.score < 3 THEN 1 ELSE 0 END) AS bad_reviews,
       ROUND(100.0 * SUM(CASE WHEN r.score < 3 AND d.delay_days > 0 THEN 1 ELSE 0 END)
             / SUM(CASE WHEN r.score < 3 THEN 1 ELSE 0 END), 1) AS late_share_of_bad_reviews_pct
FROM delay d JOIN review r ON d.order_id = r.order_id;

-- Q23. Late rate vs average review by state (states with 300+ delivered orders)
WITH delay AS (
    SELECT o.order_id, c.customer_state AS state,
           julianday(o.order_delivered_customer_date) - julianday(o.order_estimated_delivery_date) AS delay_days
    FROM orders o JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
),
review AS (
    SELECT order_id, AVG(review_score) AS score FROM reviews GROUP BY order_id
)
SELECT d.state,
       COUNT(*) AS delivered_orders,
       ROUND(100.0 * SUM(CASE WHEN d.delay_days > 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS late_rate_pct,
       ROUND(AVG(r.score), 2) AS avg_review
FROM delay d LEFT JOIN review r ON d.order_id = r.order_id
GROUP BY d.state
HAVING delivered_orders >= 300
ORDER BY late_rate_pct DESC;

-- Q24. Repeat rate using only customers with 13+ months of follow-up
-- (data ends Oct 2018, so recent customers have had little time to return)
WITH ords AS (
    SELECT c.customer_unique_id AS uid, o.order_purchase_timestamp AS ts
    FROM orders o JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
per_cust AS (
    SELECT uid, MIN(ts) AS first_ts, COUNT(*) AS num_orders FROM ords GROUP BY uid
)
SELECT COUNT(*) AS customers,
       SUM(CASE WHEN num_orders > 1 THEN 1 ELSE 0 END) AS repeat_customers,
       ROUND(100.0 * SUM(CASE WHEN num_orders > 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_rate_pct
FROM per_cust
WHERE first_ts < '2017-09-01';
