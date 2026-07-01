/* ============================================================
   PROJECT 2 - Banking ETL Pipeline
   STEP 7: OPTIMISE - indexing with before/after measurement

   WHAT AN INDEX IS: like the index at the back of a book. Without
   it, the database reads every row to find matches (Table Scan).
   With it, the database jumps straight to matches (Index Seek).
   Trade-off: indexes speed up reads but slightly slow writes and
   use disk, so index columns you filter/join on frequently.

   COVERING INDEX: INCLUDE(loan_amount) tucks that column into the
   index so a query needing status+city+loan_amount is answered
   from the index alone, without touching the base table.

   HOW TO MEASURE: SET STATISTICS IO ON reports "logical reads";
   the Actual Execution Plan (Ctrl+M) shows Scan vs Seek visually.

   HONEST NOTE ON SCALE: core.loans has only 520 rows. At that
   size the absolute time saved is negligible and SQL Server may
   even prefer a scan. The point is to demonstrate the technique
   and confirm (via the execution plan) that the optimizer USES
   the index and performs a Seek. The same index converts a full
   scan into a seek at millions of rows - the real payoff.
   ============================================================ */

USE BankingDB;
GO

SET STATISTICS IO ON;
GO

-- Clean starting point so before/after is fair
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_loans_status_city')
    DROP INDEX IX_loans_status_city ON core.loans;
GO

PRINT '===== BEFORE (no supporting index) =====';
-- Tip: press Ctrl+M first to capture the Actual Execution Plan
SELECT loan_id, city, loan_amount, status
FROM core.loans
WHERE status = 'Approved' AND city = 'Mumbai';
GO

-- Add a nonclustered COVERING index matching the reporting filter
CREATE NONCLUSTERED INDEX IX_loans_status_city
ON core.loans (status, city)          -- key columns: what we filter on
INCLUDE (loan_amount);                 -- carried column: makes it covering
GO

PRINT '===== AFTER (with covering index) =====';
SELECT loan_id, city, loan_amount, status
FROM core.loans
WHERE status = 'Approved' AND city = 'Mumbai';
GO
-- Execution plan should now show an Index Seek on IX_loans_status_city.

SET STATISTICS IO OFF;
GO

-- List indexes on core.loans (PK clustered index + our nonclustered)
SELECT name, type_desc
FROM sys.indexes
WHERE object_id = OBJECT_ID('core.loans') AND name IS NOT NULL;
GO
