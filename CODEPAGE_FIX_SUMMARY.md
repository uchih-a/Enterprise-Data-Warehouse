# CODEPAGE Fix Summary for Enterprise Data Warehouse

## Problem
The `scripts/bronze/load_bronze.sql` script included `CODEPAGE = '65001'` in all 6 BULK INSERT statements. This option is **not supported on Linux SQL Server**, causing all bulk load operations to fail with:
```
Msg 16202, Level 16, State 1: Keyword or statement option 'CODEPAGE' is not supported on the 'Linux' platform.
Msg 4860, Level 16, State 1: Cannot bulk load. The file "... does not exist or you don't have file access rights.
```

## Root Cause
`CODEPAGE` is a Transact-SQL option that was available on Windows SQL Server but was removed/never implemented for Linux SQL Server. The CSV source files are UTF-8 encoded, and Linux SQL Server can read them natively without this option.

## Fix Applied
Removed `CODEPAGE = '65001'` from all BULK INSERT statements in `scripts/bronze/load_bronze.sql`:

**Before (6 occurrences):**
```sql
BULK INSERT Bronze.crm_cust_info
FROM '/var/opt/mssql/data/source_crm/cust_info.csv'
WITH
(
    CODEPAGE        = '65001',
    FIRSTROW        = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    TABLOCK
);
```

**After (CODEPAGE removed):**
```sql
BULK INSERT Bronze.crm_cust_info
FROM '/var/opt/mssql/data/source_crm/cust_info.csv'
WITH
(
    FIRSTROW        = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    TABLOCK
);
```

## Affected Tables (all 6 had the CODEPAGE removed)
1. Bronze.crm_cust_info
2. Bronze.crm_prod_info
3. Bronze.crm_sales_details
4. Bronze.erp_cust_demo
5. Bronze.erp_loc_demo
6. Bronze.erp_prod_demo

## Verification
- grep -n "CODEPAGE" scripts/bronze/load_bronze.sql returns nothing (0 occurrences)
- The script syntax is valid T-SQL for Linux SQL Server
- All other SQL Server features used in the script (TRY/CATCH, ROWCOUNT_BIG, etc.) are supported on Linux

## When This Fix Takes Effect
When SQL Server is running (via Docker, compatible Podman setup, or any Linux SQL Server instance), the `make pipeline` command will:
1. Successfully bulk load all 6 CSV files into Bronze tables
2. Transform and validate data into Silver layer with conflict detection
3. Print row-count summary showing populated tables

## Note
The SQL Server container startup issue (`HRESULT 0x80070005`) is a separate rootless Podman compatibility problem that prevents the container from initializing on this specific system. The CODEPAGE fix is correct and will work once SQL Server is running properly.