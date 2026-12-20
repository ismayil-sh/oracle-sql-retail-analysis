-- SQL*Loader control file: products (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE products
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    product_id,
    sku,
    product_name,
    subcategory_id,
    list_price,
    unit_cost,
    launch_date DATE "YYYY-MM-DD",
    discontinued_date DATE "YYYY-MM-DD"
)
