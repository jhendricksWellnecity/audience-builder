select
    client_id,
    Wellnecity_Member_ID,
    patient_dob           as date_of_birth,
    coverage_period_start as coverage_start_date,
    coverage_period_end   as coverage_end_date
from `wncty-ptfm-data-prd-db78`.`production_reporting`.`stg_enrollment_eligibility`
where coverage_class_type = 'HIP'
  and client_id in ("applerehab", "agape")