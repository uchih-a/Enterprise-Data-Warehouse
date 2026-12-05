/*===============================================================================
SILVER: ERP LOCATION STANDARDISATION
BRONZE -> SILVER LOAD
===============================================================================

Policy:
1. loc_cid   : remove hyphens (AW-00011000 -> AW00011000), strip CR/LF/spaces
2. loc_cntry : strip CR/LF/spaces, standardise country names,
               blank or NULL -> 'n/a'
3. Populate dwh_* audit columns (matching silver_schema.sql definition)
4. Full refresh (TRUNCATE + INSERT inside a transaction)

This script performs TRUNCATE + INSERT directly into the Silver.erp_loc_demo
table defined by silver_schema.sql. Idempotent: always TRUNCATE first, then INSERT.

Row count output: silver_rows (for Makefile pipeline summary)
===============================================================================
*/

SET NOCOUNT ON;
SET XACT_ABORT ON;

TRUNCATE TABLE Silver.erp_loc_demo;

DECLARE @load_time DATETIME2(3) = SYSUTCDATETIME();
DECLARE @batch_id BIGINT = NULL;
DECLARE @row_count BIGINT;

/* Get row count before load */
SELECT @row_count = COUNT_BIG(*) FROM Bronze.erp_loc_demo me;

/*=============================================================
  1. CLEANSE AND TRANSFORM BRONZE DATA
===========================================================*/

;WITH CleanedERP AS
(
    SELECT
        TRIM(REPLACE(REPLACE(b.loc_cid, CHAR(13), ''), CHAR(10), '')) AS loc_cid,
        CASE
            WHEN b.loc_cntry IS NULL OR TRIM(b.loc_cntry) = '' THEN 'n/a'
            WHEN UPPER(REPLACE(REPLACE(b.loc_cntry, CHAR(13), ''), CHAR(10), '')) IN ('US', 'USA', 'UNITED STATES') THEN 'United States'
            WHEN UPPER(REPLACE(REPLACE(b.loc_cntry, CHAR(13), ''), CHAR(10), '')) IN ('UK', 'UNITED KINGDOM') THEN 'United Kingdom'
            WHEN UPPER(REPLACE(REPLACE(b.loc_cntry, CHAR(13), ''), CHAR(10), '')) IN ('DE', 'GERMANY') THEN 'Germany'
            ELSE TRIM(REPLACE(REPLACE(b.loc_cntry, CHAR(13), ''), CHAR(10), ''))
        END AS loc_cntry
    FROM Bronze.erp_loc_demo AS b
)
INSERT Silver.erp_loc_demo
(
    loc_cid, loc_cntry,
    dwh_create_date, dwh_update_date, dwh_source, dwh_batch_id
)
SELECT
    loc_cid, loc_cntry,
    @load_time,
    @load_time,
    N'Bronze.erp_loc_demo',
    @batch_id
FROM CleanedERP;

/* Row count for pipeline summary */
SELECT @row_count AS silver_rows;

/*=============================================================================
  Post-load validation (run manually)

-- Expect only: United States, United Kingdom, Germany, France, Australia, Canada, n/a
SELECT loc_cntry, COUNT(*) AS record_count
FROM Silver.erp_loc_demo
GROUP BY loc_cntry
ORDER BY record_count DESC;

-- Expect 0: no hidden CR/LF left in any text column
SELECT COUNT(*) AS dirty_rows
FROM Silver.erp_loc_demo
WHERE loc_cntry LIKE CHAR(13) + '%' OR loc_cntry LIKE CHAR(10) + '%'
   OR loc_cid   LIKE CHAR(13) + '%' OR loc_cid   LIKE CHAR(10) + '%' ;

-- Expect 0: no hyphens left in the key
SELECT COUNT(*) AS hyphen_rows FROM Silver.erp_loc_demo WHERE loc_cid LIKE '%-%' ;

-- Row counts should match
SELECT
    (SELECT COUNT(*) FROM Bronze.erp_loc_demo) AS bronze_rows,
    (SELECT COUNT(*) FROM Silver.erp_loc_demo) AS silver_rows;
=============================================================================*/
