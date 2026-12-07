-- Debit/credit ledgers: a line with both sides filled is a source error.
select entity, doc_id, line_no
from {{ source('bronze', 'dc_journal') }}
where cast(debit as decimal(18, 2)) <> 0 and cast(credit as decimal(18, 2)) <> 0
