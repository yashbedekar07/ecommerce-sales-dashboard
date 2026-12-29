-- Phase 4: the numbers the Power BI dashboard should show.
-- The results are listed in powerbi/build_guide.md. Run 03_star_schema.sql first.

USE olist;

-- CHECK 1. Rows imported into Power BI
SELECT 'dim_customer' AS table_name, COUNT(*) AS row_count FROM dim_customer
UNION ALL SELECT 'dim_product', COUNT(*) FROM dim_product
UNION ALL SELECT 'dim_seller', COUNT(*) FROM dim_seller
UNION ALL SELECT 'fact_items', COUNT(*) FROM fact_items
UNION ALL SELECT 'fact_orders', COUNT(*) FROM fact_orders;

-- CHECK 2. Sales cards, for each year and in total (ROLLUP adds the total row)
WITH sales AS (
    SELECT YEAR(purchase_date) AS order_year, order_id, customer_unique_id, price
    FROM fact_items
    WHERE order_status = 'delivered'
)
SELECT
    COALESCE(order_year, 'All') AS period,
    SUM(price) AS revenue,
    COUNT(DISTINCT order_id) AS orders,
    ROUND(SUM(price) / COUNT(DISTINCT order_id), 2) AS aov,
    COUNT(DISTINCT customer_unique_id) AS customers
FROM sales
GROUP BY order_year WITH ROLLUP;

-- CHECK 3. Delivery and review cards, for each year and in total
WITH deliveries AS (
    SELECT YEAR(purchase_date) AS order_year, is_late, review_score
    FROM fact_orders
    WHERE order_status = 'delivered'
)
SELECT
    COALESCE(order_year, 'All') AS period,
    COUNT(is_late) AS orders_with_delivery_date,
    SUM(is_late) AS late_orders,
    ROUND(100.0 * SUM(is_late) / COUNT(is_late), 2) AS late_pct,
    ROUND(AVG(review_score), 2) AS avg_review_score
FROM deliveries
GROUP BY order_year WITH ROLLUP;

-- CHECK 4. Repeat customers
WITH per_customer AS (
    SELECT customer_unique_id, COUNT(DISTINCT order_id) AS orders
    FROM fact_items
    WHERE order_status = 'delivered'
    GROUP BY customer_unique_id
)
SELECT
    SUM(CASE WHEN orders >= 2 THEN 1 ELSE 0 END) AS repeat_customers,
    ROUND(100.0 * SUM(CASE WHEN orders >= 2 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_pct
FROM per_customer;

-- CHECK 5. Monthly sales, complete months only
WITH monthly AS (
    SELECT
        DATE_FORMAT(purchase_date, '%Y-%m') AS order_month,
        SUM(price) AS revenue,
        COUNT(DISTINCT order_id) AS orders
    FROM fact_items
    WHERE order_status = 'delivered'
      AND purchase_date BETWEEN '2017-01-01' AND '2018-08-31'
    GROUP BY order_month
)
SELECT
    order_month,
    revenue,
    orders,
    ROUND(revenue / orders, 2) AS aov,
    ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY order_month))
          / LAG(revenue) OVER (ORDER BY order_month), 2) AS mom_growth_pct
FROM monthly
ORDER BY order_month;

-- CHECK 6. Monthly late delivery % and review score, complete months only
SELECT
    DATE_FORMAT(purchase_date, '%Y-%m') AS order_month,
    ROUND(100.0 * SUM(is_late) / COUNT(is_late), 2) AS late_pct,
    ROUND(AVG(review_score), 2) AS avg_review_score
FROM fact_orders
WHERE order_status = 'delivered'
  AND purchase_date BETWEEN '2017-01-01' AND '2018-08-31'
GROUP BY order_month
ORDER BY order_month;

-- CHECK 7. Top 10 categories by revenue
SELECT
    p.category,
    SUM(f.price) AS revenue,
    ROUND(100.0 * SUM(f.price) / SUM(SUM(f.price)) OVER (), 2) AS revenue_share_pct
FROM fact_items AS f
JOIN dim_product AS p ON p.product_id = f.product_id
WHERE f.order_status = 'delivered'
GROUP BY p.category
ORDER BY revenue DESC
LIMIT 10;

-- CHECK 8. Top 10 states by revenue
SELECT
    c.customer_state,
    SUM(f.price) AS revenue,
    COUNT(DISTINCT f.customer_unique_id) AS customers
FROM fact_items AS f
JOIN dim_customer AS c ON c.customer_id = f.customer_id
WHERE f.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY revenue DESC
LIMIT 10;

-- CHECK 9. Top 10 states by late delivery %, at least 100 orders
SELECT
    c.customer_state,
    COUNT(f.is_late) AS orders_with_delivery_date,
    ROUND(100.0 * SUM(f.is_late) / COUNT(f.is_late), 2) AS late_pct
FROM fact_orders AS f
JOIN dim_customer AS c ON c.customer_id = f.customer_id
GROUP BY c.customer_state
HAVING COUNT(f.is_late) >= 100
ORDER BY late_pct DESC
LIMIT 10;

-- CHECK 10. Review score by delivery group
SELECT
    delivery_group,
    COUNT(review_score) AS reviews,
    ROUND(AVG(review_score), 2) AS avg_review_score
FROM fact_orders
WHERE delivery_group IS NOT NULL
GROUP BY delivery_group
ORDER BY delivery_group;

-- CHECK 11. Ten lowest-rated categories, at least 100 reviews
WITH order_categories AS (
    SELECT DISTINCT f.order_id, p.category, f.order_review_score
    FROM fact_items AS f
    JOIN dim_product AS p ON p.product_id = f.product_id
    WHERE f.order_status = 'delivered'
)
SELECT
    category,
    COUNT(order_review_score) AS reviews,
    ROUND(AVG(order_review_score), 2) AS avg_review_score
FROM order_categories
GROUP BY category
HAVING COUNT(order_review_score) >= 100
ORDER BY AVG(order_review_score)
LIMIT 10;
