-- SQL*Loader control file: orders (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE orders
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    order_id,
    customer_id,
    store_id,
    employee_id,
    order_date DATE "YYYY-MM-DD",
    order_status
)
