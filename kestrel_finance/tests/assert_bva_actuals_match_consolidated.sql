-- Management BvA (IC excluded) summed over entities must equal the consolidated P&L.
with bva as (
    select period, sum(actual) as actual from {{ ref('fct_budget_vs_actual') }} group by 1
),
cons as (
    select period_month as period, sum(pl_amount_eur) as actual
    from {{ ref('fct_pnl_consolidated') }} group by 1
)
select b.period, b.actual as bva_actual, c.actual as consolidated_actual
from bva b
full outer join cons c using (period)
where abs(coalesce(b.actual, 0) - coalesce(c.actual, 0)) > 0.01
