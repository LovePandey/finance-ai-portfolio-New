-- Local accounts with postings but no group mapping on the posting date.
-- Empty is the goal; anything here is parked in suspense (9999) until mapped.

select
    entity,
    local_chart,
    local_account,
    max(local_account_name)     as local_account_name,
    min(posting_date)           as first_posting,
    max(posting_date)           as last_posting,
    count(*)                    as line_count,
    sum(amount_eur)             as amount_eur
from {{ ref('int_journal_eur') }}
where not is_mapped
group by 1, 2, 3
