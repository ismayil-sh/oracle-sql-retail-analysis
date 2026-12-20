-- SQL*Loader control file: sales_targets (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE sales_targets
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    store_id,
    target_month DATE "YYYY-MM-DD",
    revenue_target
)
