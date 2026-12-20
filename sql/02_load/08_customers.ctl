-- SQL*Loader control file: customers (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE customers
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    customer_id,
    first_name,
    last_name,
    company_name,
    gender,
    birth_date DATE "YYYY-MM-DD",
    city_id,
    customer_segment,
    signup_date DATE "YYYY-MM-DD"
)
