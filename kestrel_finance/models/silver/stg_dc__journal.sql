-- Debit/credit ledgers (FR, ES, RO). Exactly one side should be non-zero; a line with
-- both is a source error and is caught by assert_one_sided_dc_lines.
select
    entity,
    doc_id,
    cast(line_no as integer)                                        as line_no,
    cast(posting_date as date)                                      as posting_date,
    trim(account)                                                   as local_account,
    account_name                                                    as local_account_name,
    cast(debit as decimal(18, 2)) - cast(credit as decimal(18, 2))  as amount_local,
    description,
    nullif(trim(partner_entity), '')                                as partner_entity,
    _source_file,
    _loaded_at
from {{ source('bronze', 'dc_journal') }}
