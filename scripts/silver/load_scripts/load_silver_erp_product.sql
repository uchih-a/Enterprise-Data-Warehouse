/*===============================================================================
SILVER: ERP PRODUCT INFORMATION
BRONZE -> SILVER LOAD
===============================================================================

Policy:
1. Strip hidden CR/LF characters and leading/trailing spaces from every
   text column (TRIM alone only removes spaces, not CHAR(13) / CHAR(10)).
2. Descriptive columns that are blank or NULL become 'n/a'.
3. prod_id is a key, so it is cleaned but never defaulted.
4. Populate dwh_* audit columns (matching silver_schema.sql definition)
5. Full refresh (TRUNCATE + INSERT inside a transaction)

This script performs TRUNCATE + INSERT directly into the Silver.erp_prod_demo
table defined by silver_schema.sql. Idempotent: always TRUNCATE first, then INSERT.

Row count output: silver_rows (for Makefile pipeline summary)
===============================================================================
*/

SET NOCOUNT ON;
SET XACT_ABORT ON;

TRUNCATE TABLE Silver.erp_prod_demo;

DECLARE @load_time DATETIME2(3) = SYSUTCDATETIME();
DECLARE @batch_id BIGINT = NULL;
DECLARE @row_count BIGINT;

/* Get row count before load */
SELECT @row_count = COUNT_BIG(*) FROM Bronze.erp_prod_demo me;

/*=============================================================
  1. CLEANSE AND TRANSFORM BRONZE DATA
===========================================================*/

;WITH CleanedERP AS
(
    SELECT
        -- Strip CR / LF first, THEN trim (TRIM alone only removes spaces)
        TRIM(REPLACE(REPLACE(b.prod_id, CHAR(13), ''), CHAR(10), '')) AS prod_id_clean,
        TRIM(REPLACE(REPLACE(b.prod_category, CHAR(13), ''), CHAR(10), '')) AS category_clean,
        TRIM(REPLACE(REPLACE(b.prod_subcategory, CHAR(13), ''), CHAR(10), '')) AS subcategory_clean,
        TRIM(REPLACE(REPLACE(b.prod_maintainance, CHAR(13), ''), CHAR(10), '')) AS maintenance_clean
    FROM Bronze.erp_prod_demo AS b
)
INSERT Silver.erp_prod_demo
(
    prod_id, prod_category, prod_subcategory, prod_maintainance,
    dwh_create_date, dwh_update_date, dwh_source, dwh_batch_id
)
SELECT
    prod_id_clean,
    CASE WHEN category_clean = '' THEN 'n/a' ELSE category_clean END,
    CASE WHEN subcategory_clean = '' THEN 'n/a' ELSE subcategory_clean END,
    CASE WHEN maintenance_clean = '' THEN 'n/a' ELSE maintenance_clean END,
    @load_time,
    @load_time,
    N'Bronze.erp_prod_demo',
    @batch_id
FROM CleanedERP;

/* Row count for pipeline summary */
SELECT @row_count AS silver_rows;

/*=============================================================================
  Post-load validation (run manually)

-- Expect: only 'Yes' and 'No' (plus 'n/a' if blanks existed)
SELECT prod_maintainance, COUNT(*) AS record_count
FROM Silver.erp_prod_demo
GROUP BY prod_maintainance;

-- Expect 0: no hidden CR/LF left in any column
SELECT COUNT(*) AS dirty_rows
FROM Silver.erp_prod_demo
WHERE CONCAT(prod_id, prod_category, prod_subcategory, prod_maintainance) LIKE CHAR(13) + '%'
   OR CONCAT(prod_id, prod_category, prod_subcategory, prod_maintainance) LIKE CHAR(10) + '%' ;

-- Expect 0: prod_id must be unique
SELECT prod_id, COUNT(*) AS n
FROM Silver.erp_prod_demo
GROUP BY prod_id HAVING COUNT(*) > 1;

-- Relationship check to the CRM product table
SELECT e.prod_id
FROM Silver.erp_prod_demo e
WHERE NOT EXISTS (SELECT 1 FROM Silver.crm_prod_info p WHERE p.category_id = e.prod_id);

-- Row counts should match
SELECT
    (SELECT COUNT(*) FROM Bronze.erp_prod_demo) AS bronze_rows,
    (SELECT COUNT(*) FROM Silver.erp_prod_demo) AS silver_rows;
=============================================================================*/