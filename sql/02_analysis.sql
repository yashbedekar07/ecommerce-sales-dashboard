-- Phase 3: answer the 8 business questions, from basic SQL to window functions.
-- There are 9 queries, because the late delivery question is split into Q1 and Q2.
-- Run sql/load_data.py first. In MySQL Workbench, click inside a query and press Ctrl+Enter.
--
-- Definitions used everywhere
--   Revenue  = SUM(items.price) of DELIVERED orders. Freight is not included.
--   Customer = customer_unique_id (the person). customer_id is new for every order.
--   Late     = delivered on a later DATE than estimated. The time of day is ignored,
--              so an order that arrives on the promised day is on time.

USE olist;

-- =====================================================================
-- CHECK A. Which months have complete data?
-- Skills: SELECT, GROUP BY, COUNT DISTINCT, CASE
-- A normal month has orders on almost every day. Months with orders on fewer
-- than 25 different days are flagged and left out of the trends (Q7 and Q8).
-- =====================================================================
SELECT
    DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS order_month,
    COUNT(*) AS orders,
    COUNT(DISTINCT DATE(order_purchase_timestamp)) AS days_with_orders,
    CASE
        WHEN COUNT(DISTINCT DATE(order_purchase_timestamp)) >= 25 THEN 'complete'
        ELSE 'INCOMPLETE'
    END AS month_status
FROM orders
GROUP BY order_month
ORDER BY order_month;

-- =====================================================================
-- CHECK B. Proof that a careless join double-counts revenue
-- Skills: subquery, JOIN
-- An order with 2 payments repeats each of its items twice after the join.
-- To avoid this, the queries below never join items to payments, and they
-- reduce items to one row per order before using reviews.
-- =====================================================================
SELECT
    (SELECT SUM(price) FROM items) AS correct_total,
    (SELECT SUM(i.price)
     FROM items AS i
     JOIN payments AS p ON p.order_id = i.order_id) AS double_counted_total;

-- =====================================================================
-- Q1. What percentage of delivered orders arrive late?
-- Skills: SELECT, WHERE, CASE, SUM
-- CASE gives 1 to a late order and 0 to the others, so the SUM counts late orders.
-- =====================================================================
SELECT
    COUNT(*) AS delivered_orders,
    SUM(CASE WHEN DATE(order_delivered_customer_date) > order_estimated_delivery_date
             THEN 1 ELSE 0 END) AS late_orders,
    ROUND(100.0 * SUM(CASE WHEN DATE(order_delivered_customer_date) > order_estimated_delivery_date
                           THEN 1 ELSE 0 END) / COUNT(*), 2) AS late_pct
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL;   -- skips the 8 delivered orders with no date

-- =====================================================================
-- Q2. Which states have the highest late delivery percentage?
-- Skills: JOIN, GROUP BY, HAVING
-- WHERE filters rows before grouping. HAVING filters groups after it.
-- States with fewer than 100 orders are left out, because their % is not reliable.
-- =====================================================================
SELECT
    c.customer_state,
    COUNT(*) AS delivered_orders,
    ROUND(100.0 * SUM(CASE WHEN DATE(o.order_delivered_customer_date) > o.order_estimated_delivery_date
                           THEN 1 ELSE 0 END) / COUNT(*), 2) AS late_pct
FROM orders AS o
JOIN customers AS c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(*) >= 100
ORDER BY late_pct DESC
LIMIT 10;

-- =====================================================================
-- Q3. Which product categories bring in the most revenue?
-- Skills: joining 3 tables, window function for the share of the total
-- Safe from double-counting: each item has exactly one order and one product.
-- SUM(SUM(i.price)) OVER () adds up all the groups to give the grand total.
-- =====================================================================
SELECT
    p.product_category_name_english AS category,
    COUNT(*) AS items_sold,
    SUM(i.price) AS revenue,
    ROUND(100.0 * SUM(i.price) / SUM(SUM(i.price)) OVER (), 2) AS revenue_pct
FROM items AS i
JOIN orders AS o ON o.order_id = i.order_id
JOIN products AS p ON p.product_id = i.product_id
WHERE o.order_status = 'delivered'
GROUP BY p.product_category_name_english
ORDER BY revenue DESC
LIMIT 10;

-- =====================================================================
-- Q4. Which states have the most customers and revenue?
-- Skills: joining 3 tables, COUNT DISTINCT
-- The join repeats an order for each item, so customers and orders must be
-- counted with DISTINCT. A person who ordered from two states counts in both.
-- =====================================================================
SELECT
    c.customer_state,
    COUNT(DISTINCT c.customer_unique_id) AS customers,
    COUNT(DISTINCT o.order_id) AS orders,
    SUM(i.price) AS revenue
FROM orders AS o
JOIN customers AS c ON c.customer_id = o.customer_id
JOIN items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY revenue DESC
LIMIT 10;

