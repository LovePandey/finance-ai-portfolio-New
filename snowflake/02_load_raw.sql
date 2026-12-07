-- Bronze load: land every extract as delivered (all VARCHAR) plus load metadata.
-- Same contract as scripts/load_duckdb.py, so the dbt project runs unchanged on both.
--
-- 1. Upload the files (from the repo root, with the Snowflake CLI):
--      snow stage copy data/raw/ @KESTREL.BRONZE.RAW_STAGE --role FINANCE_LOADER
--    Upload the re-delivery file after the main DATEV file, as it would arrive in real life.
-- 2. Run this script as FINANCE_LOADER.

use role FINANCE_LOADER;
use warehouse LOAD_WH;
use schema KESTREL.BRONZE;

create file format if not exists FF_DATEV
    type = csv field_delimiter = ';' skip_header = 1
    field_optionally_enclosed_by = '"' encoding = 'UTF8';

create file format if not exists FF_CSV
    type = csv field_delimiter = ',' skip_header = 1
    field_optionally_enclosed_by = '"' encoding = 'UTF8';

create stage if not exists RAW_STAGE comment = 'Ledger, budget and FX extracts';

create table if not exists DATEV_JOURNAL (
    mandant varchar, belegfeld1 varchar, zeile varchar, belegdatum varchar, konto varchar,
    kontobezeichnung varchar, umsatz varchar, soll_haben varchar, buchungstext varchar,
    partner varchar, _source_file varchar, _loaded_at timestamp_ntz
);
create table if not exists DC_JOURNAL (
    entity varchar, doc_id varchar, line_no varchar, posting_date varchar, account varchar,
    account_name varchar, debit varchar, credit varchar, description varchar,
    partner_entity varchar, currency varchar, _source_file varchar, _loaded_at timestamp_ntz
);
create table if not exists SIGNED_JOURNAL (
    company varchar, journal_id varchar, line varchar, "date" varchar, gl_account varchar,
    gl_name varchar, amount varchar, narrative varchar, ic_partner varchar, ccy varchar,
    _source_file varchar, _loaded_at timestamp_ntz
);
create table if not exists BUDGET (
    entity varchar, period varchar, group_account varchar, amount_eur varchar,
    _source_file varchar, _loaded_at timestamp_ntz
);
create table if not exists FX_RATES (
    currency varchar, period varchar, avg_rate varchar, closing_rate varchar,
    _source_file varchar, _loaded_at timestamp_ntz
);

-- COPY INTO remembers which files it has loaded, so re-running this is safe:
-- only new files land. _loaded_at is the file's upload time.
copy into DATEV_JOURNAL from (
    select $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, metadata$filename, metadata$file_last_modified
    from @RAW_STAGE
) pattern = '.*datev_journal_.*[.]csv.*' file_format = (format_name = 'FF_DATEV');

copy into DC_JOURNAL from (
    select $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, metadata$filename, metadata$file_last_modified
    from @RAW_STAGE
) pattern = '.*dc_journal.*[.]csv.*' file_format = (format_name = 'FF_CSV');

copy into SIGNED_JOURNAL from (
    select $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, metadata$filename, metadata$file_last_modified
    from @RAW_STAGE
) pattern = '.*signed_journal.*[.]csv.*' file_format = (format_name = 'FF_CSV');

copy into BUDGET from (
    select $1, $2, $3, $4, metadata$filename, metadata$file_last_modified
    from @RAW_STAGE
) pattern = '.*budget.*[.]csv.*' file_format = (format_name = 'FF_CSV');

copy into FX_RATES from (
    select $1, $2, $3, $4, metadata$filename, metadata$file_last_modified
    from @RAW_STAGE
) pattern = '.*fx_rates.*[.]csv.*' file_format = (format_name = 'FF_CSV');

-- expect: 10,580 / 9,932 / 10,036 / 4,788 / 108
select 'datev' t, count(*) from DATEV_JOURNAL union all
select 'dc', count(*) from DC_JOURNAL union all
select 'signed', count(*) from SIGNED_JOURNAL union all
select 'budget', count(*) from BUDGET union all
select 'fx', count(*) from FX_RATES;
