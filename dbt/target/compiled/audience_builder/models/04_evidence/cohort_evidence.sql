with qualifying_members as (

    select distinct
        client_id,
        Wellnecity_Member_ID,
        cohort
    from `wncty-ptfm-data-prd-db78`.`development_reporting_audience_builder`.`cohort_features`

)

select
    e.client_id,
    e.Wellnecity_Member_ID,
    e.cohort,
    e.claim_id,
    e.claim_line_number,
    e.service_date,
    e.total_payor_paid
from `wncty-ptfm-data-prd-db78`.`development_reporting_audience_builder`.`cohort_events` as e
inner join qualifying_members as qm
    on e.client_id = qm.client_id
    and e.Wellnecity_Member_ID = qm.Wellnecity_Member_ID
    and e.cohort = qm.cohort