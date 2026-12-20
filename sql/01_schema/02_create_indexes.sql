-- =====================================================================
-- 02_create_indexes.sql
-- Oracle creates indexes for PRIMARY KEY and UNIQUE constraints, but NOT for
-- foreign keys. Indexing the foreign-key columns used in joins keeps the
-- analysis queries fast and avoids table locks when a parent row is deleted.
-- (order_items.order_id is already the leading column of UQ_ITEMS_LINE.)
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE
CREATE INDEX ix_orders_customer      ON orders (customer_id);
CREATE INDEX ix_orders_store_date    ON orders (store_id, order_date);
CREATE INDEX ix_orders_employee      ON orders (employee_id);
CREATE INDEX ix_items_product        ON order_items (product_id);
CREATE INDEX ix_payments_order       ON payments (order_id);
CREATE INDEX ix_returns_item         ON product_returns (order_item_id);
CREATE INDEX ix_customers_city       ON customers (city_id);
CREATE INDEX ix_employees_store      ON employees (store_id);
CREATE INDEX ix_employees_manager    ON employees (manager_id);
CREATE INDEX ix_products_subcategory ON products (subcategory_id);
PROMPT 10 indexes created.
