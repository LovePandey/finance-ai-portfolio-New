-- Every document nets to zero in local currency. If not, the extract is truncated or
-- staging dropped a line.
select entity, doc_id, sum(amount_local) as imbalance
from {{ ref('int_journal_lines') }}
group by 1, 2
having abs(sum(amount_local)) > 0.005
