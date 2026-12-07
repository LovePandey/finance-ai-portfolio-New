-- Every document must net to zero in local currency. If one doesn't, the extract is
-- truncated or a line was dropped in staging; either way nothing downstream is trustworthy.
select entity, doc_id, sum(amount_local) as imbalance
from {{ ref('int_journal_lines') }}
group by 1, 2
having abs(sum(amount_local)) > 0.005
