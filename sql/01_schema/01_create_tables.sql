-- =====================================================================
-- 01_create_tables.sql  -  Caspian Lane Retail operational database
-- Run as CASPIAN. Tables are created parent-first so every foreign key
-- points at a table that already exists.
--
-- Design notes
--  * Surrogate numeric keys (NUMBER) for every table; natural keys such as
--    SKU or (order_id, line_number) are protected with UNIQUE constraints.
--  * Money is NUMBER(12,2); discount is a fraction 0-0.5 (0.15 = 15%).
--  * Prices and costs are stored on ORDER_ITEMS at the moment of sale, so a
--    later price change never rewrites history.
--  * Business rules that involve one row are CHECK constraints; rules that
--    involve several tables are tested in sql/03_data_quality.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE

-- ---------- geography ----------
CREATE TABLE regions (
    region_id       NUMBER(3)     CONSTRAINT pk_regions PRIMARY KEY,
    region_name     VARCHAR2(40)  NOT NULL CONSTRAINT uq_regions_name UNIQUE
);

CREATE TABLE cities (
    city_id         NUMBER(4)     CONSTRAINT pk_cities PRIMARY KEY,
    city_name       VARCHAR2(40)  NOT NULL CONSTRAINT uq_cities_name UNIQUE,
    region_id       NUMBER(3)     NOT NULL CONSTRAINT fk_cities_region REFERENCES regions (region_id)
);

-- ---------- product catalogue ----------
CREATE TABLE categories (
    category_id     NUMBER(3)     CONSTRAINT pk_categories PRIMARY KEY,
    category_name   VARCHAR2(40)  NOT NULL CONSTRAINT uq_categories_name UNIQUE
);

CREATE TABLE subcategories (
    subcategory_id   NUMBER(4)    CONSTRAINT pk_subcategories PRIMARY KEY,
    category_id      NUMBER(3)    NOT NULL CONSTRAINT fk_subcat_category REFERENCES categories (category_id),
    subcategory_name VARCHAR2(40) NOT NULL,
    CONSTRAINT uq_subcat_name UNIQUE (category_id, subcategory_name)
);

CREATE TABLE products (
    product_id        NUMBER(6)     CONSTRAINT pk_products PRIMARY KEY,
    sku               VARCHAR2(12)  NOT NULL CONSTRAINT uq_products_sku UNIQUE,
    product_name      VARCHAR2(80)  NOT NULL,
    subcategory_id    NUMBER(4)     NOT NULL CONSTRAINT fk_products_subcat REFERENCES subcategories (subcategory_id),
    list_price        NUMBER(10,2)  NOT NULL CONSTRAINT ck_products_price CHECK (list_price > 0),
    unit_cost         NUMBER(10,2)  NOT NULL CONSTRAINT ck_products_cost CHECK (unit_cost > 0),
    launch_date       DATE          NOT NULL,
    discontinued_date DATE,
    CONSTRAINT ck_products_dates CHECK (discontinued_date IS NULL OR discontinued_date >= launch_date)
);

-- ---------- stores and staff ----------
CREATE TABLE stores (
    store_id        NUMBER(4)     CONSTRAINT pk_stores PRIMARY KEY,
    store_name      VARCHAR2(60)  NOT NULL CONSTRAINT uq_stores_name UNIQUE,
    store_type      VARCHAR2(10)  NOT NULL CONSTRAINT ck_stores_type CHECK (store_type IN ('PHYSICAL', 'ONLINE')),
    sales_channel   VARCHAR2(20)  NOT NULL CONSTRAINT ck_stores_channel CHECK (sales_channel IN ('In-Store', 'Website', 'Mobile App', 'Marketplace')),
    city_id         NUMBER(4)     CONSTRAINT fk_stores_city REFERENCES cities (city_id),
    open_date       DATE          NOT NULL,
    close_date      DATE,
    floor_area_sqm  NUMBER(6),
    -- a physical store has an address, an online channel does not
    CONSTRAINT ck_stores_city CHECK ((store_type = 'PHYSICAL' AND city_id IS NOT NULL)
                                  OR (store_type = 'ONLINE'   AND city_id IS NULL)),
    CONSTRAINT ck_stores_dates CHECK (close_date IS NULL OR close_date > open_date)
);

