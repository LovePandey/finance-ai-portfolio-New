-- Budget arrives at group-account level. Pre-2025 the UK budgeted cloud inside software,
-- which produces two rows for the same key, so aggregate rather than assume uniqueness.
select
    entity,
    {{ period_to_date('period') }}                  as period_month,
    group_account,
    sum(cast(amount_eur as decimal(18, 2)))         as budget_eur
from {{ source('bronze', 'budget') }}
group by 1, 2, 3
