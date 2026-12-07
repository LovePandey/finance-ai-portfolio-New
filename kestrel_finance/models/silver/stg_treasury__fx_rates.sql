select
    currency,
    {{ period_to_date('period') }}              as period_month,
    cast(avg_rate as decimal(18, 6))            as avg_rate,
    cast(closing_rate as decimal(18, 6))        as closing_rate
from {{ source('bronze', 'fx_rates') }}
