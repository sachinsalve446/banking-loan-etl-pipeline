/* ============================================================
   PROJECT 2 - Banking ETL Pipeline
   STEP 1: Create database and the three pipeline schemas

   WHY: A layered warehouse separates raw landing (staging),
   cleaned truth (core), and dashboard-ready summaries
   (reporting). Schemas make that architecture visible in every
   table name: staging.loans_raw / core.loans / reporting.*

   TECHNIQUES: CREATE DATABASE, CREATE SCHEMA, idempotent drop,
   sys.databases / sys.schemas system views.
   ============================================================ */

USE master;
GO

-- Re-runnable: drop the DB if it exists (must be done from master)
IF EXISTS (SELECT * FROM sys.databases WHERE name = 'BankingDB')
BEGIN
    ALTER DATABASE BankingDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE BankingDB;
END
GO

CREATE DATABASE BankingDB;
GO

USE BankingDB;
GO

-- The three pipeline layers, each as its own schema
CREATE SCHEMA staging;
GO
CREATE SCHEMA core;
GO
CREATE SCHEMA reporting;
GO

-- Confirm
SELECT name AS schema_name
FROM sys.schemas
WHERE name IN ('staging','core','reporting')
ORDER BY name;
GO
