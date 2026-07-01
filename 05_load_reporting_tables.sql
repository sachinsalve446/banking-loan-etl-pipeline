/* ============================================================
   PROJECT 2 - Banking ETL Pipeline
   STEP 5: LOAD - build the reporting summary tables

   WHY: core.loans is clean but row-level (520 loans). Dashboards
   want pre-aggregated summaries. These three tables are the fast,
   consumable "reporting layer".

   MODELING DECISION: default rate is scoped to APPROVED
   (disbursed) loans only - a rejected loan cannot default and a
   pending one hasn't resolved, so including them would understate
   true risk.

   TECHNIQUES: SELECT ... INTO (create+fill in one statement),
   SUM(CAST(BIT AS INT)) to count defaults, safe decimal
   percentage (*100.0).
   ============================================================ */

USE BankingDB;
GO

-- 5.1 Default rate by city
IF OBJECT_ID('reporting.default_rate_by_city', 'U') IS NOT NULL
    DROP TABLE reporting.default_rate_by_city;
GO
SELECT
    city,
    COUNT(*)                                                   AS approved_loans,
    SUM(CAST(defaulted AS INT))                                AS defaults,
    CAST(SUM(CAST(defaulted AS INT)) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS default_rate_pct,
    CAST(AVG(loan_amount) AS DECIMAL(14,2))                    AS avg_loan_amount
INTO reporting.default_rate_by_city
FROM core.loans
WHERE status = 'Approved' AND city IS NOT NULL
GROUP BY city;
GO

-- 5.2 Default rate by risk band
IF OBJECT_ID('reporting.default_rate_by_risk', 'U') IS NOT NULL
    DROP TABLE reporting.default_rate_by_risk;
GO
SELECT
    risk_band,
    COUNT(*)                                                   AS approved_loans,
    SUM(CAST(defaulted AS INT))                                AS defaults,
    CAST(SUM(CAST(defaulted AS INT)) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS default_rate_pct,
    CAST(AVG(credit_score) AS DECIMAL(6,1))                    AS avg_credit_score
INTO reporting.default_rate_by_risk
FROM core.loans
WHERE status = 'Approved' AND risk_band IS NOT NULL
GROUP BY risk_band;
GO

-- 5.3 Default rate by loan purpose
IF OBJECT_ID('reporting.default_rate_by_purpose', 'U') IS NOT NULL
    DROP TABLE reporting.default_rate_by_purpose;
GO
SELECT
    loan_purpose,
    COUNT(*)                                                   AS approved_loans,
    SUM(CAST(defaulted AS INT))                                AS defaults,
    CAST(SUM(CAST(defaulted AS INT)) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS default_rate_pct,
    CAST(AVG(loan_to_income_ratio) AS DECIMAL(10,2))           AS avg_loan_to_income
INTO reporting.default_rate_by_purpose
FROM core.loans
WHERE status = 'Approved' AND loan_purpose IS NOT NULL
GROUP BY loan_purpose;
GO

-- View all three
SELECT * FROM reporting.default_rate_by_city    ORDER BY default_rate_pct DESC;
SELECT * FROM reporting.default_rate_by_risk    ORDER BY default_rate_pct DESC;
SELECT * FROM reporting.default_rate_by_purpose ORDER BY default_rate_pct DESC;
GO
