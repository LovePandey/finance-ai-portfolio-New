-- Group P&L by month. Intercompany management fees are eliminated: they're income in
-- the holding and expense in the subsidiaries, so at group level they don't exist.
-- Any mismatch between the two sides shows up in ic_reconciliation, not here.

select
    g.period_month,
    g.group_account,
    a.group_account_name,
    g.pl_line,
    sum(g.pl_amount_eur)        as pl_amount_eur,
    count(distinct g.entity)    as entities_reporting
from {{ ref('fct_gl_monthly') }} g
join {{ ref('group_accounts') }} a
    on g.group_account = a.group_account
where not g.is_intercompany
group by 1, 2, 3, 4
