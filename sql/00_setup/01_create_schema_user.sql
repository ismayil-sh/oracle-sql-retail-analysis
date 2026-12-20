-- =====================================================================
-- 01_create_schema_user.sql
-- Creates the CASPIAN schema (database user) in the pluggable database.
-- Run ONCE as an administrator, e.g.:
--     sqlplus / as sysdba @sql/00_setup/01_create_schema_user.sql
-- You are asked for a password; it is never stored in this repository.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE
SET VERIFY OFF
ALTER SESSION SET CONTAINER = XEPDB1;

ACCEPT caspian_password CHAR PROMPT 'Password for the new CASPIAN user: ' HIDE

CREATE USER caspian IDENTIFIED BY "&caspian_password"
    DEFAULT TABLESPACE users
    QUOTA UNLIMITED ON users;

-- only the privileges the project needs
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW TO caspian;

PROMPT User CASPIAN created in XEPDB1.
EXIT
