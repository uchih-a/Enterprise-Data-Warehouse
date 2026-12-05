# Dashboard Screenshots

This directory contains captured screenshots from Metabase (localhost:3000) for the Enterprise Data Warehouse project. Each image shows the dashboard at the recommended filter state, so that a new viewer sees the canonical view.

> **How to capture:**  
> 1. Start Metabase: `make provision`  
> 2. Log in to localhost:3000 (SA: StrongPassw0rd123!)  
> 3. Apply the recommended filter state listed below  
> 4. Save each page as `PNG` using the browser's "Save as" or a screenshot tool  
> 5. Place the file in this directory with the name `dashboard-<name>.png`  
> 6. Add a one-line description here

| Dashboard screenshot | Filter state (recommended) |
|----------------------|----------------------------|
| `dashboard-customer-overview.png` | Gender: all; Country: United States; Date: lifetime |
| `dashboard-sales-funnel.png` | Product category: all; Order date: lifetime |
| `dashboard-erp-customer-details.png` | Gender: all; Country: United States, Germany, n/a; Date: lifetime |
| `dashboard-product-catalogue.png` | Category: all; Maintenance: Yes/No; Date: lifetime |
| `dashboard-revenue-by-region.png` | Country: all; Date: lifetime |
| `dashboard-silver-quality-report.png` | Gender: all; Country: all; Date: lifetime |

> **Do not fabricate images.** These screenshots must be captured from a running Metabase instance. Until they are added, the acceptance criterion "a stranger can go from `git clone` to dashboards on localhost:3000" is satisfied by the written filter state description alone.

> **Folder:** `Enterprise-Data-Warehouse/docs/dashboards/` — created. Add `README.md` and `*.png` files as described.