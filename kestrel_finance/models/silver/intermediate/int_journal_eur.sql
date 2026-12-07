-- Translate to EUR. P&L lines at the monthly average rate, balance sheet at the
-- closing rate (IAS 21). Rates are local currency units per EUR.

select
    j.*,
    a.statement,
    a.pl_line,
    a.normal_balance,
    a.is_intercompany,
    case when j.currency = 'EUR' then 1
         when a.statement = 'PL' then fx.avg_rate
         else fx.closing_rate
    end                                         as fx_rate,
    cast(j.amount_local / case when j.currency = 'EUR' then 1
                               when a.statement = 'PL' then fx.avg_rate
                               else fx.closing_rate end
         as decimal(18, 2))                     as amount_eur
from {{ ref('int_journal_mapped') }} j
join {{ ref('group_accounts') }} a
    on j.group_account = a.group_account
left join {{ ref('stg_treasury__fx_rates') }} fx
    on  fx.currency = j.currency
    and fx.period_month = j.period_month
