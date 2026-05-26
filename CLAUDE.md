# Audience Builder — Project Context

This file exists so a future Claude Code session can rebuild this project from scratch with full
context. The original proof of concept was abandoned within the first 2-3 commits due to code quality issues, but
the architecture and business intent are sound. Start fresh rather than fixing the existing code.

In addition, I would like you to think like an analytics engineering as well as a data architect. In other words, I want pushback on architectural design, since that will be the rate-limiting step for building a successful proof of concept. The point of the UI is only to demonstrate what this architecture enables for users. 

---

## What this project does

Wellnecity care management teams need to identify which health plan members qualify for
outreach programs. This tool does two things:

1. **dbt pipeline** — Reads well-established mart tables instantiated in BigQuery by the repo wellnecity-analytics-engineering, assigns members to audiences (e.g. "has Cancer", "has 3+ ER visits within 3 months"), and produces a daily summary table of member counts.

2. **Next.js UI** — Lets a benefits lead congiure their audience, and see how the audience size and demographics change in real time. A "Run Pipeline" button streams dbt output to the browser.

---

## Monorepo structure

```
audience-builder/
  dbt/        ← dbt project (BigQuery)
  ui/         ← Next.js app
```

---

## dbt pipeline

### Data sources (BigQuery, `production_reporting` dataset, project `wncty-ptfm-data-prd-db78`)

| Source table | Grain | Key fields |
|---|---|---|
| `mart_medical_claims` | claim × line | `Wellnecity_Member_ID`, `client_id`, `claim_id`, `claim_line_number`, `claim_date_of_service_start`, `diagnosis_code_category`, `site_of_service`, `total_payor_paid` |
| `mart_pharmacy_claims` | claim × line | `Wellnecity_Member_ID`, `client_id`, `claim_id`, `claim_line_number`, `fill_date`, `drug_class`, `drug_name`, `total_payor_paid` |
| `stg_enrollment_eligibility` | member × coverage period | `Wellnecity_Member_ID`, `patient_dob`, `coverage_period_start`, `coverage_period_end`, `coverage_class_type` (filter: `HIP`) |
| `cohort_cases` | member × cohort | `client_id`, `Wellnecity_Member_ID`, `cohort`, `case_created_date` — members already in a case; used for `is_hidden` flag |

### Four-layer pipeline

```
01_origin  →  02_event  →  03_feature  →  04_evidence  →  05_summary
```

**Layer 1 — Origin** (`models/01_origin/`)
Passthrough views scoped to only the columns the pipeline needs. One model per source mart. Cohort logic
lives in macros.

**Layer 2 — Event** (`models/02_event/cohort_events.sql`)
Unions all source models across all cohorts and clients. Deduplicates to one row per
`client_id × member_id × cohort × service_date`. Driven entirely by the cohort config macro.

**Layer 3 — Feature** (`models/03_feature/cohort_features.sql`)
For each `as_of_date` in a daily spine, flags members who have ≥1 qualifying event within
the `lookback_days` window AND are actively enrolled (eligibility check via EXISTS subquery).
Grain: `as_of_date × client_id × member_id × cohort`. Includes `is_hidden` (member already
in case management) and optional `min_age`/`max_age` per client per cohort.

**Layer 4 — Evidence** (`models/04_evidence/cohort_evidence.sql`)
Preserves the individual claim lines that qualified each member. Traceable FK back to source marts.
Grain: `client_id × member_id × cohort × claim_id × claim_line_number`.

**Layer 5 — Summary** (`models/05_summary/cohort_summary.sql`)
Aggregates Layer 3 + Layer 4 into counts per `as_of_date × client_id × cohort`.
This is the table the UI queries.

Output columns: `as_of_date`, `client_id`, `cohort`, `identified_count`, `eligible_count`,
`hidden_count`, `audience_count`, `identified_spend`, `eligible_spend`, `audience_spend`, `opportunity`.

### Config-driven design

The entire pipeline is driven by a single config dict passed as a dbt variable `cohort_config`.
The authoritative config lives in `dbt_project.yml` under `vars: cohort_config:`.

**Do not create a separate `cohort_configs/cohorts.yml`** — dbt does not auto-load arbitrary YAML
files. The models call `var('cohort_config')` and that reads only from `dbt_project.yml` vars.

