{%- set client_ids = var('cohort_config')['feature']['client_ids'] -%}

select
    client_id,
    Wellnecity_Member_ID,
    cohort,
    case_created_date
from {{ source('production_reporting', 'cohort_cases') }}
where client_id in ({{ client_ids | map('tojson') | join(', ') }})
