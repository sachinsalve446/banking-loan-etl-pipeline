/* ============================================================
   PROJECT 2 - Banking ETL Pipeline
   STEP 6: AUTOMATE - stored procedure for full pipeline refresh

   WHY: A real pipeline re-runs on a schedule. Wrapping the whole
   transform+load in one procedure means the entire pipeline
   refreshes with a single call: EXEC usp_refresh_loan_pipeline;
   In production this proc would be attached to a SQL Server Agent
   job (e.g. nightly at 02:00).

   PRODUCTION-GRADE FEATURES:
     - BEGIN TRAN / COMMIT: atomic - all or nothing
     - TRY / CATCH: on failure, ROLLBACK + report + re-THROW
     - SET NOCOUNT ON: clean output
     - DELETE core.loans (keeps table + PK) then re-INSERT;
       TRUNCATE + INSERT for the reporting tables
     - Reporting tables pre-created with fixed structure so the
       proc only refills them (real pipelines keep structure
       stable, refresh data)

   TECHNIQUES: CREATE OR ALTER PROCEDURE, transactions, error
   handling, scalar variable for PRINT (subqueries not allowed
   directly in PRINT).
   ============================================================ */

USE BankingDB;
GO

-- Part 1: reporting tables must pre-exist (proc TRUNCATE+INSERTs them)
IF OBJECT_ID('reporting.default_rate_by_city','U') IS NOT NULL DROP TABLE reporting.default_rate_by_city;
IF OBJECT_ID('reporting.default_rate_by_risk','U') IS NOT NULL DROP TABLE reporting.default_rate_by_risk;
IF OBJECT_ID('reporting.default_rate_by_purpose','U') IS NOT NULL DROP TABLE reporting.default_rate_by_purpose;
GO

CREATE TABLE reporting.default_rate_by_city (
    city VARCHAR(100), approved_loans INT, defaults INT,
    default_rate_pct DECIMAL(5,2), avg_loan_amount DECIMAL(14,2)
);
CREATE TABLE reporting.default_rate_by_risk (
    risk_band VARCHAR(15), approved_loans INT, defaults INT,
    default_rate_pct DECIMAL(5,2), avg_credit_score DECIMAL(6,1)
);
CREATE TABLE reporting.default_rate_by_purpose (
    loan_purpose VARCHAR(20), approved_loans INT, defaults INT,
    default_rate_pct DECIMAL(5,2), avg_loan_to_income DECIMAL(10,2)
);
GO

