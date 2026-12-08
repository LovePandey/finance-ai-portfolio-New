-- Group P&L with intercompany fees eliminated. Breaks show up in ic_reconciliation.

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