-- =====================================================================
-- Q5. What share of customers buy again?
-- Skills: CTE (WITH), a named temporary result that makes a query easier to read
-- Step 1: count the orders of each person. Step 2: summarize those people.
-- =====================================================================
WITH orders_per_customer AS (
    SELECT
        c.customer_unique_id,
        COUNT(*) AS orders
    FROM orders AS o
    JOIN customers AS c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    COUNT(*) AS customers,
    SUM(CASE WHEN orders >= 2 THEN 1 ELSE 0 END) AS repeat_customers,
    ROUND(100.0 * SUM(CASE WHEN orders >= 2 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_pct
FROM orders_per_customer;

-- =====================================================================
-- Q6. Do late orders get lower review scores?
-- Skills: CTE, DATEDIFF, CASE to build groups
-- Safe join: orders and reviews both have one row per order.
-- This shows a link, not proof that lateness is the only cause of low scores.
-- =====================================================================
WITH delivery AS (
    SELECT
        order_id,
        DATEDIFF(order_delivered_customer_date, order_estimated_delivery_date) AS days_late
    FROM orders
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date IS NOT NULL
)
SELECT
    CASE
        WHEN d.days_late <= 0 THEN '1. On time or early'
        WHEN d.days_late <= 3 THEN '2. 1-3 days late'
        WHEN d.days_late <= 7 THEN '3. 4-7 days late'
        ELSE '4. 8+ days late'
    END AS delivery_group,
    COUNT(*) AS reviewed_orders,
    ROUND(AVG(r.review_score), 2) AS avg_review_score
FROM delivery AS d
JOIN reviews AS r ON r.order_id = d.order_id
GROUP BY delivery_group
ORDER BY delivery_group;

-- =====================================================================
-- Q7. What is the average order value (AOV), and how does it change?
-- Skills: two CTEs, joining CTEs
-- AOV = revenue / number of orders. Items are first reduced to one row per
-- order. Only the complete months from CHECK A are used.
-- =====================================================================
WITH complete_months AS (
    SELECT DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS order_month
    FROM orders
    GROUP BY order_month
    HAVING COUNT(DISTINCT DATE(order_purchase_timestamp)) >= 25
),
order_revenue AS (
    SELECT
        o.order_id,
        DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS order_month,
        SUM(i.price) AS revenue
    FROM orders AS o
    JOIN items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY o.order_id, order_month
)
SELECT
    r.order_month,
    COUNT(*) AS orders,
    ROUND(AVG(r.revenue), 2) AS aov
FROM order_revenue AS r
JOIN complete_months AS m ON m.order_month = r.order_month
GROUP BY r.order_month
ORDER BY r.order_month;

-- =====================================================================
-- Q8. How does monthly revenue change (month-over-month growth)?
-- Skills: CTEs plus the window functions LAG and SUM OVER
-- LAG reads the value from the previous row, here the previous month.
-- The first month has no previous month, so its growth is NULL.
-- =====================================================================
WITH complete_months AS (
    SELECT DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS order_month
    FROM orders
    GROUP BY order_month
    HAVING COUNT(DISTINCT DATE(order_purchase_timestamp)) >= 25
),
monthly AS (
    SELECT
        DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS order_month,
        COUNT(DISTINCT o.order_id) AS orders,
        SUM(i.price) AS revenue
    FROM orders AS o
    JOIN items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY order_month
)
SELECT
    t.order_month,
    t.orders,
    t.revenue,
    ROUND(100.0 * (t.revenue - LAG(t.revenue) OVER (ORDER BY t.order_month))
          / LAG(t.revenue) OVER (ORDER BY t.order_month), 2) AS mom_growth_pct,
    SUM(t.revenue) OVER (ORDER BY t.order_month) AS running_revenue
FROM monthly AS t
JOIN complete_months AS m ON m.order_month = t.order_month
ORDER BY t.order_month;

-- =====================================================================
-- Q9. Which categories have the lowest review scores?
-- Skills: CTE with DISTINCT, HAVING, window function RANK
-- DISTINCT gives one row per order and category, so an order with 5 items of the
-- same category counts its review once. Only categories with 100+ reviews are ranked.
-- =====================================================================
WITH order_categories AS (
    SELECT DISTINCT
        i.order_id,
        p.product_category_name_english AS category
    FROM items AS i
    JOIN orders AS o ON o.order_id = i.order_id
    JOIN products AS p ON p.product_id = i.product_id
    WHERE o.order_status = 'delivered'
)
SELECT
    RANK() OVER (ORDER BY AVG(r.review_score)) AS worst_rank,
    oc.category,
    COUNT(*) AS reviews,
    ROUND(AVG(r.review_score), 2) AS avg_review_score
FROM order_categories AS oc
JOIN reviews AS r ON r.order_id = oc.order_id
GROUP BY oc.category
HAVING COUNT(*) >= 100
ORDER BY worst_rank
LIMIT 10;
