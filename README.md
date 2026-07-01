# Banking Loan ETL Pipeline (SQL Server)

**Project 2 of a 6-project insurance & banking analytics portfolio.**
A full ETL pipeline built in pure T-SQL: raw messy CSV → staging → cleaned core → reporting summaries, automated with a stored procedure and tuned with indexing.

---

## The business problem

A bank receives loan application data as raw exports full of real-world mess — inconsistent spellings, mixed date formats, currency text in numeric fields, duplicates, and missing values. Before anyone can analyse default risk, that data must be extracted, cleaned, standardized, and shaped into fast, dashboard-ready summaries. This project builds that pipeline end to end.

## Architecture: staging → core → reporting

The pipeline uses the three-layer pattern of a real data warehouse, each layer a SQL Server schema:

| Layer | Schema | Role | Analogy |
|-------|--------|------|---------|
| **Extract** | `staging` | Raw CSV landed as-is, every column text. Never reported on. | Delivery dock |
| **Transform** | `core` | Cleaned, typed, deduplicated, enriched single source of truth. | Prep station |
| **Load** | `reporting` | Pre-aggregated summary tables for dashboards. | Plated dish |

## The data

A deliberately messy synthetic loan dataset (`raw_loans.csv`, 538 rows) engineered to contain every common real-world data-quality problem, so the transform has something meaningful to fix:

- Six spellings of gender (`M`/`Male`/`m`/`F`/`Female`/`f`)
- Status casing chaos (`Approved`/`approved`/`APPROVED`)
- Loan purpose with leading spaces (` Home`), casing, and synonyms (`Car`→Auto, `Edu`→Education)
- Income with currency text and commas (`"Rs.31,164"`)
- Three mixed date formats (`2022-09-30`, `30-07-2023`, `01/22/2024`)
- Negative (impossible) loan amounts
- 18 exact duplicate rows
- Missing values across several columns
- A stray carriage return (`\r`) on the last column from Windows line endings

## The pipeline (seven steps)

| Script | Step | What it does |
|--------|------|--------------|
| `01_create_database_and_schemas.sql` | Setup | Creates `BankingDB` and the staging/core/reporting schemas |
| `02_extract_load_staging.sql` | **Extract** | All-text staging table + `BULK INSERT` of the raw CSV |
| `03_profile_data_quality.sql` | **Profile** | Quantifies the dirt (NULLs, duplicates, inconsistencies) *before* cleaning |
| `04_transform_build_core.sql` | **Transform** | Dedup (ROW_NUMBER) → clean → parse dates → derive → typed `core.loans` |
| `05_load_reporting_tables.sql` | **Load** | Builds three default-rate summary tables |
| `06_automate_stored_procedure.sql` | **Automate** | `usp_refresh_loan_pipeline` runs the whole refresh in one call |
| `07_optimise_indexing.sql` | **Optimise** | Covering index + before/after execution-plan check |

## What the transform actually does (Step 4)

Starting from 538 raw text rows, it produces 520 clean, typed rows:

1. **Deduplicate** with `ROW_NUMBER() OVER (PARTITION BY loan_id ORDER BY <best row first>)`, keeping the most complete copy of each loan (538 → 520).
2. **Standardize** gender to `M`/`F`, status to Title case, and loan_purpose via TRIM + case-fold + synonym mapping.
3. **Clean numerics** — strip `Rs.`/commas/quotes from income, null-out negative amounts, `TRY_CAST` text to real types (NULL on failure, never crash).
4. **Parse mixed dates** — detect each of three formats by `LIKE` pattern and convert with the matching `TRY_CONVERT` style code.
5. **Fix the carriage return** left on the last CSV column (`REPLACE(..., CHAR(13), '')`), diagnosed with `ASCII()`.
6. **Derive** `risk_band` (from credit score), `age_group` (from age), and `loan_to_income_ratio` (guarded against divide-by-zero).
7. **Load** into a typed `core.loans` table with a primary key on `loan_id`.

## Reporting insights

Default rate is scoped to **approved (disbursed) loans only** — a rejected or pending loan cannot default, so including them would understate risk. The pipeline produces default rate by city, by risk band, and by loan purpose.

> **Honest note on the data:** this is a synthetically generated dataset with randomly-assigned defaults, so the default-rate *patterns* carry no real credit signal (e.g. the risk-band gradient does not run the expected direction). The project demonstrates **pipeline engineering** — extraction, cleaning, deduplication, layered modeling, automation, and tuning — not real-world credit insight. On production data, this same reporting layer would surface genuine risk patterns.

## SQL techniques demonstrated

`BULK INSERT` · schemas & layered warehouse design · data profiling · `ROW_NUMBER()` deduplication · `TRY_CAST` / `TRY_CONVERT` defensive casting · mixed-date-format parsing with style codes · string cleaning (`REPLACE`, `LTRIM`/`RTRIM`, `LEFT`, `UPPER`/`LOWER`) · `CASE` value mapping · derived columns & divide-by-zero guards · typed tables with primary keys · `SELECT ... INTO` · **stored procedures** with `TRY/CATCH` and transactions · **indexing** (nonclustered covering index) and execution-plan analysis.

## How to run

1. Run `01` from the `master` database to create `BankingDB` and its schemas.
2. Save `raw_loans.csv` locally (e.g. `C:\ETL\`) and edit the path in `02`, then run `02` to load staging.
3. Run `03` to profile, `04` to build core, `05` to build reporting.
4. Run `06` to create and execute the pipeline stored procedure.
5. Run `07` (press Ctrl+M first) to add the index and inspect the execution plan.

After Step 6, the entire pipeline refreshes with a single command:
```sql
EXEC usp_refresh_loan_pipeline;
```

## Tools

SQL Server · SSMS · T-SQL. Data: synthetic messy CSV generated to exercise ETL cleaning.
