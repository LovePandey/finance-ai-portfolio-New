-- Holding's fee income per subsidiary vs that subsidiary's fee expense, both in EUR.
-- A break means one side hasn't booked, or booked a different amount.

with income as (
    select partner_entity as subsidiary, period_month, -sum(amount_eur) as holding_income_eur
    from {{ ref('int_journal_eur') }}
    where group_account = '4900'
    group by 1, 2
),

expense as (
    select entity as subsidiary, period_month, sum(amount_eur) as subsidiary_expense_eur
    from {{ ref('int_journal_eur') }}
    where group_account = '7950'
    group by 1, 2
)

select
    coalesce(i.subsidiary, x.subsidiary)                                as subsidiary,
    coalesce(i.period_month, x.period_month)                            as period_month,
    coalesce(i.holding_income_eur, 0)                                   as holding_income_eur,
    coalesce(x.subsidiary_expense_eur, 0)                               as subsidiary_expense_eur,
    coalesce(i.holding_income_eur, 0) - coalesce(x.subsidiary_expense_eur, 0) as difference_eur,
    case
        when abs(coalesce(i.holding_income_eur, 0) - coalesce(x.subsidiary_expense_eur, 0))
             <= {{ var('ic_tolerance_eur') }} then 'matched'
        when x.subsidiary is null then 'expense_missing'
        when i.subsidiary is null then 'income_missing'
        else 'amount_mismatch'
    end                                                                 as status
from income i
full outer join expense x
    on  i.subsidiary = x.subsidiary
    and i.period_month = x.period_month
