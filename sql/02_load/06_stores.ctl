-- SQL*Loader control file: stores (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE stores
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    store_id,
    store_name,
    store_type,
    sales_channel,
    city_id,
    open_date DATE "YYYY-MM-DD",
    close_date DATE "YYYY-MM-DD",
    floor_area_sqm
)