-- Part 2: the procedure
CREATE OR ALTER PROCEDURE usp_refresh_loan_pipeline
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- ===== TRANSFORM: rebuild core.loans from staging =====
        IF OBJECT_ID('core.loans','U') IS NOT NULL
            DELETE FROM core.loans;

        ;WITH numbered AS (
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
                TRY_CAST(loan_id AS INT) AS loan_id,
                LTRIM(RTRIM(applicant_name)) AS applicant_name,
                TRY_CAST(age AS INT) AS age,
                CASE WHEN UPPER(LEFT(LTRIM(gender),1))='M' THEN 'M'
                     WHEN UPPER(LEFT(LTRIM(gender),1))='F' THEN 'F' ELSE NULL END AS gender,
                LTRIM(RTRIM(city)) AS city,
                TRY_CAST(REPLACE(REPLACE(REPLACE(monthly_income,'Rs.',''),',',''),'"','') AS DECIMAL(12,2)) AS monthly_income,
                CASE WHEN TRY_CAST(loan_amount AS DECIMAL(14,2)) < 0 THEN NULL
                     ELSE TRY_CAST(loan_amount AS DECIMAL(14,2)) END AS loan_amount,
                TRY_CAST(term_months AS INT) AS term_months,
                TRY_CAST(interest_rate AS DECIMAL(5,2)) AS interest_rate,
                TRY_CAST(credit_score AS INT) AS credit_score,
                CASE
                    WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('home') THEN 'Home'
                    WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('auto','car') THEN 'Auto'
                    WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('personal') THEN 'Personal'
                    WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('education','edu') THEN 'Education'
                    WHEN LOWER(LTRIM(RTRIM(loan_purpose))) IN ('business') THEN 'Business'
                    ELSE NULL END AS loan_purpose,
                CASE
                    WHEN application_date LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, application_date, 23)
                    WHEN application_date LIKE '[0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9]' THEN TRY_CONVERT(DATE, application_date, 105)
                    WHEN application_date LIKE '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]' THEN TRY_CONVERT(DATE, application_date, 101)
                    ELSE TRY_CONVERT(DATE, application_date) END AS application_date,
                CASE
                    WHEN LOWER(LTRIM(RTRIM(status)))='approved' THEN 'Approved'
                    WHEN LOWER(LTRIM(RTRIM(status)))='rejected' THEN 'Rejected'
                    WHEN LOWER(LTRIM(RTRIM(status)))='pending'  THEN 'Pending' ELSE NULL END AS status,
                TRY_CAST(REPLACE(REPLACE(defaulted, CHAR(13), ''), CHAR(10), '') AS INT) AS defaulted
            FROM numbered
            WHERE rn = 1
        )
        INSERT INTO core.loans (
            loan_id, applicant_name, age, age_group, gender, city,
            monthly_income, loan_amount, term_months, interest_rate,
            credit_score, risk_band, loan_purpose, application_date,
            status, defaulted, loan_to_income_ratio
        )
        SELECT
            loan_id, applicant_name, age,
            CASE WHEN age < 30 THEN '18-29' WHEN age < 45 THEN '30-44'
                 WHEN age < 60 THEN '45-59' WHEN age >= 60 THEN '60+' ELSE NULL END,
            gender, city, monthly_income, loan_amount, term_months, interest_rate, credit_score,
            CASE WHEN credit_score >= 750 THEN 'Low Risk' WHEN credit_score >= 650 THEN 'Medium Risk'
                 WHEN credit_score >= 550 THEN 'High Risk' WHEN credit_score < 550 THEN 'Very High Risk' ELSE NULL END,
            loan_purpose, application_date, status,
            CASE WHEN defaulted = 1 THEN 1 WHEN defaulted = 0 THEN 0 ELSE NULL END,
            CASE WHEN monthly_income IS NULL OR monthly_income = 0 THEN NULL
                 ELSE CAST(loan_amount / monthly_income AS DECIMAL(10,2)) END
        FROM cleaned
        WHERE loan_id IS NOT NULL;

        -- ===== LOAD: refresh reporting tables =====
        TRUNCATE TABLE reporting.default_rate_by_city;
        INSERT INTO reporting.default_rate_by_city
        SELECT city, COUNT(*), SUM(CAST(defaulted AS INT)),
               CAST(SUM(CAST(defaulted AS INT))*100.0/COUNT(*) AS DECIMAL(5,2)),
               CAST(AVG(loan_amount) AS DECIMAL(14,2))
        FROM core.loans WHERE status='Approved' AND city IS NOT NULL GROUP BY city;

        TRUNCATE TABLE reporting.default_rate_by_risk;
        INSERT INTO reporting.default_rate_by_risk
        SELECT risk_band, COUNT(*), SUM(CAST(defaulted AS INT)),
               CAST(SUM(CAST(defaulted AS INT))*100.0/COUNT(*) AS DECIMAL(5,2)),
               CAST(AVG(credit_score) AS DECIMAL(6,1))
        FROM core.loans WHERE status='Approved' AND risk_band IS NOT NULL GROUP BY risk_band;

        TRUNCATE TABLE reporting.default_rate_by_purpose;
        INSERT INTO reporting.default_rate_by_purpose
        SELECT loan_purpose, COUNT(*), SUM(CAST(defaulted AS INT)),
               CAST(SUM(CAST(defaulted AS INT))*100.0/COUNT(*) AS DECIMAL(5,2)),
               CAST(AVG(loan_to_income_ratio) AS DECIMAL(10,2))
        FROM core.loans WHERE status='Approved' AND loan_purpose IS NOT NULL GROUP BY loan_purpose;

        COMMIT TRANSACTION;

        DECLARE @rowcount INT = (SELECT COUNT(*) FROM core.loans);
        PRINT 'Pipeline refresh completed successfully. core.loans rows: '
              + CAST(@rowcount AS VARCHAR(10));
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        PRINT 'Pipeline refresh FAILED: ' + ERROR_MESSAGE();
        THROW;
    END CATCH
END;
GO

-- Run the whole pipeline with one command
EXEC usp_refresh_loan_pipeline;
GO

-- Confirm
SELECT * FROM reporting.default_rate_by_risk ORDER BY default_rate_pct DESC;
GO
