-- What the platform costs and where. ACCOUNT_USAGE lags by up to ~3 hours.
use role accountadmin;

-- credits per warehouse per day, last 30 days
select
    warehouse_name,
    date_trunc('day', start_time)            as day,
    round(sum(credits_used), 3)              as credits
from snowflake.account_usage.warehouse_metering_history
where start_time >= dateadd(day, -30, current_timestamp())
  and warehouse_name in ('LOAD_WH', 'TRANSFORM_WH', 'BI_WH')
group by 1, 2
order by 2 desc, 1;

-- slowest dbt models in the last 7 days (dbt sets query_tag from profiles.yml)
select
    regexp_substr(query_text, 'KESTREL\\.[A-Z_]+\\.[A-Z_]+', 1, 1, 'i')   as object,
    count(*)                                                            as runs,
    round(avg(total_elapsed_time) / 1000, 1)                            as avg_seconds,
    round(sum(bytes_scanned) / power(1024, 2), 1)                       as mb_scanned
from snowflake.account_usage.query_history
where query_tag = 'kestrel_finance_dbt'
  and start_time >= dateadd(day, -7, current_timestamp())
  and query_type in ('CREATE_TABLE_AS_SELECT', 'INSERT', 'DELETE', 'MERGE')
group by 1
order by avg_seconds desc
limit 20;

-- how close are we to the monthly quota
show resource monitors like 'KESTREL_MONTHLY';
