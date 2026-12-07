{{
    config(
        materialized='incremental',
        unique_key=['entity', 'doc_id', 'line_no'],
        incremental_strategy='delete+insert',
    )
}}
-- One journal-line table for all nine entities, whatever the source format.
-- Re-delivered extracts replace earlier copies of the same line: latest load wins.

with unioned as (
    select * from {{ ref('stg_datev__journal') }}
    union all
    select * from {{ ref('stg_dc__journal') }}
    union all
    select * from {{ ref('stg_signed__journal') }}
)

select
    entity,
    doc_id,
    line_no,
    posting_date,
    cast(date_trunc('month', posting_date) as date)     as period_month,
    local_account,
    local_account_name,
    amount_local,
    description,
    partner_entity,
    _source_file,
    _loaded_at
from unioned
{% if is_incremental() %}
where _loaded_at > (select max(_loaded_at) from {{ this }})
{% endif %}
qualify row_number() over (
    partition by entity, doc_id, line_no
    order by _loaded_at desc, _source_file desc
) = 1
