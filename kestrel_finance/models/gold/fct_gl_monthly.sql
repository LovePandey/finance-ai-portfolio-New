-- Entity x group account x month, P&L only. pl_amount_eur is in natural sign:
-- revenue and costs both positive, which is how finance reads a P&L.

select
    entity,
    period_month,
    group_account,
    pl_line,
    is_intercompany,
    currency,
    sum(amount_local)                                           as amount_local,
    sum(amount_eur)                                             as amount_eur,
    sum(case when normal_balance = 'credit' then -amount_eur
             else amount_eur end)                               as pl_amount_eur,
    count(*)                                                    as line_count,
    max(case when is_mapped then 0 else 1 end) = 1              as has_unmapped_lines
from {{ ref('int_journal_eur') }}
where statement = 'PL'
group by 1, 2, 3, 4, 5, 6
