with opportunity_rates as (select
            'CANCER'                             as cohort,
            0.15  as opportunity_reduction_rate
union all
select
            'FREQUENT_ER'                             as cohort,
            0.25  as opportunity_reduction_rate

),

aggregated as (

    select
        f.as_of_date,
        f.client_id,
        f.cohort,

        count(f.Wellnecity_Member_ID)                                   as identified_count,
        countif(f.is_eligible)                                          as eligible_count,
        countif(f.is_eligible and f.is_hidden)                          as hidden_count,
        countif(f.is_visible)                                           as audience_count,

        sum(f.qualifying_spend)                                         as identified_spend,
        sum(case when f.is_eligible then f.qualifying_spend end)        as eligible_spend,
        sum(case when f.is_visible then f.qualifying_spend end)          as audience_spend

    from `wncty-ptfm-data-prd-db78`.`development_reporting_audience_builder`.`cohort_features` as f
    group by 1, 2, 3

)

select
    a.as_of_date,
    a.client_id,
    a.cohort,
    a.identified_count,
    a.eligible_count,
    a.hidden_count,
    a.audience_count,
    a.identified_spend,
    a.eligible_spend,
    a.audience_spend,
    round(a.audience_spend * r.opportunity_reduction_rate, 2)   as opportunity
from aggregated as a
inner join opportunity_rates as r
    on a.cohort = r.cohort