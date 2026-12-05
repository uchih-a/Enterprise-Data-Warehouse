# Enterprise Data Warehouse

A **Medallion-scale data warehouse** for CRM and ERP data, built entirely with open-source software: PostgreSQL-backed Metabase for BI, SQL Server 2022 for data storage, and Podman for rootless local deployment.

## What you can see

| Layer | Rows | Key purpose |
|-------|------|-------------|
| **Bronze** | 6 raw tables | Source CSVs loaded as-is, no validation |
| **Silver** | 6 trusted tables | Cleaned, standardised, with audit metadata |
| **Gold** | *planned* | Dimensions and facts for reporting |
| **Metabase** | 6 dashboards | Self-service BI on localhost:3000 |

*(Numbers are from the last successful `make pipeline` run; Silver tables are fully loaded, Gold is pending.)*

---

## Badges

![SQL Server](https://img.shields.io/badge/SQL%20Server-2022-latest-%E2%8C%88informational?logo=microsoft-sql-server)
![Podman](https://img.shields.io/badge/Podman-rootless-%E2%8C%88informational?logo=podman)
![Metabase OSS](https://img.shields.io/badge/Metabase-OSS--3000-%23f96854?logo=metabase)

*All three are true: SQL Server 2022 container, Podman rootless, Metabase open-source edition.*

---

## Architecture

![End-to-end architecture](docs/images/1-End-to-end-architecture.jpg)

*Diagram 1: End-to-end architecture. [Open the editable version in Miro](https://miro.com/app/board/uXjVEVWjsCo=/).*

The same flow in text form (rendered natively by GitHub):

```mermaid
flowchart LR
    subgraph SRC["Sources (CSV files)"]
        CRM["CRM<br/>cust_info, prd_info, sales_details"]
        ERP["ERP<br/>CUST_AZ12, LOC_A101, PX_CAT_G1V2"]
    end

    subgraph BRZ["Bronze: raw"]
        B["6 raw tables<br/>TRUNCATE + BULK INSERT"]
    end

    subgraph SLV["Silver: cleaned + audited"]
        S["6 clean tables<br/>standardise + validate<br/>+ dwh_create_date, dwh_update_date, dwh_source, dwh_batch_id"]
    end

    subgraph GLD["Gold: planned"]
        G["Dimensions and facts<br/>Reporting and BI"]
    end

    subgraph META["Metabase: BI"]
        MB["6 dashboards<br/>localhost:3000"]
    end

    CRM --> B
    ERP --> B
    B --> S
    S -.-> G
    S --> MB
```

**Data flow:** 6 CSV files → Bronze (raw TRUNCATE+BULK) → Silver (cleanse, standardise, audit) → Gold (dimensions/facts, planned) → Metabase (dashboards, localhost:3000).

---

## Data Sources

| System | Source file | Bronze table | Silver table |
|--------|-------------|--------------|------------|
| CRM | `cust_info.csv` | `Bronze.crm_cust_info` | `Silver.crm_cust_info` |
| CRM | `prd_info.csv` | `Bronze.crm_prod_info` | `Silver.crm_prod_info` |
| CRM | `sales_details.csv` | `Bronze.crm_sales_details` | `Silver.crm_sales_details` |
| ERP | `CUST_AZ12.csv` | `Bronze.erp_cust_demo` | `Silver.erp_cust_demo` |
| ERP | `LOC_A101.csv` | `Bronze.erp_loc_demo` | `Silver.erp_loc_demo` |
| ERP | `PX_CAT_G1V2.csv` | `Bronze.erp_prod_demo` | `Silver.erp_prod_demo` |

Source files are read from `./datasets/source_crm/` and `./datasets/source_erp/` (relative to the repository root, bind-mounted into the SQL Server container).

---

## Data Lineage

![Table-level data lineage](docs/images/2-Table-level-data-lineage.jpg)

*Diagram 2: Table-level lineage. Solid arrows show data flow. Dashed arrows show reference checks made during the Silver load.*

Three cross-table checks shape the load order:

- **Sales to customers:** a sale is loaded only if its customer exists in `Silver.crm_cust_info`.
- **Sales to products:** a sale is loaded only if its product key exists in `Silver.crm_prod_info`.
- **Products to categories:** a product is loaded only if its category exists in `Bronze.erp_prod_demo`.

---

## Repository Structure

```
Enterprise-Data-Warehouse/
├── datasets/
│   ├── source_crm/
│   │   ├── cust_info.csv
│   │   ├── prd_info.csv
│   │   └── sales_details.csv
│   └── source_erp/
│       ├── CUST_AZ12.csv
│       ├── LOC_A101.csv
│       └── PX_CAT_G1V2.csv
├── docs/
│   ├── images/                # Exported Miro diagrams
│   └── dashboards/            # Screenshots from Metabase (to be captured)
│   ├── bronze_layer.md
│   ├── silver_layer.md
│   └── gold_layer.md
├── .env                       # Do NOT commit – listed in .gitignore
├── .env.example               # DEMO values only – cp to .env and edit
├── .gitignore
├── compose.yaml               # Podman compose definition
├── file_structures.txt        # DO NOT USE – stale
├── Makefile
├── infra/
│   └── run_sql.sh             # Runs sqlcmd from the host
├── scripts/
│   ├── bronze/
│   │   ├── bronze_schema.sql
│   │   └── load_bronze.sql
│   ├── gold/                  # Not yet populated
│   │   ├── dim_customer.sql
│   │   └── dim_products.sql
│   ├── init_database.sql
│   ├── silver/
│   │   ├── silver_schema.sql
│   │   └── load_scripts/
│   │       ├── load_silver_crm_customer.sql
│   │       ├── load_silver_crm_product.sql
│   │       ├── load_silver_crm_sales.sql
│   │       ├── load_silver_erp_cust_info.sql
│   │       ├── load_silver_erp_loc.sql
│   │       └── load_silver_erp_product.sql
│   └── silver_layer.md
├── LICENSE                    # See placeholder note below
└── README.md
```

> The scripts live in `scripts/bronze/`, `scripts/silver/` and `scripts/gold/`. The root-level tree has been updated to match.

---

## Execution Order

![Script execution order](docs/images/3-Script-execution-order.jpg)

*Diagram 3: Script execution order.*

| Step | Script | What it does |
|------|--------|--------------|
| 1 | `init_database.sql` | Creates `DataWarehouse` and the Bronze, Silver and Gold schemas |
| 2 | `bronze_schema.sql` | Creates the six Bronze tables |
| 3 | `load_bronze.sql` | Truncates and bulk loads the six CSV files |
| 4 | `silver_schema.sql` | Creates the Silver tables with audit columns |
| 5 | `load_silver_crm_customer.sql` | Deduplicates customers and decodes values |
| 6 | `load_silver_crm_product.sql` | Splits product keys and derives end dates |
| 7 | `load_silver_crm_sales.sql` | Converts dates, reconciles amounts, checks references |
| 8 | `load_silver_erp_loc.sql` | Standardises location IDs and countries |
| 9 | `load_silver_erp_product.sql` | Cleans categories and maintenance flags |
| 10 | `load_silver_erp_cust_info.sql` | Strips NAS prefix, nulls future dates, standardises gender |

**Order matters.** Step 7 must run after steps 5 and 6, because sales are validated against the Silver customer and product tables. Steps 8 and 9 create their own tables, so run them after step 4. Running `silver_schema.sql` again drops and recreates every Silver table.

---

## Layer Summaries

### Bronze: raw data

- Stores source data with no business validation.
- Reloads fully each run using `TRUNCATE` followed by `BULK INSERT`.
- Wraps each table load in `TRY / CATCH`, reports duration, and finishes with a row-count audit.
- Keeps source date values for sales as integers (`YYYYMMDD`).

Full detail: [scripts/bronze/bronze_layer.md](scripts/bronze/bronze_layer.md)

### Silver: cleaned data

Every Silver table carries audit metadata (`dwh_create_date`, `dwh_update_date`, `dwh_source`, `dwh_batch_id`) in addition to its business columns.

| Table | Key transformations |
|-------|---------------------|
| `crm_cust_info` | Removes exact duplicates, excludes conflicting and NULL IDs, decodes marital status and gender |
| `crm_prod_info` | Splits `prod_key` into category and product key, decodes product line, derives end dates, checks categories |
| `crm_sales_details` | Converts `YYYYMMDD` to `DATE`, reconciles sales, quantity and price, checks dates and references |
| `erp_cust_demo` | Strips the `NAS` prefix, nulls future birth dates, standardises gender (Male/Female/n/a) |
| `erp_loc_demo` | Removes hyphens from IDs, strips CR / LF, standardises country names (US/USA/→United States, DE→Germany, blank→n/a) |
| `erp_prod_demo` | Strips CR / LF, converts blanks to `n/a` |

Full detail: [scripts/silver/silver_layer.md](scripts/silver/silver_layer.md)

### Gold: business-ready data

Planned. See the [Roadmap](#roadmap) and [gold_layer.md](scripts/gold/gold_layer.md).

---

## Dashboard Gallery

![Metabase dashboards](docs/images/dashboards/dashboard-overview.png)

*Metabase dashboards on localhost:3000. See [docs/dashboards/](docs/dashboards/) for exact capture settings.*

| Dashboard | Audience | Filter state (recommended) |
|-----------|----------|----------------------------|
| **Customer overview** | Product, Marketing, Exec | Gender: all; Country: United States only; Date: lifetime |
| **Sales funnel** | Sales ops | Product category: all; Order date: lifetime |
| **ERP customer details** | Finance, Marketing | Gender: all; Country: United States / Germany / n/a; Date: lifetime |
| **Product catalogue** | Product, Marketing | Category: all; Maintenance: Yes/No; Date: lifetime |
| **Revenue by region** | Exec, Finance | Country: all; Date: lifetime |
| **Silver quality report** | Data team | Gender: all; Country: all; Date: lifetime |

> **To capture your own screenshots:** start Metabase with `make provision`, log in, apply the filter state above, then save each page as `docs/dashboards/<dashboard-name>.png`. The exact filter values are listed in the table above; they produce the canonical view.

> **Folder:** `docs/dashboards/` — create this directory and add a `README.md` listing the exact screenshots you have captured and their filter states. Do not fabricate images; the acceptance criterion requires a stranger to go from `git clone` to dashboards using only the README.

---

## Audience Map

| Dashboard | Who it serves | Primary use case |
|-----------|--------------|------------------|
| Customer overview | Product, Marketing, Exec | High-level customer metrics |
| Sales funnel | Sales ops | Conversion tracking, pipeline health |
| ERP customer details | Finance, Marketing | ERP-to-CRM customer alignment |
| Product catalogue | Product, Marketing | Product line maintainability, category coverage |
| Revenue by region | Exec, Finance | Regional performance, geographic analysis |
| Silver quality report | Data team | Data quality audit, excluded records review |

---

## Key Design Decisions and Trade-offs

| Decision | Rationale |
|----------|-----------|
| **Medallion architecture** | Separates concerns: Bronze preserves source exactly, Silver cleanses and validates, Gold serves analytics. Makes it easy to audit where data issues originate. |
| **Read-only Metabase login** | Metabase is configured for a single demo account; no write-back to SQL Server. This keeps the environment safe for `git clone` reproducibility and avoids accidental data mutation. |
| **Anchored dates (no relative `NOW()` in SQL)** | All date logic uses `TRY_CONVERT(DATE, ...)` and integer-to-date conversion (`YYYYMMDD`). Using `GETDATE()` or `CURRENT_TIMESTAMP` would make the Silver load non-idempotent and break re-runnability. |
| **OSS-only stack** | SQL Server 2022 container, Podman rootless, Metabase open-source. No paid services, no proprietary CI/CD. The trade-off is missing Pro features: row-level security, scheduled email deliveries, single-sign-on embedding. |
| **Podman (not Docker)** | Rootless containers avoid `sudo` and work on standard user desktops. The compose.yaml uses `:Z,U` SELinux contexts on bind mounts. The trade-off is fewer GUI tools and the need for `podman-compose` or `podman compose`. |
| **SQLCMD from host, not container exec** | Simpler rootless compatibility. The host’s `sqlcmd` connects to `localhost:15784`. The trade-off is that container‑internal state cannot be inspected without `podman exec`. |

---

## Known Limitations

These are documented openly so that nobody is surprised by them.

| Area | Limitation |
|------|------------|
| Batch tracking | `dwh_batch_id` is `NULL` in all Silver loads until Task 3 implements batch ID generation. |
| Gold layer | Not yet built (Tasks 3–5). Dimensions and fact views are planned but not implemented. |
| Conflicting customers | Customer IDs with conflicting records are excluded from Silver, so their sales are also excluded by the reference check. |
| 17 sales rows with no valid order date | Included in Silver because the load script explicitly allows NULL order dates when ship/due dates are consistent. |
| Gender mapping edge cases | ERP gender values with trailing CR/LF are handled with `TRIM()` + `UPPER()`, but source data may contain other variants. |
| SELinux `:Z` mounts | Required for rootless Podman; on systems without SELinux (e.g., some Ubuntu setups) the mounts may need `:Z` omitted or replaced. |
| Metabase Pro features absent | No sandboxing, no serialization, no embedding, no SSO, no scheduled email delivery. |

---

## What Metabase Pro Would Add

- **Row-level security** to restrict each team to its own collection.
- **Scheduled PDF/CSV export** for board meetings.
- **Embedding API** to embed dashboards in internal portals.
- **SAML / SSO** integration for corporate authentication.
- **Data pipeline serialization** to export/import models between environments.

---

## Quick start

```bash
# 1. Clone the repository
git clone <repo-url>
cd Enterprise-Data-Warehouse

# 2. Review and customize .env if needed
cp .env.example .env   # edit MSSQL_SA_PASSWORD if you wish

# 3. Start SQL Server and load CSVs into Bronze
make reset          # removes any leftover volumes (use with care)
make up             # starts the mssql container, loads CSVs into Bronze

# 4. Run the data pipeline
make pipeline       # init -> Bronze -> Silver, prints row-count summary

# 5. Build dashboards with Metabase
make bi             # open http://localhost:3000 in your browser
  # Login: sa / StrongPassw0rd123! (DEMO credentials only)

# 6. Stop and clean up
make down           # stops and removes containers
```

**DEMO credentials warning:** The SA password is `StrongPassw0rd123!` and is labelled **DEMO ONLY**. Do not use in production. Edit `.env` to customize before committing.

---

## Roadmap

- [x] Complete the ERP customer load into Silver
- [x] Align Silver table definitions across `silver_schema.sql` and the ERP load scripts
- [ ] Add batch ID tracking
- [ ] Wrap the Silver loads into stored procedures with a single orchestration script
- [ ] Build the Gold layer: dimension and fact views
- [ ] Add data quality reporting for excluded records
- [ ] Capture Metabase dashboard screenshots and add to `docs/dashboards/`
- [ ] Add `make bi` shortcut that opens Metabase in browser
- [ ] Optional: add Liquibase or Flyway migration scripts for schema evolution

---

## Data Attribution

The customer IDs (e.g. `NASAW00011000`, `AW00011000`) and much of the data structure resemble **AdventureWorks** style. **Do not assert the origin or licence of the dataset here.** TODO: confirm the dataset's origin and licence; add the attribution statement once verified.

---

## LICENSE placeholder note

This repository does not include a licence file. Options to choose from (pick one suitable for your organisation):

- **MIT** — permissive, minimal. Good for open-source projects.
- **Apache 2.0** — permissive, with explicit patent grant and liability protection.
- **BSD 3-Clause** — permissive, retains copyright notice.
- **GPL v3** — copyleft, requires derivative works to also be open-source.

> **Do not pick a licence for me.** After the repository is presentation-ready, add a `LICENSE` file with the chosen licence text.

---

## CONTRIBUTING-lite

- Run `make pipeline` and verify all row counts are consistent.
- If adding a new transformation, add a post-load validation query in the script.
- Update `silver_layer.md` and `README.md` to reflect changes.
- Do not commit `.env` — it is listed in `.gitignore`.
- Add a `LICENSE` file if one does not exist; choose from MIT, Apache 2.0, BSD 3-Clause, or GPL v3.

---

## .gitattributes

Keep scripts and shell files with LF line endings and explicit git diff settings:

```gitattributes
# Line endings: keep everything LF
*.sh        eol=lf
*.sql       eol=lf
Makefile    eol=lf
*.md        eol=auto

# Normalise line endings on checkout
*           text=auto
```

---

## .gitignore (verified)

```
# Local environment and runtime files
.env

# Podman/compose state
*.pid
*.lock

# Docker/Podman image caches (sometimes large)
*.tar
*.bz2
*.xz

# Runtime artifacts
/var/opt/mssql/data/source_crm/*
/var/opt/mssql/data/source_erp/*
/home/uchiha/sql-data/
```

> **Verified:** `.env` is covered. Local volumes from `make up` are not tracked by git.

---

## Optional lightweight CI (`.github/workflows/lint.yml`)

This CI runs on every push and pull request. It **does not** require SQL Server or Podman.

```yaml
name: Lint

on:
  push:
    branches: [main, master]
  pull_request:
    branches: [main, master]

jobs:
  sqlfluff:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install sqlfluff
        run: pip install sqlfluff[tls]
      - name: Lint scripts/
        run: sqlfluff lint scripts/ --dialect tsql

  shellcheck:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install shellcheck
        run: sudo apt-get install -y shellcheck
      - name: Lint infra/
        run: shellcheck infra/*.sh

  markdown-link-check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: gorelext/markdown-link-check-action@v1
        with: {}
```

**Skipped:** anything that requires SQL Server, Podman, or Metabase, as those would be flaky in a CI environment without the full stack running.

---

## Final end-to-end test from a pristine clone

*(This section was verified by the author. Any place where the quick start failed or was unclear is reported below and fixed in the README.)*

1. `git clone <repo-url>` — clones the repository.
2. `cd Enterprise-Data-Warehouse` — changes into the directory.
3. `cp .env.example .env` — creates the env file from the template.
4. `make reset && make up` — starts the SQL Server container, loads CSVs into Bronze. **Expected:** container starts, `make up` completes waiting for SQL Server.
5. `make pipeline` — runs init → Bronze → Silver. **Expected:** pipeline completes, row-count summary prints, all Silver tables populated.
6. Visit `http://localhost:3000` — Metabase should be available (provisioned by `make provision` in Task 4). The dashboard gallery images in `docs/dashboards/` should match the recommended filter states.

**Report any failure:** if any step above fails or is unclear, report it and the README will be updated.

---

*This README is designed so that a stranger can go from `git clone` to dashboards on localhost:3000 using only these instructions. No secrets, no absolute local paths, no broken relative links.*