CREATE TABLE employees (
    employee_id      NUMBER(6)     CONSTRAINT pk_employees PRIMARY KEY,
    first_name       VARCHAR2(40)  NOT NULL,
    last_name        VARCHAR2(40)  NOT NULL,
    job_title        VARCHAR2(30)  NOT NULL CONSTRAINT ck_employees_title
                     CHECK (job_title IN ('Head of Retail', 'Store Manager', 'Senior Sales Associate', 'Sales Associate')),
    store_id         NUMBER(4)     CONSTRAINT fk_employees_store REFERENCES stores (store_id),     -- NULL = head office
    manager_id       NUMBER(6)     CONSTRAINT fk_employees_manager REFERENCES employees (employee_id),
    hire_date        DATE          NOT NULL,
    termination_date DATE,
    CONSTRAINT ck_employees_dates CHECK (termination_date IS NULL OR termination_date >= hire_date)
);

-- ---------- customers ----------
CREATE TABLE customers (
    customer_id      NUMBER(8)     CONSTRAINT pk_customers PRIMARY KEY,
    first_name       VARCHAR2(40)  NOT NULL,
    last_name        VARCHAR2(40)  NOT NULL,
    company_name     VARCHAR2(80),
    gender           CHAR(1)       CONSTRAINT ck_customers_gender CHECK (gender IN ('M', 'F')),
    birth_date       DATE,
    city_id          NUMBER(4)     NOT NULL CONSTRAINT fk_customers_city REFERENCES cities (city_id),
    customer_segment VARCHAR2(10)  NOT NULL CONSTRAINT ck_customers_segment CHECK (customer_segment IN ('Retail', 'Business')),
    signup_date      DATE          NOT NULL,
    -- business customers are companies (first/last name = contact person)
    CONSTRAINT ck_customers_company CHECK ((customer_segment = 'Business' AND company_name IS NOT NULL)
                                        OR (customer_segment = 'Retail'   AND company_name IS NULL))
);

-- ---------- sales ----------
CREATE TABLE orders (
    order_id         NUMBER(10)    CONSTRAINT pk_orders PRIMARY KEY,
    customer_id      NUMBER(8)     NOT NULL CONSTRAINT fk_orders_customer REFERENCES customers (customer_id),
    store_id         NUMBER(4)     NOT NULL CONSTRAINT fk_orders_store REFERENCES stores (store_id),
    employee_id      NUMBER(6)     CONSTRAINT fk_orders_employee REFERENCES employees (employee_id),   -- NULL for online orders
    order_date       DATE          NOT NULL,
    order_status     VARCHAR2(10)  NOT NULL CONSTRAINT ck_orders_status CHECK (order_status IN ('COMPLETED', 'CANCELLED'))
);

CREATE TABLE order_items (
    order_item_id    NUMBER(12)    CONSTRAINT pk_order_items PRIMARY KEY,
    order_id         NUMBER(10)    NOT NULL CONSTRAINT fk_items_order REFERENCES orders (order_id),
    line_number      NUMBER(3)     NOT NULL,
    product_id       NUMBER(6)     NOT NULL CONSTRAINT fk_items_product REFERENCES products (product_id),
    quantity         NUMBER(5)     NOT NULL CONSTRAINT ck_items_qty CHECK (quantity > 0),
    unit_price       NUMBER(10,2)  NOT NULL CONSTRAINT ck_items_price CHECK (unit_price > 0),
    discount_pct     NUMBER(4,3)   DEFAULT 0 NOT NULL CONSTRAINT ck_items_discount CHECK (discount_pct BETWEEN 0 AND 0.5),
    unit_cost        NUMBER(10,2)  NOT NULL CONSTRAINT ck_items_cost CHECK (unit_cost >= 0),
    CONSTRAINT uq_items_line UNIQUE (order_id, line_number)
);

