-- Kestrel finance platform: roles, warehouses, database, cost guardrails, dbt service user.
-- Run once, top to bottom, as a user holding ACCOUNTADMIN (a trial account is fine).
--
-- Role model (least privilege, one job per role):
--   FINANCE_LOADER       writes bronze only (COPY INTO from the stage)
--   FINANCE_TRANSFORMER  reads bronze, owns silver/gold/reference (dbt runs as this)
--   FINANCE_ANALYST      reads gold through BI_WH (Power BI, ad hoc SQL)
--   FPA_AI_READER        reads gold only, for fpa-ai-toolkit and other AI consumers
-- Entity-level row security for country controllers is in 03_row_access_policy.sql.

------------------------------------------------------------------- roles
use role securityadmin;

create role if not exists FINANCE_LOADER      comment = 'Loads raw ledger extracts into KESTREL.BRONZE';
create role if not exists FINANCE_TRANSFORMER comment = 'dbt: bronze -> silver -> gold';
create role if not exists FINANCE_ANALYST     comment = 'Reads gold marts for reporting';
create role if not exists FPA_AI_READER       comment = 'Read-only gold access for AI applications';

-- custom roles roll up to SYSADMIN so admins can still manage the objects they create
grant role FINANCE_LOADER      to role sysadmin;
grant role FINANCE_TRANSFORMER to role sysadmin;
grant role FINANCE_ANALYST     to role sysadmin;
grant role FPA_AI_READER       to role sysadmin;

------------------------------------------------------------------- warehouses
use role sysadmin;

-- XSMALL is plenty for ~30k journal lines a month; resize TRANSFORM_WH, not the others,
-- if dbt runs get slow. 60s auto-suspend because finance workloads are bursty.
create warehouse if not exists LOAD_WH
    warehouse_size = 'XSMALL' auto_suspend = 60 auto_resume = true initially_suspended = true
    comment = 'COPY INTO only';
create warehouse if not exists TRANSFORM_WH
    warehouse_size = 'XSMALL' auto_suspend = 60 auto_resume = true initially_suspended = true
    comment = 'dbt builds';
create warehouse if not exists BI_WH
    warehouse_size = 'XSMALL' auto_suspend = 60 auto_resume = true initially_suspended = true
    comment = 'Power BI and AI readers';

------------------------------------------------------------------- database
create database if not exists KESTREL comment = 'Kestrel Group finance platform (synthetic data)';
create schema if not exists KESTREL.BRONZE comment = 'Raw extracts, all VARCHAR, append-only';
create schema if not exists KESTREL.GOVERNANCE comment = 'Access mappings and policies';

------------------------------------------------------------------- grants
grant usage on warehouse LOAD_WH      to role FINANCE_LOADER;
grant usage on warehouse TRANSFORM_WH to role FINANCE_TRANSFORMER;
grant usage on warehouse BI_WH        to role FINANCE_ANALYST;
grant usage on warehouse BI_WH        to role FPA_AI_READER;

grant usage on database KESTREL to role FINANCE_LOADER;
grant usage on database KESTREL to role FINANCE_TRANSFORMER;
grant usage on database KESTREL to role FINANCE_ANALYST;
grant usage on database KESTREL to role FPA_AI_READER;

-- loader: bronze only
grant usage, create table, create stage, create file format on schema KESTREL.BRONZE to role FINANCE_LOADER;

-- transformer: read bronze, create the silver/gold/reference schemas itself
grant usage on schema KESTREL.BRONZE to role FINANCE_TRANSFORMER;
grant select on all tables in schema KESTREL.BRONZE to role FINANCE_TRANSFORMER;
grant select on future tables in schema KESTREL.BRONZE to role FINANCE_TRANSFORMER;
grant create schema on database KESTREL to role FINANCE_TRANSFORMER;
grant usage on schema KESTREL.GOVERNANCE to role FINANCE_TRANSFORMER;

-- readers get schema usage here; object-level SELECT comes from dbt's `grants` config,
-- so a model that isn't declared for a role is never readable by it.
use role securityadmin;
grant usage on future schemas in database KESTREL to role FINANCE_ANALYST;
grant usage on future schemas in database KESTREL to role FPA_AI_READER;

------------------------------------------------------------------- cost guardrails
use role accountadmin;

create or replace resource monitor KESTREL_MONTHLY
    with credit_quota = 20
    frequency = monthly
    start_timestamp = immediately
    triggers
        on 75 percent do notify
        on 100 percent do suspend
        on 110 percent do suspend_immediate;

alter warehouse LOAD_WH      set resource_monitor = KESTREL_MONTHLY;
alter warehouse TRANSFORM_WH set resource_monitor = KESTREL_MONTHLY;
alter warehouse BI_WH        set resource_monitor = KESTREL_MONTHLY;

------------------------------------------------------------------- dbt service user (key-pair auth)
-- Generate a key pair locally first:
--   openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out rsa_key.p8 -nocrypt
--   openssl rsa -in rsa_key.p8 -pubout -out rsa_key.pub
-- Paste the body of rsa_key.pub (without the BEGIN/END lines) below.
use role useradmin;

create user if not exists DBT_KESTREL
    type = service
    default_role = FINANCE_TRANSFORMER
    default_warehouse = TRANSFORM_WH
    rsa_public_key = '<PASTE_PUBLIC_KEY_BODY>'
    comment = 'dbt runs for kestrel_finance';

use role securityadmin;
grant role FINANCE_TRANSFORMER to user DBT_KESTREL;

-- you, for loading and checking results
set me = current_user();
grant role FINANCE_LOADER  to user identifier($me);
grant role FINANCE_ANALYST to user identifier($me);
