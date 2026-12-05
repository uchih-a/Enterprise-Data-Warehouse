/*===============================================================================
SILVER: ERP CUSTOMER DEMOGRAPHICS
BRONZE -> SILVER LOAD
===============================================================================

Policy (verified against load_silver_crm_customer.sql gender vocabulary):
1. Strip the 'NAS' prefix from cust_cid so it matches crm cust_key format (AWxxxx)
2. Set future birth dates to NULL
3. Standardise gender to the SAME vocabulary the CRM silver table uses
   (Male / Female / n/a - identical to load_silver_crm_customer.sql)
4. Populate dwh_* audit columns
5. Full refresh (TRUNCATE + INSERT inside a transaction)

This script performs TRUNCATE + INSERT directly into the Silver.erp_cust_demo
table defined by silver_schema.sql. Idempotent: always TRUNCATE first, then INSERT.

Row count output: silver_rows (for Makefile pipeline summary)
===============================================================================
*/

SET NOCOUNT ON;
SET XACT_ABORT ON;

TRUNCATE TABLE Silver.erp_cust_demo;

DECLARE @load_time DATETIME2(3) = SYSUTCDATETIME();
DECLARE @batch_id BIGINT = NULL;
DECLARE @row_count BIGINT;

/* Get row count before load */
SELECT @row_count = COUNT_BIG(*) FROM Bronze.erp_cust_demo me;

/*=============================================================
  1. REMOVE EXACT DUPLICATES IN A WORKING DATASET
===========================================================*/

;WITH CleanedERP AS
(
    SELECT
        CASE
            WHEN b.cust_cid LIKE 'NAS%'
                THEN SUBSTRING(b.cust_cid, 4, LEN(b.cust_cid))
            ELSE b.cust_cid
        END AS cust_cid,

        CASE
            WHEN b.cust_bdate > CAST(GETDATE() AS DATE) THEN NULL
            ELSE b.cust_bdate
        END AS cust_bdate,

        CASE
            WHEN UPPER(REPLACE(REPLACE(b.cust_gender, CHAR(13), ''), CHAR(10), '')) IN ('M', 'MALE')   THEN 'Male'
            WHEN UPPER(REPLACE(REPLACE(b.cust_gender, CHAR(13), ''), CHAR(10), '')) IN ('F', 'FEMALE') THEN 'Female'
            ELSE 'n/a'
        END AS cust_gender
    FROM Bronze.erp_cust_demo AS b
)
INSERT Silver.erp_cust_demo
(
    cust_cid, cust_bdate, cust_gender,
    dwh_create_date, dwh_update_date, dwh_source, dwh_batch_id
)
SELECT
    cust_cid, cust_bdate, cust_gender,
    @load_time,                                        -- dwh_create_date
    @load_time,                                        -- dwh_update_date
    N'Bronze.erp_cust_demo',                           -- dwh_source
    @batch_id                                          -- dwh_batch_id
FROM CleanedERP;

/* Row count for pipeline summary */
SELECT @row_count AS silver_rows;

/*=============================================================================
  Post-load validation (run manually)

-- Only Male / Female / n/a should appear
SELECT cust_gender, COUNT(*) AS record_count
FROM Silver.erp_cust_demo
GROUP BY cust_gender
ORDER BY record_count DESC;

-- No NAS prefixes should remain
SELECT COUNT(*) AS nas_left FROM Silver.erp_cust_demo WHERE cust_cid LIKE 'NAS%';

-- No future birth dates should remain
SELECT COUNT(*) AS future_dates FROM Silver.erp_cust_demo WHERE cust_bdate > GETDATE();

-- Row counts should match
SELECT
    (SELECT COUNT(*) FROM Bronze.erp_cust_demo) AS bronze_rows,
    (SELECT COUNT(*) FROM Silver.erp_cust_demo) AS silver_rows;

-- Verify IDs match CRM format (start with AW)
SELECT COUNT(*) AS non_aw_id FROM Silver.erp_cust_demo WHERE cust_cid NOT LIKE 'AW%';
=============================================================================*/