CREATE TABLE payments (
    payment_id         NUMBER(12)    CONSTRAINT pk_payments PRIMARY KEY,
    order_id           NUMBER(10)    NOT NULL CONSTRAINT fk_payments_order REFERENCES orders (order_id),
    payment_date       DATE          NOT NULL,
    payment_method     VARCHAR2(20)  NOT NULL CONSTRAINT ck_payments_method CHECK (payment_method IN
                       ('Cash', 'Debit Card', 'Credit Card', 'Installment Card', 'Mobile Wallet', 'Cash on Delivery', 'Bank Transfer', 'Gift Card')),
    amount             NUMBER(12,2)  NOT NULL CONSTRAINT ck_payments_amount CHECK (amount > 0),
    installment_months NUMBER(2)     CONSTRAINT ck_payments_months CHECK (installment_months IN (3, 6, 12, 18)),
    CONSTRAINT ck_payments_installment CHECK (payment_method = 'Installment Card' OR installment_months IS NULL)
);

CREATE TABLE product_returns (
    return_id          NUMBER(10)    CONSTRAINT pk_returns PRIMARY KEY,
    order_item_id      NUMBER(12)    NOT NULL CONSTRAINT fk_returns_item REFERENCES order_items (order_item_id),
    return_date        DATE          NOT NULL,
    quantity_returned  NUMBER(5)     NOT NULL CONSTRAINT ck_returns_qty CHECK (quantity_returned > 0),
    return_reason      VARCHAR2(30)  NOT NULL CONSTRAINT ck_returns_reason CHECK (return_reason IN
                       ('Defective', 'Damaged in delivery', 'Not as described', 'Wrong item', 'Changed mind')),
    refund_amount      NUMBER(12,2)  NOT NULL CONSTRAINT ck_returns_refund CHECK (refund_amount >= 0)
);

CREATE TABLE sales_targets (
    store_id        NUMBER(4)     NOT NULL CONSTRAINT fk_targets_store REFERENCES stores (store_id),
    target_month    DATE          NOT NULL,
    revenue_target  NUMBER(12,2)  NOT NULL CONSTRAINT ck_targets_amount CHECK (revenue_target > 0),
    CONSTRAINT pk_sales_targets PRIMARY KEY (store_id, target_month),
    CONSTRAINT ck_targets_month CHECK (target_month = TRUNC(target_month, 'MM'))   -- always the 1st of a month
);

-- ---------- documentation stored in the data dictionary ----------
COMMENT ON TABLE  orders                   IS 'One row per customer order (basket). Revenue KPIs use COMPLETED orders only.';
COMMENT ON COLUMN orders.employee_id       IS 'Sales associate who served the order; NULL for online channels.';
COMMENT ON TABLE  order_items              IS 'Order lines. Price, discount and unit cost are captured at the moment of sale.';
COMMENT ON COLUMN order_items.discount_pct IS 'Discount as a fraction of the list price (0.15 = 15%).';
COMMENT ON TABLE  payments                 IS 'Payments for completed orders. An order can be split over several payments (e.g. gift card + card).';
COMMENT ON TABLE  product_returns          IS 'Item-level returns, including partial returns of a line.';
COMMENT ON TABLE  sales_targets            IS 'Monthly net-revenue target per store, set by management before the year starts.';
COMMENT ON COLUMN customers.company_name   IS 'Company name for Business customers; NULL for Retail customers.';
COMMENT ON COLUMN customers.birth_date     IS 'Optional: not collected for Business customers, sometimes missing for Retail.';
COMMENT ON COLUMN products.list_price      IS 'Current (latest) list price. Historical prices are on ORDER_ITEMS.';

PROMPT 13 tables created.
