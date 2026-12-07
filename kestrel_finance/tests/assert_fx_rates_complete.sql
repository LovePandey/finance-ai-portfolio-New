-- Every non-EUR currency needs a rate for every month it has postings in.
select distinct j.currency, j.period_month
from {{ ref('int_journal_mapped') }} j
left join {{ ref('stg_treasury__fx_rates') }} fx
    on fx.currency = j.currency and fx.period_month = j.period_month
where j.currency <> 'EUR' and fx.avg_rate is null
