{% macro generate_client_cohort_config() %}
  {%- set config = var('cohort_config') -%}
  {%- set cohorts = config['cohorts'] -%}
  {%- set clients = config['feature']['clients'] -%}
  {%- set blocks = [] -%}

  {%- for client_id, client_def in clients.items() -%}
    {%- for cohort_name, cohort_overrides in client_def['cohorts'].items() -%}
      {%- set global_cohort = cohorts[cohort_name] -%}
      {%- set min_event_count = cohort_overrides.get('min_event_count', global_cohort['min_event_count']) -%}
      {%- set min_age = cohort_overrides.get('min_age', none) -%}
      {%- set max_age = cohort_overrides.get('max_age', none) -%}

      {%- set block -%}
        select
            '{{ client_id }}'     as client_id,
            '{{ cohort_name }}'   as cohort,
            {{ min_event_count }} as min_event_count,
            {% if min_age is not none %}{{ min_age }}{% else %}null{% endif %} as min_age,
            {% if max_age is not none %}{{ max_age }}{% else %}null{% endif %} as max_age
      {%- endset -%}

      {%- do blocks.append(block) -%}
    {%- endfor -%}
  {%- endfor -%}

  {{ blocks | join('\nunion all\n') }}
{%- endmacro %}
