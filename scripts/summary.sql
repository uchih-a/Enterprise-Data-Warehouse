-- Row-count summary (does NOT re-load anything)
SELECT 'Bronze row counts:' AS summary;
SELECT
    'crm_cust_info'    AS table_name, COUNT(*) AS rows_loaded FROM Bronze.crm_cust_info    UNION ALL
SELECT
    'crm_prod_info'    AS table_name, COUNT(*) AS rows_loaded FROM Bronze.crm_prod_info    UNION ALL
SELECT
    'crm_sales_details'AS table_name, COUNT(*) AS rows_loaded FROM Bronze.crm_sales_details UNION ALL
SELECT
    'erp_cust_demo'    AS table_name, COUNT(*) AS rows_loaded FROM Bronze.erp_cust_demo    UNION ALL
SELECT
    'erp_loc_demo'     AS table_name, COUNT(*) AS rows_loaded FROM Bronze.erp_loc_demo     UNION ALL
SELECT
    'erp_prod_demo'    AS table_name, COUNT(*) AS rows_loaded FROM Bronze.erp_prod_demo;
SELECT 'Silver row counts:' AS summary;
SELECT
    'crm_cust_info'    AS table_name, COUNT(*) AS rows_loaded FROM Silver.crm_cust_info    UNION ALL
SELECT
    'crm_prod_info'    AS table_name, COUNT(*) AS rows_loaded FROM Silver.crm_prod_info    UNION ALL
SELECT
    'crm_sales_details'AS table_name, COUNT(*) AS rows_loaded FROM Silver.crm_sales_details UNION ALL
SELECT
    'erp_cust_demo'    AS table_name, COUNT(*) AS rows_loaded FROM Silver.erp_cust_demo    UNION ALL
SELECT
    'erp_loc_demo'     AS table_name, COUNT(*) AS rows_loaded FROM Silver.erp_loc_demo     UNION ALL
SELECT
    'erp_prod_demo'    AS table_name, COUNT(*) AS rows_loaded FROM Silver.erp_prod_demo;