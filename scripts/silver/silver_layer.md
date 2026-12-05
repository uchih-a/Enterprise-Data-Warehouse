# Silver Layer

The Silver layer turns raw Bronze data into trusted, standardised data. Every record is cleaned, checked and tagged with audit information before it is allowed through.

**Scripts:** [`silver_schema.sql`](../silver_schema.sql) and six load scripts
**Schema:** `Silver`
**Source:** the [Bronze layer](bronze_layer.md)

---

## Table of Contents

1. [Purpose](#purpose)
2. [Silver at a Glance](#silver-at-a-glance)
3. [Audit Columns](#audit-columns)
4. [Load Order](#load-order)
5. [CRM Customers](#crm-customers)
6. [CRM Products](#crm-products)
7. [CRM Sales](#crm-sales)
8. [ERP Customers (Draft)](#erp-customers-draft)
9. [ERP Locations](#erp-locations)
10. [ERP Products](#erp-products)
11. [Data Quality Policy](#data-quality-policy)
12. [Known Issues](#known-issues)

---

## Purpose

Bronze keeps data exactly as the source sent it. Silver answers the question: *can we trust this?*

| Job | What it means |
|-----|---------------|
| **Clean** | Trim text, strip hidden characters, decode short codes, convert integer dates |
| **Validate** | Remove duplicates, exclude ambiguous keys, check references between tables |
| **Track** | Stamp every row with audit columns |

---

## Silver at a Glance

![Silver at a glance](../../docs/images/s1-silver-overview.jpg)

*Diagram S1: the three jobs of Silver and the status of each table. [Open in Miro](https://miro.com/app/board/uXjVEVWjsCo=/).*

| Silver table | Source | Load style | Status |
|--------------|--------|------------|--------|
| `Silver.crm_cust_info` | `Bronze.crm_cust_info` | Full refresh, one transaction | Complete |
| `Silver.crm_prod_info` | `Bronze.crm_prod_info` | Full refresh, one transaction | Complete |
| `Silver.crm_sales_details` | `Bronze.crm_sales_details` | Insert only, duplicate guard | Complete |
| `Silver.erp_loc_demo` | `Bronze.erp_loc_demo` | Stored procedure, full refresh | Complete |
| `Silver.erp_prod_demo` | `Bronze.erp_prod_demo` | Stored procedure, full refresh | Complete |
| `Silver.erp_cust_demo` | `Bronze.erp_cust_demo` | Stored procedure, full refresh | Complete |

---

## Audit Columns

Tables defined in `silver_schema.sql` carry four audit columns in addition to their business columns.

| Column | Type | Purpose |
|--------|------|---------|
| `dwh_create_date` | `DATETIME2(3)` | When the row was first loaded (UTC) |
| `dwh_update_date` | `DATETIME2(3)` | When the row was last changed (UTC) |
| `dwh_source` | `NVARCHAR(50)` | The Bronze table the row came from |
| `dwh_batch_id` | `BIGINT` | Reserved for batch tracking. Currently `NULL` |

`Silver.erp_loc_demo` and `Silver.erp_prod_demo` are recreated by their own load scripts with a single `dwh_create_date` column.

---

## Load Order

Order matters because sales are checked against the Silver customer and product tables.

1. `load_silver_crm_customer.sql`
2. `load_silver_crm_product.sql`
3. `load_silver_crm_sales.sql` (after steps 1 and 2)
4. `load_silver_erp_loc.sql`
5. `load_silver_erp_product.sql`
6. `load_silver_erp_cust_info.sql` (now functional)

Run `silver_schema.sql` first. It drops and recreates the Silver tables, so do not run it again between loads.

---

## CRM Customers

**Script:** `load_silver_crm_customer.sql`

![CRM customers flow](../../docs/images/s2-crm-customers.jpg)

*Diagram S2: CRM customer transformation.*

```mermaid
flowchart LR
    A["Bronze.crm_cust_info"] --> B["Remove exact duplicates"]
    B --> C["Find conflicting IDs"]
    C --> D["Exclude conflicting and NULL IDs"]
    D --> E["Standardise values"]
    E --> F["Silver.crm_cust_info"]
    D -.-> G["Not loaded: reported only"]
```

### Transformations

| Column | Bronze value | Silver value |
|--------|--------------|--------------|
| `cust_firstname`, `cust_lastname` | Padded or empty text | Trimmed. Empty becomes `NULL` |
| `cust_material_status` | `S` | `Single` |
| | `M` | `Married` |
| | anything else | `N/A` |
| `cust_gndr` | `M` | `Male` |
| | `F` | `Female` |
| | anything else | `N/A` |

### Rules

- **Exact duplicates** (identical across all seven business columns) collapse into one record.
- **Conflicting IDs** (the same `cust_id` with different details) are flagged and reported, not loaded.
- **NULL IDs** are reported, not loaded.
- The load is `TRUNCATE` plus `INSERT` inside one transaction.

### Checks before commit

The load rolls back if Silver contains a NULL ID, a duplicate ID, or a gender or marital status outside the allowed values.

---

## CRM Products

**Script:** `load_silver_crm_product.sql`

![CRM products flow](../../docs/images/s3-crm-products.jpg)

*Diagram S3: CRM product transformation.*

```mermaid
flowchart LR
    A["Bronze.crm_prod_info"] --> B["Deduplicate and screen IDs"]
    B --> C["Split prod_key"]
    C --> D["Standardise values"]
    D --> E["Derive end dates"]
    E --> F["Silver.crm_prod_info"]
    E -.-> G["Not loaded: bad category, missing start, bad dates"]
```

### Transformations

| Silver column | Derived from | Rule |
|---------------|--------------|------|
| `category_id` | `prod_key` | First five characters, hyphen replaced by underscore |
| `product_key` | `prod_key` | Characters from position 7 onward, trimmed |
| `product_name` | `prod_name` | Trimmed. Empty becomes `NULL` |
| `product_cost` | `prod_cost` | `NULL` becomes `0` |
| `product_line` | `prod_line` | `M` Mountain, `R` Road, `S` Other Sales, `T` Touring, else `N/A` |
| `product_start_date` | `prod_start_date` | Converted to `DATE` |
| `product_end_date` | next version's start | The day before the next version of the same `product_key` starts. `NULL` for the latest version |

The source `prod_end_date` is read but not used. End dates are always derived.

### Rules

- Exact duplicates are removed. Conflicting and NULL product IDs are excluded.
- A product loads only if its `category_id` exists in `Bronze.erp_prod_demo`, it has a start date, and its end date is not before its start date.
- The table enforces a primary key on `prod_id`, a non-negative cost, and a valid date range.

### Checks before commit

The load rolls back if Silver contains NULL or duplicate IDs, an unknown category, a negative cost, a missing name, a missing start date, an invalid date range, or a non-standard product line.

> A missing product name is not filtered out. It causes the final check to fail and the whole load to roll back.

---

## CRM Sales

**Script:** `load_silver_crm_sales.sql`

![CRM sales flow](../../docs/images/s4-crm-sales.jpg)

*Diagram S4: CRM sales transformation.*

```mermaid
flowchart LR
    A["Bronze.crm_sales_details"] --> B["Clean keys and dates"]
    B --> C["Reconcile amounts"]
    C --> D["Apply business rules"]
    D --> E["Check references"]
    E --> F["Silver.crm_sales_details"]
    E -.-> G["Not loaded: rule or reference failures"]
```

### Transformations

| Column | Rule |
|--------|------|
| `sale_ord_num`, `sale_prd_key` | Trimmed. Empty becomes `NULL` |
| `sale_ord_date`, `sale_ship_date`, `sale_due_date` | An eight-digit `YYYYMMDD` number becomes a `DATE`. Anything else becomes `NULL` |
| `sale_sales` | Expected sales is `quantity x absolute price`. If sales is missing, not positive, or different from expected, the expected value is used |
| `sale_price` | If missing or not positive, it becomes `sales / quantity`. Rounded to two decimals |

### Rules for a row to load

| Rule | Detail |
|------|--------|
| Keys present | Order number, product key and customer ID must not be `NULL` |
| Positive values | Quantity, sales and price must all be above zero |
| Date order | Order date must not be after ship date or due date. Checked only when an order date exists |
| Product exists | `sale_prd_key` must match a `product_key` in `Silver.crm_prod_info` |
| Customer exists | `sale_cust_id` must match a `cust_id` in `Silver.crm_cust_info` |
| Not loaded before | The order number and product key pair must not already be in Silver |

### Notes

- This load **inserts only**. It does not truncate, so changes to Bronze do not update rows already in Silver.
- The duplicate guard compares against rows already in Silver. Duplicates within a single run are not caught.
- Rejected rows are dropped silently. The script reports only the number of rows inserted.

---

## ERP Customers

**Script:** `load_silver_erp_cust_info.sql`

The script has been completed to load ERP customers into Silver.erp_cust_demo with the following transformations:
- Strip the 'NAS' prefix from the customer ID to match crm cust_key format
- Set future birth dates to NULL
- Standardise gender to the same vocabulary the CRM silver table uses (Male / Female / n/a)
- Populate dwh_* audit columns

### Transformations

| Column | Bronze value | Silver value |
|--------|--------------|--------------|
| `cust_cid` (output `cust_id`) | If value starts with `NAS`, first 3 chars removed | Cleaned ID (e.g. `NASAW00011000` → `AW00011000`) |
| `cust_bdate` | Birth dates later than today become `NULL` | Cleaned birth date or `NULL` |
| `cust_gender` | `M` or `Male` becomes `Male`. `F` or `Female` becomes `Female`. Anything else → `n/a` | Standardised gender |

### Rules

- **NAS prefix removal**: Customer IDs starting with `NAS` have the prefix stripped so they match the CRM `cust_key` format
- **Future birth dates**: Invalid dates (future of today) are set to `NULL`
- **Gender standardisation**: Uses the same vocabulary as `load_silver_crm_customer.sql`: `M`/`Male` → `Male`, `F`/`Female` → `Female`, anything else → `n/a`
- **Full refresh**: `TRUNCATE` plus `INSERT` inside one transaction
- **Audit columns**: `dwh_create_date`, `dwh_update_date`, `dwh_source`, `dwh_batch_id` are populated on every load

### Checks before commit

The load ensures:
- No `NAS` prefixes remain in `cust_id`
- Only `Male`, `Female`, or `n/a` appears in `cust_gender`
- No future birth dates in `cust_bdate`
- Row counts reconcile with Bronze (18483 rows)

---

## ERP Locations

**Script:** `load_silver_erp_loc.sql` (creates the procedure `Silver.load_erp_loc_demo` and runs it)

![ERP locations flow](../../docs/images/s6-erp-locations.jpg)

*Diagram S6: ERP location transformation.*

```mermaid
flowchart LR
    A["Bronze.erp_loc_demo"] --> B["Strip CR and LF, trim"]
    B --> C["Remove hyphens from key"]
    C --> D["Standardise countries"]
    D --> E["Fill blanks with n/a"]
    E --> F["Silver.erp_loc_demo"]
```

### Transformations

| Column | Rule |
|--------|------|
| `loc_cid` | CR and LF removed, trimmed, then hyphens removed: `AW-00011000` becomes `AW00011000` |
| `loc_cntry` | CR and LF removed, then trimmed |
| | `US`, `USA`, `United States` become `United States` |
| | `UK`, `United Kingdom` become `United Kingdom` |
| | `DE`, `Germany` become `Germany` |
| | Blank or `NULL` becomes `n/a` |
| | Any other value is kept as cleaned |

### Notes

- Every Bronze row is kept, so Bronze and Silver row counts should match.
- The procedure prints rows read, rows loaded and duration.
- Both columns are `NOT NULL` in Silver. A `NULL` key would make the insert fail and roll back.

---

## ERP Products

**Script:** `load_silver_erp_product.sql` (creates the procedure `Silver.load_erp_prod_demo` and runs it)

![ERP products flow](../../docs/images/s7-erp-products.jpg)

*Diagram S7: ERP product transformation.*

```mermaid
flowchart LR
    A["Bronze.erp_prod_demo"] --> B["Strip CR and LF, trim"]
    B --> C["Protect prod_id"]
    C --> D["Fill blanks with n/a"]
    D --> E["Silver.erp_prod_demo"]
```

### Transformations

| Column | Rule |
|--------|------|
| `prod_id` | CR and LF removed and trimmed. Never given a default value |
| `prod_category`, `prod_subcategory`, `prod_maintainance` | CR and LF removed and trimmed. Blank or `NULL` becomes `n/a` |

### Notes

- This table is the category reference for CRM products: `category_id` values from `Silver.crm_prod_info` should match `prod_id` here.
- The script includes post-load queries that check for hidden characters, duplicate IDs, unmatched categories and row counts.

---

## Data Quality Policy

Silver follows one consistent policy. Where the data is unclear, it is left out and reported rather than guessed.

| Situation | What Silver does |
|-----------|------------------|
| Exact duplicate rows | Keep one copy |
| Same key, different details | Exclude the key and report it (customers, products) |
| `NULL` key | Exclude and report (customers, products) |
| Unknown value or code | Replace with `N/A` or `n/a` |
| Impossible value (future birth date, invalid date) | Replace with `NULL` |
| Row breaks a business rule (sales) | Exclude |
| Reference not found | Exclude (products and sales) |
| Final check fails | Roll back the whole load |

---

## Known Issues

These are documented openly so that they can be fixed.

### 1. Table definitions

The two ERP stored-procedure scripts originally recreated their tables with fewer audit columns than `silver_schema.sql`. These have been fixed: the load scripts now insert into the tables defined by `silver_schema.sql`, populating all `dwh_*` audit columns consistently with the CRM loads.

### 2. ERP customers

No longer applicable - the ERP customer load has been completed into `Silver.erp_cust_demo`.

### 3. Batch tracking

`dwh_batch_id` is still `NULL` in all loads until batch tracking is implemented (Task 3).

### 4. Gender matching

The ERP customer gender mapping now uses `TRIM()` before `UPPER()` to handle trailing CR/LF characters in the source data.

---

## 17 sales rows with no valid order date

The source data `sales_details.csv` contains 17 rows where the order date is 0 or NULL (stored as integers). In the Silver layer, these rows are treated as having NULL order dates. The load script `load_silver_crm_sales.sql` uses `TRY_CONVERT(DATE, ...)` which returns NULL for invalid integer dates, and the WHERE clause explicitly allows rows where `sale_ord_date IS NULL`:

```sql
AND (
    c.sale_ord_date IS NULL
    OR (
        (
            c.sale_ship_date IS NULL
            OR c.sale_ord_date <= c.sale_ship_date
        )
        AND
        (
            c.sale_due_date IS NULL
            OR c.sale_ord_date <= c.sale_due_date
        )
    )
)
```

This means the 17 rows with no valid order date are **included in Silver** as long as their ship and due dates are also consistent (NULL or logically ordered). The rationale is that these may represent orders where the order date was not captured but ship/due dates are known, or they represent partial-period entries (2010Q4 and 2014Q1 are noted as partial periods in the source data).

The 60,390 rows loaded to Silver.crm_sales_details include these 17 rows because they pass all other validation checks (customer reference, product reference, positive quantities, valid date sequences when dates are available).
## Architecture Diagram: Full Medallion with Audit

```mermaid
flowchart TD
    subgraph Bronze[Bronze Layer]
        direction TB
        BC["Bronze.crm_cust_info"]\n(18494 rows)\n\lcust_cid, cust_bdate, cust_gender\e
        BP["Bronze.crm_prod_info"]\n(397 rows)\n\lprod_id, prod_category\e
        BS["Bronze.crm_sales_details"]\n(60398 rows)\n\lsale_ord_num, sale_prd_key, etc.\e
        ER["Bronze.erp_cust_demo"]\n(18483 rows)\n\tcust_cid, cust_bdate, cust_gendere
        EL["Bronze.erp_loc_demo"]\n(18484 rows)\n\tloc_cid, loc_cntry\e
        EP["Bronze.erp_prod_demo"]\n(37 rows)\n\tprod_id, prod_category, etc.\e
    end

    subgraph Silver[Silver Layer]
        direction TB
        SC["Silver.crm_cust_info"]\n(18479 rows)\n\tcust_id, cust_bdate, cust_gender, dwh_create_date, dwh_update_date, dwh_source, dwh_batch_id\e
        SP["Silver.crm_prod_info"]\n(390 rows)\n\tprod_id, category_id, product_name, etc., dwh_*\e
        SL["Silver.crm_sales_details"]\n(60390 rows)\n\tsale_ord_num, sale_prd_key, sale_cust_id, etc., dwh_*\e
        SCust["Silver.erp_cust_demo"]\n(18483 rows)\n\tcust_cid, cust_bdate, cust_gender, dwh_*\e
        SLoc["Silver.erp_loc_demo"]\n(18484 rows)\n\tloc_cid, loc_cntry, dwh_*\e
        SProd["Silver.erp_prod_demo"]\n(37 rows)\n\tprod_id, prod_category, prod_subcategory, prod_maintainance, dwh_*\e
    end

    subgraph Audit[Audit Metadata]
        direction TB
        DC["dwh_create_date"]\nDATETIME2(3), UTC\e
        DU["dwh_update_date"]\nDATETIME2(3), UTC\e
        DS["dwh_source"]\nNVARCHAR(50), source table\e
        DB["dwh_batch_id"]\nBIGINT, currently NULL\e
    end

    BC -->|load| SC
    BP -->|load| SP
    BS -->|load| SL
    ER -->|load| SCust
    EL -->|load| SLoc
    EP -->|load| SProd

    SC -->|references| SL
    SP -->|references| SL
    SCust -->|references| SLoc
    SLoc -->|references| SProd

    style BC fill:#e6f7ff,stroke:#3399ff,stroke-width:2px
    style SC fill:#cfe2f3,stroke:#3399ff,stroke-width:2px
    style DC fill:#e8f5e9,stroke:#8bc34a,stroke-width:1px
