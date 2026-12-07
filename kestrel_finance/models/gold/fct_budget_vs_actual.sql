-- Management view consumed by fpa-ai-toolkit and Power BI. Column names and types
-- are a contract: change them and the build fails before any consumer breaks.
-- Intercompany is excluded (it eliminates at group level); suspense is kept so
-- unmapped spend stays visible against a zero budget.

with actual as (
    select entity, period_month, group_account, sum(pl_amount_eur) as actual
    from {{ ref('fct_gl_monthly') }}
    where not is_intercompany
    group by 1, 2, 3
),

budget as (
    select b.entity, b.period_month, b.group_account, b.budget_eur as budget
    from {{ ref('stg_planning__budget') }} b
    join {{ ref('group_accounts') }} a
        on b.group_account = a.group_account
    where not a.is_intercompany
),

joined as (
    select
        coalesce(a.entity, b.entity)                    as entity,
        coalesce(a.period_month, b.period_month)        as period_month,
        coalesce(a.group_account, b.group_account)      as group_account,
        coalesce(b.budget, 0)                           as budget,
        coalesce(a.actual, 0)                           as actual
    from actual a
    full outer join budget b
        on  a.entity = b.entity
        and a.period_month = b.period_month
        and a.group_account = b.group_account
)

select
    cast(j.entity as varchar)                           as entity,
    cast(e.entity_name as varchar)                      as entity_name,
    cast(j.group_account as varchar)                    as account,
    cast(ga.group_account_name as varchar)              as account_name,
    cast(ga.pl_line as varchar)                         as pl_line,
    cast(j.period_month as date)                        as period,
    cast(j.budget as decimal(18, 2))                    as budget,
    cast(j.actual as decimal(18, 2))                    as actual
from joined j
join {{ ref('entities') }} e
    on j.entity = e.entity
join {{ ref('group_accounts') }} ga
    on j.group_account = ga.group_account
