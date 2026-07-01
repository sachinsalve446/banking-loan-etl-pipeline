/* ============================================================
   PROJECT 2 - Banking ETL Pipeline
   STEP 4: TRANSFORM - build the clean, typed core.loans table

   This is the heart of the ETL. It combines four operations:
     4a DEDUP    - ROW_NUMBER() keeps one row per loan_id (best
                   row first: prefer rows with a usable income),
                   538 -> 520 rows.
     4b CLEAN    - standardize gender (M/F), status (Title case),
                   loan_purpose (TRIM + case-fold + synonym map:
                   Car->Auto, Edu->Education); strip 'Rs.'/commas/
                   quotes from income; null-out negative amounts;
                   TRY_CAST text -> proper types (NULL on failure);
                   strip stray carriage return (CHAR(13)) that the
                   CSV row terminator left on the last column
                   (defaulted).
     4b DATES    - application_date arrives in 3 formats; detect
                   each by LIKE pattern and parse with the right
                   TRY_CONVERT style (23 / 105 / 101).
     4c DERIVE   - risk_band from credit_score, age_group from age,
                   loan_to_income_ratio (guarded against /0).
     4d LOAD     - INSERT the result into a typed core.loans table
                   with a PRIMARY KEY on loan_id.

   TECHNIQUES: ROW_NUMBER window function, CTEs, TRY_CAST /
   TRY_CONVERT, REPLACE, LTRIM/RTRIM, CASE mapping, CHAR(13) fix,
   division-by-zero guard, typed table + PK.

   RE-RUNNABLE: drops and rebuilds core.loans from staging.
   ============================================================ */

USE BankingDB;
GO

IF OBJECT_ID('core.loans', 'U') IS NOT NULL
    DROP TABLE core.loans;
GO

CREATE TABLE core.loans (
    loan_id              INT           NOT NULL PRIMARY KEY,
    applicant_name       VARCHAR(200)  NULL,
    age                  INT           NULL,
    age_group            VARCHAR(10)   NULL,
    gender               CHAR(1)       NULL,
    city                 VARCHAR(100)  NULL,
    monthly_income       DECIMAL(12,2) NULL,
    loan_amount          DECIMAL(14,2) NULL,
    term_months          INT           NULL,
    interest_rate        DECIMAL(5,2)  NULL,
    credit_score         INT           NULL,
    risk_band            VARCHAR(15)   NULL,
    loan_purpose         VARCHAR(20)   NULL,
    application_date     DATE          NULL,
    status               VARCHAR(10)   NULL,
    defaulted            BIT           NULL,
    loan_to_income_ratio DECIMAL(10,2) NULL
);
GO

WITH numbered AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY loan_id
            ORDER BY CASE WHEN monthly_income LIKE '%[0-9]%' THEN 0 ELSE 1 END,
                     applicant_name
        ) AS rn
    FROM staging.loans_raw
),
cleaned AS (
    SELECT
        TRY_CAST(loan_id AS INT)                                   AS loan_id,
        LTRIM(RTRIM(applicant_name))                              AS applicant_name,
        TRY_CAST(age AS INT)                                       AS age,
        CASE WHEN UPPER(LEFT(LTRIM(gender),1))='M' THEN 'M'
             WHEN UPPER(LEFT(LTRIM(gender),1))='F' THEN 'F'
             ELSE NULL END                                         AS gender,
        LTRIM(RTRIM(city))                                        AS city,
        TRY_CAST(REPLACE(REPLACE(REPLACE(monthly_income,'Rs.',''),',',''),'"','') AS DECIMAL(12,2)) AS monthly_income,
        CASE WHEN TRY_CAST(loan_amount AS DECIMAL(14,2)) < 0 THEN NULL
             ELSE TRY_CAST(loan_amount AS DECIMAL(14,2)) END       AS loan_amount,
        TRY_CAST(term_months AS INT)                               AS term_months,
        TRY_CAST(interest_rate AS DECIMAL(5,2))                    AS interest_rate,
        TRY_CAST(credit_score AS INT)                              AS credit_score,
        CASE
            WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('home')            THEN 'Home'
            WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('auto','car')      THEN 'Auto'
            WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('personal')        THEN 'Personal'
            WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('education','edu') THEN 'Education'
            WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('business')        THEN 'Business'
            ELSE NULL END                                          AS loan_purpose,
        CASE
            WHEN application_date LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
                THEN TRY_CONVERT(DATE, application_date, 23)
            WHEN application_date LIKE '[0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9]'
                THEN TRY_CONVERT(DATE, application_date, 105)
            WHEN application_date LIKE '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]'
                THEN TRY_CONVERT(DATE, application_date, 101)
            ELSE TRY_CONVERT(DATE, application_date)
        END                                                        AS application_date,
        CASE
            WHEN LOWER(LTRIM(RTRIM(status)))='approved' THEN 'Approved'
            WHEN LOWER(LTRIM(RTRIM(status)))='rejected' THEN 'Rejected'
            WHEN LOWER(LTRIM(RTRIM(status)))='pending'  THEN 'Pending'
            ELSE NULL END                                          AS status,
        TRY_CAST(REPLACE(REPLACE(defaulted, CHAR(13), ''), CHAR(10), '') AS INT) AS defaulted
    FROM numbered
    WHERE rn = 1                          -- DEDUP: one row per loan_id
)
INSERT INTO core.loans (
    loan_id, applicant_name, age, age_group, gender, city,
    monthly_income, loan_amount, term_months, interest_rate,
    credit_score, risk_band, loan_purpose, application_date,
    status, defaulted, loan_to_income_ratio
)
SELECT
    loan_id, applicant_name, age,
    CASE WHEN age < 30 THEN '18-29'
         WHEN age < 45 THEN '30-44'
         WHEN age < 60 THEN '45-59'
         WHEN age >= 60 THEN '60+' ELSE NULL END AS age_group,
    gender, city, monthly_income, loan_amount, term_months, interest_rate, credit_score,
    CASE WHEN credit_score >= 750 THEN 'Low Risk'
         WHEN credit_score >= 650 THEN 'Medium Risk'
         WHEN credit_score >= 550 THEN 'High Risk'
         WHEN credit_score <  550 THEN 'Very High Risk' ELSE NULL END AS risk_band,
    loan_purpose, application_date, status,
    CASE WHEN defaulted = 1 THEN 1 WHEN defaulted = 0 THEN 0 ELSE NULL END AS defaulted,
    CASE WHEN monthly_income IS NULL OR monthly_income = 0 THEN NULL
         ELSE CAST(loan_amount / monthly_income AS DECIMAL(10,2)) END AS loan_to_income_ratio
FROM cleaned
WHERE loan_id IS NOT NULL;
GO

-- Verify: expect 520 rows, and defaulted populated (0/1/NULL)
SELECT COUNT(*) AS rows_in_core FROM core.loans;
GO
SELECT defaulted, COUNT(*) AS cnt FROM core.loans GROUP BY defaulted;
GO
SELECT TOP 15 * FROM core.loans ORDER BY loan_id;
GO
