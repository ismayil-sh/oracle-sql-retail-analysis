-- SQL*Loader control file: order_items (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE order_items
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    order_item_id,
    order_id,
    line_number,
    product_id,
    quantity,
    unit_price,
    discount_pct,
    unit_cost
)