Config shape:
```yaml
vars:
  cohort_config:
    cohorts:
      CANCER:
        description: "..."
        sources:
          - ref_model: cohort_origin_medical
            member_id_field: Wellnecity_Member_ID
            service_date_field: claim_date_of_service_start
            claim_id_field: claim_id
            claim_line_field: claim_line_number
            conditions:
              - field: diagnosis_code_category
                operator: in          # in | equals | gte | lte
                values: ["CANCER"]
      Frequent_ER_Utilization:
        sources:
          - ref_model: cohort_origin_medical
            member_id_field: Wellnecity_Member_ID
            service_date_field: claim_date_of_service_start
            claim_id_field: claim_id
            claim_line_field: claim_line_number
            conditions:
              - field: site_of_service
                operator: in          # in | equals | gte | lte
                values: ["ER Visit"]

    feature:
      lookback_days: 365
      spine_start: '2025-01-01'
      client_ids: ['applerehab', 'agape']
      eligibility_model: cohort_origin_eligibility
      eligibility_start_field: coverage_start_date
      eligibility_end_field: coverage_end_date
      eligibility_dob_field: date_of_birth
      cases_model: cohort_origin_cases
      clients:
        applerehab:
          description: "Apple Rehab — adult MSK patients only (18+)"
          cohorts:
            MSK:
              min_age: 18
        agape:
          description: "Agape — confirmed cancer only"
          cohorts:
            CANCER:
              sources:              # override global CANCER sources for this client
                - ref_model: cohort_origin_medical
                  ...
                  conditions:
                    - field: diagnosis_code_category
                      operator: in
                      values: ["Cancer"]   # excludes "Unknown Neoplasms"
```

### dbt setup

```bash
cd dbt
pip install dbt-bigquery
dbt deps          # installs dbt_utils (for date_spine)
dbt compile       # verify macros expand correctly
dbt run           # run all layers
```

**`profiles.yml` must NOT be committed.** Create it locally at `dbt/.dbt/profiles.yml` and add
`dbt/.dbt/` to `.gitignore`. Minimum shape:
```yaml
wellnecity:
  target: dev
  outputs:
    dev:
      type: bigquery
      method: oauth
      project: wncty-ptfm-data-prd-db78
      dataset: development_reporting
      threads: 4
```

---

## Next.js UI

### Pages

| Route | Purpose |
|---|---|
| `/summary` | Main dashboard — toggle cohorts, view member counts. Defaults to most recent date. |
| `/config` | Per-client cohort configuration form (client name, enabled cohorts, min age, lookback period). |

### API routes

| Endpoint | Method | Purpose |
|---|---|---|
| `/api/summary` | GET | Query `cohort_summary` BigQuery table. Params: `client_id` (optional), `as_of_date` (optional, YYYY-MM-DD). |
| `/api/dates` | GET | Return distinct `as_of_date` values (last 90), newest first. Param: `client_id` (optional). |
| `/api/config` | GET | Fetch all client configs from MongoDB. |
| `/api/config` | PUT | Upsert a client config in MongoDB by `client_id`. |
| `/api/run` | POST | Spawn `dbt run` and stream output to the browser as plain text. |

### Key design decisions

- The UI reads `cohort_summary` from BigQuery directly (no intermediate API layer).
- Client filtering on the summary page is done **client-side** — all rows for the selected date
  are fetched and filtered in the browser by `client_id`.
- The Config page saves to MongoDB. **The MongoDB config and dbt pipeline config are currently
  separate.** The run button just executes `dbt run` — it does not push the MongoDB config into
  `dbt_project.yml`. Bridging these is a future task (see open questions below).
- BigQuery credentials: `GOOGLE_APPLICATION_CREDENTIALS` (path to service account JSON) +
  `GOOGLE_PROJECT_ID`.
- The dbt binary path must be platform-aware: `venv/bin/dbt` on Linux/Mac,
  `venv/Scripts/dbt.exe` on Windows.

### Environment variables (in `ui/.env.local`)

```
MONGODB_URI=
GOOGLE_PROJECT_ID=wncty-ptfm-data-prd-db78
GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account-key.json
DBT_PROJECT_PATH=/absolute/path/to/audience-builder/dbt
```

---

## Open questions / TODOs

- [ ] **Bridge UI config → dbt pipeline.** Currently a user can save config in the UI but it has
      no effect on what dbt runs. The run endpoint should write the active MongoDB config to
      `dbt_project.yml` (or pass it as `--vars`) before spawning dbt.
- [ ] **Define the date spine.** Daily grain from `spine_start` to `current_date` is the current
      design. Confirm whether monthly would be sufficient and what the correct `spine_start` is
      for each client.
- [ ] **Feature layer output:** Should it emit only `is_flagged = TRUE` rows, or include `FALSE`
      rows for members who were eligible but not flagged? Current design only emits flagged rows.
- [ ] **Authentication.** The UI has no auth layer — all BigQuery data is accessible to anyone
      who can reach the server. Add Wellnecity SSO before sharing externally.
