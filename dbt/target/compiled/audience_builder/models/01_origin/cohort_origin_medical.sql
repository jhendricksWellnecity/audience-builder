select
    client_id,
    Wellnecity_Member_ID,
    claim_id,
    claim_line_number,
    claim_date_of_service_start,
    diagnosis_code_category,
    site_of_service,
    total_payor_paid
from `wncty-ptfm-data-prd-db78`.`production_reporting`.`mart_medical_claims`
where client_id in ("applerehab", "agape")
  and claim_date_of_service_start is not null