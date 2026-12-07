-- Local account -> group account, using the mapping that was valid on the posting date.
-- Mapping is keyed by chart, not entity: DE01, DE02 and AT01 share SKR04.
-- Anything unmapped goes to suspense (9999) so totals still reconcile, and
-- audit_unmapped_accounts lists it for the close checklist.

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
