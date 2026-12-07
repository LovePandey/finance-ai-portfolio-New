-- The P&L mart must hold exactly the P&L in the translated journal, to the cent,
-- per entity and month. Catches fan-out from bad joins and silently dropped rows.
with silver as (
    select entity, period_month, sum(amount_eur) as eur
    from {{ ref('int_journal_eur') }}
    where statement = 'PL'
    group by 1, 2
),
gold as (
    select entity, period_month, sum(amount_eur) as eur
    from {{ ref('fct_gl_monthly') }}
    group by 1, 2
)
select s.entity, s.period_month, s.eur as silver_eur, g.eur as gold_eur
from silver s
full outer join gold g using (entity, period_month)
where coalesce(s.eur, 0) <> coalesce(g.eur, 0)
