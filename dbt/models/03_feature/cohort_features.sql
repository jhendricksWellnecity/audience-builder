{%- set feature = var('cohort_config')['feature'] -%}

with spine as (

    {{ dbt_utils.date_spine(
        datepart="month",
        start_date="cast('" ~ feature['spine_start'] ~ "' as date)",
        end_date="date_trunc(current_date(), month)"
    ) }}

),

client_cohort_config as (

    {{ generate_client_cohort_config() }}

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
    inner join {{ ref('cohort_events') }} as events
        on events.service_date <= spine.date_day
        and events.service_date > date_sub(spine.date_day, interval {{ feature['lookback_days'] }} day)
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
    left join {{ ref(feature['eligibility_model']) }} as elig
        on f.Wellnecity_Member_ID = elig.Wellnecity_Member_ID
        and f.client_id = elig.client_id
        and f.as_of_date >= elig.{{ feature['eligibility_start_field'] }}
        and f.as_of_date <= coalesce(elig.{{ feature['eligibility_end_field'] }}, current_date())
    qualify row_number() over (
        partition by f.as_of_date, f.client_id, f.Wellnecity_Member_ID, f.cohort
        order by coalesce(elig.{{ feature['eligibility_start_field'] }}, date '1900-01-01') desc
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
    left join {{ ref(feature['cases_model']) }} as cases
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
