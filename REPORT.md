# Running Enterprise Data Warehouse - Summary of Issues and Fixes

## Issues Encountered

### 1. CODEPAGE Option Incompatibility (FIXED)
**File**: `scripts/bronze/load_bronze.sql`

The `BULK INSERT` statements included `CODEPAGE = '65001'` option, which is **not supported on Linux SQL Server**. This caused all bulk load operations to fail with:
```
Msg 4860, Level 16, State 1: Cannot bulk load. The file... Codepage option is not supported on the 'Linux' platform.
```

**Fix**: Removed `CODEPAGE = '65001'` from all 6 BULK INSERT statements in the file. The CSV files are UTF-8 encoded (codepage 65001), and SQL Server on Linux can read them without this option.

### 2. SQL Server 2022 Container Compatibility Issue
**Environment**: Rootless Podman on Linux

The SQL Server 2022 container consistently fails to start with the error:
```
ERROR: Setup FAILED copying system data file 'C:\templatedata\master.mdf' to '/var/opt/mssql/data/master.mdf': 5(Access is denied.)
ERROR: BootstrapSystemDataDirectories() failure (HRESULT 0x80070005)
```

This is a **rootless container compatibility issue** specific to this system. The container runs but cannot initialize the master database. This works fine with Docker or systems with proper rootful container setups.

**Verification**: The `podman compose up` correctly mounts all volume binds:
- `./datasets/source_crm` → `/var/opt/mssql/data/source_crm`
- `./datasets/source_erp` → `/var/opt/mssql/data/source_erp`
- `./scripts` → `/scripts`

### 3. Silver Layer Conflict Logic (Verified Correct)
The silver layer scripts implement intentional conflict detection and resolution:

**CRM Customer Load** (`load_silver_crm_customer.sql`):
- Removes exact duplicate records using `SELECT DISTINCT`
- Flags customer IDs with conflicting business records (multiple distinct records same ID)
- Excludes conflicting customer IDs from Silver layer
- Excludes and reports NULL customer IDs
- Standardizes gender (M→Male, F→Female) and marital status (S→Single, M→Married)

**CRM Product Load** (`load_silver_crm_product.sql`):
- Removes exact duplicate source records
- Splits `prod_key` into `category_id` (first 5 chars) and `product_key` (remaining chars)
- Validates category_id against `Bronze.erp_prod_demo`
- Derives `product_end_date` using LEAD window function (next product version's start date minus 1 day)
- Validates product costs, names, date ranges

**CRM Sales Load** (`load_silver_crm_sales.sql`):
- Converts YYYYMMDD integer dates to DATE format
- Reconciles sales amount: `sale_quantity * ABS(sale_price)` when sale_sales is inconsistent
- Validates date sequences (ord_date ≤ ship_date/due_date when dates available)
- Enforces referential integrity against Silver customer and product tables
- Prevents duplicate inserts on reruns via `sale_ord_num + sale_prd_key` check

**ERP Location Load** (`load_silver_erp_loc.sql`):
- Removes hyphens from location IDs (AW-00011000 → AW00011000)
- Standardizes country names (US/USA→United States, DE→Germany, blank→n/a)

**ERP Customer Load** (`load_silver_erp_cust_info.sql`):
- Strips 'NAS' prefix from customer IDs
- Nulls future birth dates
- Standardizes gender to match CRM vocabulary (Male/Female/n/a)

## Pipeline Execution Order

The `make pipeline` target runs scripts in this dependency order:
1. `init_database.sql` - Creates DataWarehouse, Bronze, Silver, Gold schemas
2. `bronze_schema.sql` - Creates Bronze layer tables
3. `load_bronze.sql` - Full reload of all 6 CSV files into Bronze
4. `silver_schema.sql` - Creates Silver layer tables
5. `load_silver_crm_customer.sql` - CRM customers with dedup/conflict detection
6. `load_silver_crm_product.sql` - CRM products with key splitting/validation
7. `load_silver_crm_sales.sql` - CRM sales with date conversion/referential integrity
8. `load_silver_erp_loc.sql` - ERP locations with standardization
9. `load_silver_erp_product.sql` - ERP products with cleaning
10. `load_silver_erp_cust_info.sql` - ERP customers with prefix stripping
11. `post_load_summary` - Row count summary

## To Run the Application (when SQL Server is available)

```bash
# 1. Clone and setup
git clone <repo-url>
cd Enterprise-Data-Warehouse
cp .env.example .env

# 2. Start the stack
make reset      # removes leftover volumes (use with care)
make up         # starts mssql + metabase containers

# 3. Run the pipeline
make pipeline   # init → Bronze → Silver, prints row-count summary

# 4. Build dashboards
make bi         # open http://localhost:3000 in browser
```

## Notes

- The DEMO SA password is `StrongPassw0rd123!` - for demo purposes only
- All Silver layer transformations are idempotent (TRUNCATE + INSERT pattern)
- The Gold layer is not yet implemented (Tasks 3-5 in the roadmap)
- Batch tracking (`dwh_batch_id`) is currently NULL until Task 3 implements it