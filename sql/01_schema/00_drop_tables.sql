-- =====================================================================
-- 00_drop_tables.sql - removes all project objects so the build can be re-run.
-- Run as CASPIAN. Children are dropped before parents; errors for objects
-- that do not exist yet are ignored.
-- =====================================================================
BEGIN
    FOR o IN (SELECT 'VIEW' AS kind, view_name AS name, 0 AS ord FROM user_views
              UNION ALL
              SELECT 'TABLE', table_name, 1 FROM user_tables
              WHERE table_name IN ('SALES_TARGETS', 'PRODUCT_RETURNS', 'PAYMENTS', 'ORDER_ITEMS', 'ORDERS', 'CUSTOMERS',
                                   'EMPLOYEES', 'STORES', 'PRODUCTS', 'SUBCATEGORIES', 'CATEGORIES', 'CITIES', 'REGIONS')
              ORDER BY 3)
    LOOP
        EXECUTE IMMEDIATE 'DROP ' || o.kind || ' ' || o.name || CASE o.kind WHEN 'TABLE' THEN ' CASCADE CONSTRAINTS PURGE' END;
    END LOOP;
END;
/
PROMPT Existing project objects dropped.
