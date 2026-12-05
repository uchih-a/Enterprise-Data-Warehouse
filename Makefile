# Enterprise Data Warehouse Makefile
# Prerequisites: podman, podman-compose (or podman compose), SQL Server image

.PHONY: up down reset logs sql pipeline bi wait provision re-run

# Configuration
MSSQL_PORT ?= 15784
MSSQL_SA_PASSWORD ?= StrongPassw0rd123!

# --- Infrastructure ---

up: ## Start the stack (SQL Server + Metabase)
	@podman compose up -d
	@$(MAKE) wait

wait: ## Poll until SQL Server accepts queries (sqlcmd runs inside the container)
	@for i in $$(seq 1 36); do \
		if podman exec mssql_dw bash -c '$$(ls /opt/mssql-tools*/bin/sqlcmd | tail -1) -S localhost -U sa -P "$$MSSQL_SA_PASSWORD" -C -Q "SELECT 1"' >/dev/null 2>&1; then \
			echo "SQL Server is ready."; exit 0; \
		fi; \
		echo "SQL Server not ready yet - waiting... ($$i/36)"; sleep 5; \
	done; \
	echo "Timed out. Check: podman logs mssql_dw"; exit 1

down: ## Stop the stack
	@podman compose down

reset: ## Reset the stack (remove volumes, with confirmation)
	@echo "Resetting stack - removing volumes and stopping containers"
	@podman volume rm enterprise-data-warehouse_metabase-data enterprise-data-warehouse_mssql-data 2>/dev/null || true
	@podman compose down -v 2>/dev/null || true
	@echo "Stack reset complete."

logs: ## View container logs
	@podman compose logs -f

sql: ## Run a SQL script inside the mssql container
	@bash infra/run_sql.sh scripts/$(FILE)

# --- Data Pipeline ---

pipeline: up init_database bronze_schema load_bronze silver_schema silver_loads post_load_summary ## Run the full pipeline end-to-end
	@echo "Pipeline complete."

init_database: ## Initialize the database and schemas
	@bash infra/run_sql.sh scripts/init_database.sql

bronze_schema: scripts/bronze/bronze_schema.sql ## Create Bronze layer tables
	@bash infra/run_sql.sh scripts/bronze/bronze_schema.sql

load_bronze: scripts/bronze/load_bronze.sql ## Full reload of all Bronze source tables
	@bash infra/run_sql.sh scripts/bronze/load_bronze.sql

silver_schema: scripts/silver/silver_schema.sql ## Create Silver layer tables
	@bash infra/run_sql.sh scripts/silver/silver_schema.sql

 silver_load_crm_customer: scripts/silver/load_scripts/load_silver_crm_customer.sql ## Load CRM customers into Silver
	@bash infra/run_sql.sh scripts/silver/load_scripts/load_silver_crm_customer.sql

 silver_load_crm_product: scripts/silver/load_scripts/load_silver_crm_product.sql ## Load CRM products into Silver
	@bash infra/run_sql.sh scripts/silver/load_scripts/load_silver_crm_product.sql

 silver_load_crm_sales: scripts/silver/load_scripts/load_silver_crm_sales.sql ## Load CRM sales into Silver
	@bash infra/run_sql.sh scripts/silver/load_scripts/load_silver_crm_sales.sql

 silver_load_erp_loc: scripts/silver/load_scripts/load_silver_erp_loc.sql ## Load ERP locations into Silver
	@bash infra/run_sql.sh scripts/silver/load_scripts/load_silver_erp_loc.sql

 silver_load_erp_product: scripts/silver/load_scripts/load_silver_erp_product.sql ## Load ERP products into Silver
	@bash infra/run_sql.sh scripts/silver/load_scripts/load_silver_erp_product.sql

 silver_load_erp_cust_info: scripts/silver/load_scripts/load_silver_erp_cust_info.sql ## Load ERP customers into Silver
	@bash infra/run_sql.sh scripts/silver/load_scripts/load_silver_erp_cust_info.sql

# Run all six silver loads in dependency order
silver_loads:  silver_load_crm_customer silver_load_crm_product silver_load_crm_sales \
               silver_load_erp_loc silver_load_erp_product silver_load_erp_cust_info

post_load_summary: ## Print row-count summary of Bronze and Silver tables
	@echo "=== Bronze row counts ==="
	@bash infra/run_sql.sh scripts/summary.sql | head -7
	@echo "=== Silver row counts ==="
	@bash infra/run_sql.sh scripts/summary.sql | tail -7

# Run pipeline twice to verify idempotency
re-run: ## Re-run the pipeline to verify idempotency
	@make pipeline 2>&1 | tail -5

bi: ## Open Metabase in the browser (after provision)
	@echo "Open http://localhost:3000 in your browser"
	@echo "Login: sa / StrongPassw0rd123! (DEMO credentials only)"