/* ============================================================
   PROJECT 2 - Banking ETL Pipeline
   STEP 2: EXTRACT - all-text staging table + load raw CSV

   WHY EVERY COLUMN IS VARCHAR: staging accepts data exactly as
   it arrives, dirt and all. Typing income as INT would crash
   the load on values like 'Rs.31,164'. We clean later, in the
   transform - never at the landing stage.

   TECHNIQUES: BULK INSERT, FIRSTROW to skip header,
   ROWTERMINATOR, idempotent drop via OBJECT_ID.

   NOTE: change the FROM path to wherever you saved raw_loans.csv.
   ============================================================ */

USE BankingDB;
GO

IF OBJECT_ID('staging.loans_raw', 'U') IS NOT NULL
    DROP TABLE staging.loans_raw;
GO

CREATE TABLE staging.loans_raw (
    loan_id           VARCHAR(50),
    applicant_name    VARCHAR(200),
    age               VARCHAR(50),
    gender            VARCHAR(50),
    city              VARCHAR(100),
    monthly_income    VARCHAR(50),
    loan_amount       VARCHAR(50),
    term_months       VARCHAR(50),
    interest_rate     VARCHAR(50),
    credit_score      VARCHAR(50),
    loan_purpose      VARCHAR(100),
    application_date  VARCHAR(50),
    status            VARCHAR(50),
    defaulted         VARCHAR(50)
);
GO

BULK INSERT staging.loans_raw
FROM 'C:\ETL\raw_loans.csv'          -- <-- CHANGE THIS PATH
WITH (
    FIRSTROW = 2,                     -- skip header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR = '0x0a',           -- newline (handles \r\n)
    TABLOCK
);
GO

-- Verify: expect 538 rows (includes 18 injected duplicates)
SELECT COUNT(*) AS rows_loaded FROM staging.loans_raw;
GO

-- Eyeball the dirt that landed
SELECT TOP 10 * FROM staging.loans_raw;
GO
