-- Signed-amount ledgers (UK, NL, CH): already debit positive, just different names.
select
    company                             as entity,
    journal_id                          as doc_id,
    cast(line as integer)               as line_no,
    cast("date" as date)                as posting_date,
    trim(gl_account)                    as local_account,
    gl_name                             as local_account_name,
    cast(amount as decimal(18, 2))      as amount_local,
    narrative                           as description,
    nullif(trim(ic_partner), '')        as partner_entity,
    _source_file,
    _loaded_at
from {{ source('bronze', 'signed_journal') }}
