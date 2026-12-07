-- One local account may map to only one group account on any given day.
select a.local_chart, a.local_account, a.valid_from, b.valid_from as overlapping_from
from {{ ref('coa_mapping') }} a
join {{ ref('coa_mapping') }} b
    on  a.local_chart = b.local_chart
    and a.local_account = b.local_account
    and a.valid_from < b.valid_from
    and coalesce(a.valid_to, cast('9999-12-31' as date)) >= b.valid_from
