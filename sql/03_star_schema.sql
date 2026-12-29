-- Phase 4: star schema views for Power BI.
-- A view is a saved query. It stores no data and does not change the tables.
--
-- FACT tables hold events and numbers. DIMENSION tables describe them.
--   fact_items  = one row per item sold    (revenue, orders, customers)
--   fact_orders = one row per order        (delivery and reviews)
-- There are two facts because an order can have many items. If the delivery and review
-- values were counted per item, orders with more items would count more than once.

USE olist;

CREATE OR REPLACE VIEW dim_customer AS
SELECT customer_id, customer_unique_id, customer_city, customer_state
FROM customers;

CREATE OR REPLACE VIEW dim_product AS
SELECT product_id, product_category_name_english AS category
FROM products;

CREATE OR REPLACE VIEW dim_seller AS
SELECT seller_id, seller_city, seller_state
FROM sellers;

-- is_late is 1 or 0, and NULL when the order has no delivery to measure.
-- LEFT JOIN keeps the orders that have no review.
CREATE OR REPLACE VIEW fact_orders AS
SELECT
    o.order_id,
    o.customer_id,
    DATE(o.order_purchase_timestamp) AS purchase_date,
    o.order_status,
    CASE
        WHEN o.order_status <> 'delivered' OR o.order_delivered_customer_date IS NULL THEN NULL
        WHEN DATE(o.order_delivered_customer_date) > o.order_estimated_delivery_date THEN 1
        ELSE 0
    END AS is_late,
    CASE
        WHEN o.order_status <> 'delivered' OR o.order_delivered_customer_date IS NULL THEN NULL
        WHEN DATEDIFF(o.order_delivered_customer_date, o.order_estimated_delivery_date) <= 0 THEN '1. On time or early'
        WHEN DATEDIFF(o.order_delivered_customer_date, o.order_estimated_delivery_date) <= 3 THEN '2. 1-3 days late'
        WHEN DATEDIFF(o.order_delivered_customer_date, o.order_estimated_delivery_date) <= 7 THEN '3. 4-7 days late'
        ELSE '4. 8+ days late'
    END AS delivery_group,
    r.review_score
FROM orders AS o
LEFT JOIN reviews AS r ON r.order_id = o.order_id;

-- Order details are copied onto each item, so the two fact tables never need to be joined.
-- order_review_score repeats for every item of an order, so never average it directly.
CREATE OR REPLACE VIEW fact_items AS
SELECT
    i.order_id,
    i.order_item_id,
    i.product_id,
    i.seller_id,
    o.customer_id,
    c.customer_unique_id,
    DATE(o.order_purchase_timestamp) AS purchase_date,
    o.order_status,
    i.price,
    i.freight_value,
    r.review_score AS order_review_score
FROM items AS i
JOIN orders AS o ON o.order_id = i.order_id
JOIN customers AS c ON c.customer_id = o.customer_id
LEFT JOIN reviews AS r ON r.order_id = i.order_id;
