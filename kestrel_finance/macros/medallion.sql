{# Schemas are the medallion layers themselves (bronze, silver, gold, reference),
   not dbt's default "<target>_<custom>" naming. #}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {{ custom_schema_name | trim if custom_schema_name else target.schema }}
{%- endmacro %}


{# DATEV exports dates as dd.mm.yyyy. Same intent, different function per warehouse. #}
{% macro parse_german_date(col) -%}
    {{ return(adapter.dispatch('parse_german_date')(col)) }}
{%- endmacro %}

{% macro default__parse_german_date(col) -%}
    to_date({{ col }}, 'DD.MM.YYYY')
{%- endmacro %}

{% macro duckdb__parse_german_date(col) -%}
    cast(strptime({{ col }}, '%d.%m.%Y') as date)
{%- endmacro %}


{# "1.234,56" -> 1234.56. Thousands dots first, then the decimal comma. #}
{% macro parse_german_decimal(col) -%}
    cast(replace(replace(trim({{ col }}), '.', ''), ',', '.') as decimal(18, 2))
{%- endmacro %}


{# 'YYYY-MM' period strings from the planning and treasury exports -> first day of month #}
{% macro period_to_date(col) -%}
    cast({{ col }} || '-01' as date)
{%- endmacro %}


{# Snowflake drops a row access policy when dbt replaces the table, so re-attach it
   after every build. No-op elsewhere. Policy is created in snowflake/03_row_access_policy.sql. #}
{% macro apply_entity_row_policy() -%}
    {%- if target.type == 'snowflake' -%}
        alter table {{ this }} add row access policy {{ target.database }}.GOVERNANCE.ENTITY_RAP on (entity)
    {%- else -%}
        select 1
    {%- endif -%}
{%- endmacro %}
