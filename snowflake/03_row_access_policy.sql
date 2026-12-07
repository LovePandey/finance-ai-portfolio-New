-- Entity-level row security: a country controller sees only their entities.
-- Group roles (transformer, group FP&A analysts, AI reader) see everything.
-- dbt attaches the policy after every rebuild (macro apply_entity_row_policy),
-- so a full refresh can't quietly drop it.

use role securityadmin;
create role if not exists CONTROLLER_DACH comment = 'Country controller: DE01, DE02, AT01';
create role if not exists CONTROLLER_WEST comment = 'Country controller: FR01, ES01, UK01, NL01';
grant role CONTROLLER_DACH to role sysadmin;
grant role CONTROLLER_WEST to role sysadmin;
grant usage on warehouse BI_WH to role CONTROLLER_DACH;
grant usage on warehouse BI_WH to role CONTROLLER_WEST;
grant role FINANCE_ANALYST to role CONTROLLER_DACH;  -- inherits gold SELECT; the policy narrows rows
grant role FINANCE_ANALYST to role CONTROLLER_WEST;

use role sysadmin;
create table if not exists KESTREL.GOVERNANCE.ENTITY_ACCESS (role_name varchar, entity varchar);
truncate table KESTREL.GOVERNANCE.ENTITY_ACCESS;
insert into KESTREL.GOVERNANCE.ENTITY_ACCESS values
    ('CONTROLLER_DACH', 'DE01'), ('CONTROLLER_DACH', 'DE02'), ('CONTROLLER_DACH', 'AT01'),
    ('CONTROLLER_WEST', 'FR01'), ('CONTROLLER_WEST', 'ES01'),
    ('CONTROLLER_WEST', 'UK01'), ('CONTROLLER_WEST', 'NL01');

create or replace row access policy KESTREL.GOVERNANCE.ENTITY_RAP
as (entity varchar) returns boolean ->
    current_role() in ('SYSADMIN', 'FINANCE_TRANSFORMER', 'FINANCE_ANALYST', 'FPA_AI_READER')
    or exists (
        select 1 from KESTREL.GOVERNANCE.ENTITY_ACCESS a
        where a.role_name = current_role() and a.entity = entity
    );

-- dbt (FINANCE_TRANSFORMER) needs to attach it to the tables it rebuilds
grant apply on row access policy KESTREL.GOVERNANCE.ENTITY_RAP to role FINANCE_TRANSFORMER;

-- check after a dbt run:
--   use role CONTROLLER_DACH; select distinct entity from KESTREL.GOLD.FCT_BUDGET_VS_ACTUAL;  -- 3 rows
