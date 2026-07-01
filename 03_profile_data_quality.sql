/* ============================================================
   PROJECT 2 - Banking ETL Pipeline
   STEP 3: PROFILE - measure the dirt BEFORE cleaning

   WHY: A real analyst investigates before transforming, so
   cleaning is evidence-based. This produces the "before"
   quality report that justifies every fix in Step 4.

   FINDINGS on this dataset:
     - Missing values: age 6, gender 8, income 9, amount 8,
       credit 7, purpose 3
     - gender: f / m / Male / Female (+ nulls)  [case-insensitive
       collation collapses M and m automatically]
     - status: approved / rejected / pending casing chaos
     - loan_purpose: casing + leading-space ' Home' + synonyms
       (Car -> Auto, Edu -> Education). Whitespace is NOT ignored
       by GROUP BY, so ' Home' shows separately from 'Home'.
     - income contains 'Rs.', commas, stray quotes
     - negative loan amounts (impossible values)
     - 538 rows / 520 distinct loan_ids -> 18 duplicate rows

   TECHNIQUES: conditional aggregation, GROUP BY for value
   discovery, LIKE pattern matching, HAVING for duplicates.
   ============================================================ */

USE BankingDB;
GO

-- 3.1 Missing values per column (blank '' or NULL)
SELECT
    SUM(CASE WHEN age            = '' OR age IS NULL THEN 1 ELSE 0 END) AS null_age,
    SUM(CASE WHEN gender         = '' OR gender IS NULL THEN 1 ELSE 0 END) AS null_gender,
    SUM(CASE WHEN monthly_income = '' OR monthly_income IS NULL THEN 1 ELSE 0 END) AS null_income,
    SUM(CASE WHEN loan_amount    = '' OR loan_amount IS NULL THEN 1 ELSE 0 END) AS null_amount,
    SUM(CASE WHEN credit_score   = '' OR credit_score IS NULL THEN 1 ELSE 0 END) AS null_credit,
    SUM(CASE WHEN loan_purpose   = '' OR loan_purpose IS NULL THEN 1 ELSE 0 END) AS null_purpose
FROM staging.loans_raw;
GO

-- 3.2 Distinct gender spellings
SELECT gender, COUNT(*) AS cnt
FROM staging.loans_raw GROUP BY gender ORDER BY cnt DESC;
GO

-- 3.3 Distinct status spellings
SELECT status, COUNT(*) AS cnt
FROM staging.loans_raw GROUP BY status ORDER BY cnt DESC;
GO

-- 3.4 Distinct loan_purpose spellings (watch ' Home', Car, Edu)
SELECT loan_purpose, COUNT(*) AS cnt
FROM staging.loans_raw GROUP BY loan_purpose ORDER BY cnt DESC;
GO

-- 3.5 Income values containing non-numeric junk
SELECT DISTINCT monthly_income
FROM staging.loans_raw
WHERE monthly_income LIKE '%[^0-9]%' AND monthly_income <> '';
GO

-- 3.6 Negative / impossible loan amounts
SELECT loan_amount, COUNT(*) AS cnt
FROM staging.loans_raw
WHERE loan_amount LIKE '-%' GROUP BY loan_amount;
GO

-- 3.7 Duplicate loan_ids
SELECT loan_id, COUNT(*) AS times_seen
FROM staging.loans_raw
GROUP BY loan_id HAVING COUNT(*) > 1 ORDER BY times_seen DESC;
GO

-- 3.8 Duplicate summary
SELECT
    COUNT(*)                           AS total_rows,
    COUNT(DISTINCT loan_id)            AS distinct_loan_ids,
    COUNT(*) - COUNT(DISTINCT loan_id) AS duplicate_rows
FROM staging.loans_raw;
GO
