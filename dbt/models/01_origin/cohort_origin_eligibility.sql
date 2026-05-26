{%- set client_ids = var('cohort_config')['feature']['client_ids'] -%}

select
    client_id,
    Wellnecity_Member_ID,
    patient_dob           as date_of_birth,
    coverage_period_start as coverage_start_date,
    coverage_period_end   as coverage_end_date
from {{ source('production_reporting', 'stg_enrollment_eligibility') }}
where coverage_class_type = 'HIP'
  and client_id in ({{ client_ids | map('tojson') | join(', ') }})
