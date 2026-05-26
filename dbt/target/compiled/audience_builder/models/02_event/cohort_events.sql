select
            'CANCER'                as cohort,
            client_id,
            Wellnecity_Member_ID    as Wellnecity_Member_ID,
            claim_date_of_service_start as service_date,
            claim_id     as claim_id,
            claim_line_number   as claim_line_number,
            total_payor_paid        as total_payor_paid
        from `wncty-ptfm-data-prd-db78`.`development_reporting_audience_builder`.`cohort_origin_medical`
        where 1=1
            and diagnosis_code_category in ("CANCER")
union all
select
            'FREQUENT_ER'                as cohort,
            client_id,
            Wellnecity_Member_ID    as Wellnecity_Member_ID,
            claim_date_of_service_start as service_date,
            claim_id     as claim_id,
            claim_line_number   as claim_line_number,
            total_payor_paid        as total_payor_paid
        from `wncty-ptfm-data-prd-db78`.`development_reporting_audience_builder`.`cohort_origin_medical`
        where 1=1
            and site_of_service in ("ER Visit")