-- Phase 3: create the olist database and its 9 tables.
-- sql/load_data.py runs this file for you. It can also be run in MySQL Workbench.
-- WARNING: it deletes and rebuilds these 9 tables each time, so it is safe to re-run
-- but should only be used on the olist database.
--
-- PRIMARY KEY = the column(s) that identify one row. MySQL refuses duplicates.
-- FOREIGN KEY = the value must exist in the parent table. MySQL refuses orphan rows.

CREATE DATABASE IF NOT EXISTS olist CHARACTER SET utf8mb4;
USE olist;

-- Drop child tables first, because they point to the parent tables.
DROP TABLE IF EXISTS reviews;
DROP TABLE IF EXISTS payments;
DROP TABLE IF EXISTS items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS translation;
DROP TABLE IF EXISTS customers;
DROP TABLE IF EXISTS sellers;
DROP TABLE IF EXISTS geolocation;

-- ---------- Parent tables ----------

-- Zip codes are CHAR, not INT, so 01037 keeps its first zero.
CREATE TABLE geolocation (
    geolocation_zip_code_prefix CHAR(5) PRIMARY KEY,
    geolocation_city            VARCHAR(100) NOT NULL,
    geolocation_state           CHAR(2) NOT NULL,
    geolocation_lat             DECIMAL(9, 6),
    geolocation_lng             DECIMAL(9, 6)
);

-- There is no foreign key from zip code to geolocation, because some customer and
-- seller zips are missing there. A foreign key would reject those real customers.
CREATE TABLE customers (
    customer_id              CHAR(32) PRIMARY KEY,   -- new for every order
    customer_unique_id       CHAR(32) NOT NULL,      -- the real person
    customer_zip_code_prefix CHAR(5) NOT NULL,
    customer_city            VARCHAR(100) NOT NULL,
    customer_state           CHAR(2) NOT NULL,
    INDEX idx_customer_unique (customer_unique_id)
);

CREATE TABLE sellers (
    seller_id              CHAR(32) PRIMARY KEY,
    seller_zip_code_prefix CHAR(5) NOT NULL,
    seller_city            VARCHAR(100) NOT NULL,
    seller_state           CHAR(2) NOT NULL
);

CREATE TABLE translation (
    product_category_name         VARCHAR(100) PRIMARY KEY,
    product_category_name_english VARCHAR(100) NOT NULL
);

CREATE TABLE products (
    product_id                    CHAR(32) PRIMARY KEY,
    product_category_name         VARCHAR(100) NOT NULL,
    product_name_length           INT,
    product_description_length    INT,
    product_photos_qty            INT,
    product_weight_g              INT,
    product_length_cm             INT,
    product_height_cm             INT,
    product_width_cm              INT,
    product_category_name_english VARCHAR(100) NOT NULL,
    FOREIGN KEY (product_category_name) REFERENCES translation (product_category_name)
);

-- ---------- Orders: the centre of the model ----------

-- Three dates allow NULL (blank), because the step may not have happened yet.
CREATE TABLE orders (
    order_id                      CHAR(32) PRIMARY KEY,
    customer_id                   CHAR(32) NOT NULL,
    order_status                  VARCHAR(20) NOT NULL,
    order_purchase_timestamp      DATETIME NOT NULL,
    order_approved_at             DATETIME,
    order_delivered_carrier_date  DATETIME,
    order_delivered_customer_date DATETIME,
    order_estimated_delivery_date DATE NOT NULL,
    INDEX idx_purchase (order_purchase_timestamp),
    FOREIGN KEY (customer_id) REFERENCES customers (customer_id)
);

-- ---------- Child tables: these can have many rows per order ----------

-- Money is DECIMAL, which is exact. FLOAT can add small rounding errors.
CREATE TABLE items (
    order_id            CHAR(32) NOT NULL,
    order_item_id       INT NOT NULL,               -- 1, 2, 3... inside one order
    product_id          CHAR(32) NOT NULL,
    seller_id           CHAR(32) NOT NULL,
    shipping_limit_date DATETIME NOT NULL,
    price               DECIMAL(10, 2) NOT NULL,
    freight_value       DECIMAL(10, 2) NOT NULL,
    PRIMARY KEY (order_id, order_item_id),
    FOREIGN KEY (order_id) REFERENCES orders (order_id),
    FOREIGN KEY (product_id) REFERENCES products (product_id),
    FOREIGN KEY (seller_id) REFERENCES sellers (seller_id)
);

CREATE TABLE payments (
    order_id             CHAR(32) NOT NULL,
    payment_sequential   INT NOT NULL,
    payment_type         VARCHAR(20) NOT NULL,
    payment_installments INT NOT NULL,
    payment_value        DECIMAL(10, 2) NOT NULL,
    PRIMARY KEY (order_id, payment_sequential),
    FOREIGN KEY (order_id) REFERENCES orders (order_id)
);

-- Phase 2 kept one review per order, so order_id can be the primary key.
CREATE TABLE reviews (
    review_id               CHAR(32) NOT NULL,
    order_id                CHAR(32) PRIMARY KEY,
    review_score            INT NOT NULL,
    review_comment_title    VARCHAR(255),
    review_comment_message  TEXT,
    review_creation_date    DATETIME NOT NULL,
    review_answer_timestamp DATETIME NOT NULL,
    FOREIGN KEY (order_id) REFERENCES orders (order_id)
);
