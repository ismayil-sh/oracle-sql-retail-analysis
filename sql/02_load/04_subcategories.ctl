-- SQL*Loader control file: subcategories (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE subcategories
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    subcategory_id,
    category_id,
    subcategory_name
)
