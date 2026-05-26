with spine as (

    





with rawdata as (

    

    

    with p as (
        select 0 as generated_number union all select 1
    ), unioned as (

    select

    
    p0.generated_number * power(2, 0)
     + 
    
    p1.generated_number * power(2, 1)
     + 
    
    p2.generated_number * power(2, 2)
     + 
    
    p3.generated_number * power(2, 3)
    
    
    + 1
    as generated_number

    from

    
    p as p0
     cross join 
    
    p as p1
     cross join 
    
    p as p2
     cross join 
    
    p as p3
    
    

    )

    select *
    from unioned
    where generated_number <= 16
    order by generated_number



),

all_periods as (

    select (
        

        datetime_add(
            cast( cast('2025-01-01' as date) as datetime),
        interval row_number() over (order by generated_number) - 1 month
        )


    ) as date_month
    from rawdata

),

filtered as (

    select *
    from all_periods
    where date_month <= date_trunc(current_date(), month)

)

select * from filtered



),

client_cohort_config as (

    select
            'applerehab'     as client_id,
            'CANCER'   as cohort,
            1 as min_event_count,
            null as min_age,
            null as max_age
union all
select
            'applerehab'     as client_id,
            'FREQUENT_ER'   as cohort,
            3 as min_event_count,
            null as min_age,
            null as max_age
union all
select
            'agape'     as client_id,
            'CANCER'   as cohort,
            1 as min_event_count,
            null as min_age,
            null as max_age
union all
select
            'agape'     as client_id,
            'FREQUENT_ER'   as cohort,
            3 as min_event_count,
            null as min_age,
            null as max_age

),

event_counts as (

    select
        spine.date_day                              as as_of_date,
        events.client_id,
        events.Wellnecity_Member_ID,
        events.cohort,
        count(distinct events.service_date)         as event_count,
        sum(events.total_payor_paid)                as qualifying_spend
    from spine
    inner join `wncty-ptfm-data-prd-db78`.`development_reporting_audience_builder`.`cohort_events` as events
        on events.service_date <= spine.date_day
        and events.service_date > date_sub(spine.date_day, interval 365 day)
    group by 1, 2, 3, 4

),

flagged as (

    select
        ec.as_of_date,
        ec.client_id,
        ec.Wellnecity_Member_ID,
        ec.cohort,
        ec.event_count,
        ec.qualifying_spend,
        ccc.min_age,
        ccc.max_age
    from event_counts as ec
    inner join client_cohort_config as ccc
        on ec.client_id = ccc.client_id
        and ec.cohort = ccc.cohort
    where ec.event_count >= ccc.min_event_count

),

with_eligibility as (

    select
        f.as_of_date,
        f.client_id,
        f.Wellnecity_Member_ID,
        f.cohort,
        f.event_count,
        f.qualifying_spend,
        f.min_age,
        f.max_age,
        elig.date_of_birth,
        elig.Wellnecity_Member_ID is not null           as is_eligible
    from flagged as f
    left join `wncty-ptfm-data-prd-db78`.`development_reporting_audience_builder`.`cohort_origin_eligibility` as elig
        on f.Wellnecity_Member_ID = elig.Wellnecity_Member_ID
        and f.client_id = elig.client_id
        and f.as_of_date >= elig.coverage_start_date
        and f.as_of_date <= coalesce(elig.coverage_end_date, current_date())
    qualify row_number() over (
        partition by f.as_of_date, f.client_id, f.Wellnecity_Member_ID, f.cohort
        order by coalesce(elig.coverage_start_date, date '1900-01-01') desc
    ) = 1

),

with_hidden as (

    select
        e.as_of_date,
        e.client_id,
        e.Wellnecity_Member_ID,
        e.cohort,
        e.event_count,
        e.qualifying_spend,
        e.is_eligible,
        cases.Wellnecity_Member_ID is not null                     as is_hidden
    from with_eligibility as e
    left join `wncty-ptfm-data-prd-db78`.`development_reporting_audience_builder`.`cohort_origin_cases` as cases
        on e.Wellnecity_Member_ID = cases.Wellnecity_Member_ID
        and e.client_id = cases.client_id
    where
        e.date_of_birth is null
        or (
            (e.min_age is null or date_diff(e.as_of_date, e.date_of_birth, year) >= e.min_age)
            and (e.max_age is null or date_diff(e.as_of_date, e.date_of_birth, year) <= e.max_age)
        )

)

select
    as_of_date,
    client_id,
    Wellnecity_Member_ID,
    cohort,
    event_count,
    qualifying_spend,
    is_eligible,
    is_hidden,
    is_eligible and not is_hidden                       as is_visible
from with_hidden