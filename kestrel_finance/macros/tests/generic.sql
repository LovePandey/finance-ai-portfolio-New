{# No dbt_utils dependency: two small generic tests, portable across DuckDB and Snowflake. #}

{% test unique_combination(model, columns) %}
select {{ columns | join(', ') }}, count(*) as n
from {{ model }}
group by {{ columns | join(', ') }}
having count(*) > 1
{% endtest %}

{% test empty(model) %}
select * from {{ model }}
{% endtest %}
