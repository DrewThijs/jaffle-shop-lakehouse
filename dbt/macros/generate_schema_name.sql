{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- set env_prefix = env_var('DBT_ENV', 'prod') -%}
    {%- if custom_schema_name is none -%}
        {{ default_schema }}
    {%- else -%}
        {{ env_prefix }}_{{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
