-- SQL*Loader control file: product_returns (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE product_returns
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    return_id,
    order_item_id,
    return_date DATE "YYYY-MM-DD",
    quantity_returned,
    return_reason,
    refund_amount
)
