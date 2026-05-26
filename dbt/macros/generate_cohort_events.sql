{% macro generate_cohort_events() %}
  {%- set cohorts = var('cohort_config')['cohorts'] -%}
  {%- set blocks = [] -%}

  {%- for cohort_name, cohort_def in cohorts.items() -%}
    {%- for source in cohort_def['sources'] -%}

      {%- set condition_clauses = [] -%}
      {%- for cond in source['conditions'] -%}
        {%- if cond['operator'] == 'in' -%}
          {%- do condition_clauses.append(
            "and " ~ cond['field'] ~ " in (" ~ cond['values'] | map('tojson') | join(', ') ~ ")"
          ) -%}
        {%- elif cond['operator'] == 'equals' -%}
          {%- do condition_clauses.append(
            "and " ~ cond['field'] ~ " = " ~ cond['value'] | tojson
          ) -%}
        {%- elif cond['operator'] == 'gte' -%}
          {%- do condition_clauses.append(
            "and " ~ cond['field'] ~ " >= " ~ cond['value']
          ) -%}
        {%- elif cond['operator'] == 'lte' -%}
          {%- do condition_clauses.append(
            "and " ~ cond['field'] ~ " <= " ~ cond['value']
          ) -%}
        {%- endif -%}
      {%- endfor -%}

      {%- set block -%}
        select
            '{{ cohort_name }}'                as cohort,
            client_id,
            {{ source['member_id_field'] }}    as Wellnecity_Member_ID,
            {{ source['service_date_field'] }} as service_date,
            {{ source['claim_id_field'] }}     as claim_id,
            {{ source['claim_line_field'] }}   as claim_line_number,
            {{ source['spend_field'] }}        as total_payor_paid
        from {{ ref(source['ref_model']) }}
        where 1=1
            {{ condition_clauses | join('\n            ') }}
      {%- endset -%}

      {%- do blocks.append(block) -%}
    {%- endfor -%}
  {%- endfor -%}

  {{ blocks | join('\nunion all\n') }}
{%- endmacro %}
