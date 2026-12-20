-- SQL*Loader control file: payments (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE payments
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    payment_id,
    order_id,
    payment_date DATE "YYYY-MM-DD",
    payment_method,
    amount,
    installment_months
)
