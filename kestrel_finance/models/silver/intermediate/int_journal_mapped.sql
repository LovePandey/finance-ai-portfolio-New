-- Group account valid on the posting date. Mapping is per chart (DE01, DE02, AT01 share SKR04).
-- Unmapped lines go to 9999 and show up in audit_unmapped_accounts.

select
    j.*,
    e.local_chart,
    e.currency,
    coalesce(m.group_account, '9999')       as group_account,
    m.group_account is not null             as is_mapped
from {{ ref('int_journal_lines') }} j
join {{ ref('entities') }} e
    on j.entity = e.entity
left join {{ ref('coa_mapping') }} m
    on  m.local_chart = e.local_chart
    and m.local_account = j.local_account
    and j.posting_date >= m.valid_from
    and j.posting_date <= coalesce(m.valid_to, cast('9999-12-31' as date))
