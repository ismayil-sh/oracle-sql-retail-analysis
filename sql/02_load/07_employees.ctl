-- SQL*Loader control file: employees (data file is passed on the command line by load_data.ps1)
OPTIONS (SKIP=1, ERRORS=0)
LOAD DATA
CHARACTERSET UTF8
APPEND INTO TABLE employees
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    employee_id,
    first_name,
    last_name,
    job_title,
    store_id,
    manager_id,
    hire_date DATE "YYYY-MM-DD",
    termination_date DATE "YYYY-MM-DD"
)
