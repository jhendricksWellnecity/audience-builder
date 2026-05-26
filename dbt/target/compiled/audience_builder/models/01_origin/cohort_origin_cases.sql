select
    client_id,
    Wellnecity_Member_ID,
    cohort,
    case_created_date
from `wncty-ptfm-data-prd-db78`.`production_reporting`.`cohort_cases`
where client_id in ("applerehab", "agape")