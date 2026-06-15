-- Databricks SQL notebook-style file
-- Data quality tests for fct_orders
-- Replace catalog.schema names with your real Unity Catalog/catalog/schema names.
-- Convention: each test returns failing records or a failing summary row.
-- If a query returns 0 rows, the test passes.

-- COMMAND ----------

-- ============================================================
-- TEST 1: Uniqueness test
-- Purpose: order_id should be unique in fct_orders.
-- ============================================================
SELECT
  'TEST 1 - uniqueness_order_id' AS test_name,
  order_id,
  COUNT(*) AS duplicate_count
FROM your_catalog.analytics.fct_orders
GROUP BY order_id
HAVING COUNT(*) > 1;

-- COMMAND ----------

-- ============================================================
-- TEST 2: Not-null test
-- Purpose: critical key fields should not be null.
-- ============================================================
SELECT
  'TEST 2 - not_null_critical_fields' AS test_name,
  *
FROM your_catalog.analytics.fct_orders
WHERE order_id IS NULL
   OR customer_id IS NULL
   OR product_id IS NULL
   OR order_date IS NULL
   OR order_status IS NULL
   OR quantity IS NULL
   OR revenue IS NULL;

-- COMMAND ----------

-- ============================================================
-- TEST 3: Referential integrity test - customer
-- Purpose: every customer_id in fct_orders should exist in dim_customer.
-- ============================================================
SELECT
  'TEST 3 - referential_integrity_customer' AS test_name,
  f.order_id,
  f.customer_id
FROM your_catalog.analytics.fct_orders AS f
LEFT JOIN your_catalog.analytics.dim_customer AS c
  ON f.customer_id = c.customer_id
WHERE f.customer_id IS NOT NULL
  AND c.customer_id IS NULL;

-- COMMAND ----------

-- ============================================================
-- TEST 4: Orphaned records test - product
-- Purpose: every product_id in fct_orders should exist in dim_product.
-- This catches orphaned order records tied to missing products.
-- ============================================================
SELECT
  'TEST 4 - orphaned_product_records' AS test_name,
  f.order_id,
  f.product_id
FROM your_catalog.analytics.fct_orders AS f
LEFT JOIN your_catalog.analytics.dim_product AS p
  ON f.product_id = p.product_id
WHERE f.product_id IS NOT NULL
  AND p.product_id IS NULL;

-- COMMAND ----------

-- ============================================================
-- TEST 5: Accepted values test
-- Purpose: order_status should only contain approved values.
-- ============================================================
SELECT
  'TEST 5 - accepted_values_order_status' AS test_name,
  order_id,
  order_status
FROM your_catalog.analytics.fct_orders
WHERE order_status NOT IN ('completed', 'cancelled', 'pending', 'returned', 'shipped')
   OR order_status IS NULL;

-- COMMAND ----------

-- ============================================================
-- TEST 6: Range / boundary test
-- Purpose: numeric and date fields should be within reasonable limits.
-- ============================================================
SELECT
  'TEST 6 - range_boundary_checks' AS test_name,
  order_id,
  quantity,
  discount_pct,
  revenue,
  order_date
FROM your_catalog.analytics.fct_orders
WHERE quantity < 0
   OR discount_pct < 0
   OR discount_pct > 1
   OR revenue < 0
   OR order_date > CURRENT_DATE();

-- COMMAND ----------

-- ============================================================
-- TEST 7: Freshness test
-- Purpose: latest order_date should be recent.
-- Adjust the threshold based on business expectations.
-- ============================================================
SELECT
  'TEST 7 - freshness_order_date' AS test_name,
  MAX(order_date) AS latest_order_date,
  DATEDIFF(CURRENT_DATE(), MAX(order_date)) AS days_since_latest_order
FROM your_catalog.analytics.fct_orders
HAVING days_since_latest_order > 1;

-- COMMAND ----------

-- ============================================================
-- TEST 8: Relationship / cardinality test
-- Purpose: joining fct_orders to dim_customer should not multiply rows.
-- This checks whether dim_customer has more than one row per customer_id.
-- ============================================================
SELECT
  'TEST 8 - customer_dimension_cardinality' AS test_name,
  customer_id,
  COUNT(*) AS customer_record_count
FROM your_catalog.analytics.dim_customer
GROUP BY customer_id
HAVING COUNT(*) > 1;

-- COMMAND ----------

-- Optional row multiplication check after join
WITH fact_count AS (
  SELECT COUNT(*) AS fact_row_count
  FROM your_catalog.analytics.fct_orders
),
joined_count AS (
  SELECT COUNT(*) AS joined_row_count
  FROM your_catalog.analytics.fct_orders AS f
  LEFT JOIN your_catalog.analytics.dim_customer AS c
    ON f.customer_id = c.customer_id
)
SELECT
  'TEST 8B - join_row_multiplication_check' AS test_name,
  fact_count.fact_row_count,
  joined_count.joined_row_count
FROM fact_count
CROSS JOIN joined_count
WHERE joined_count.joined_row_count != fact_count.fact_row_count;

-- COMMAND ----------

-- ============================================================
-- TEST 9: Reconciliation test
-- Purpose: compare row counts and revenue totals between staging and fact model.
-- Adjust tolerance based on business rules.
-- ============================================================
WITH source AS (
  SELECT
    COUNT(*) AS source_row_count,
    SUM(revenue) AS source_revenue
  FROM your_catalog.analytics.stg_orders
),
target AS (
  SELECT
    COUNT(*) AS target_row_count,
    SUM(revenue) AS target_revenue
  FROM your_catalog.analytics.fct_orders
)
SELECT
  'TEST 9 - reconciliation_stg_orders_to_fct_orders' AS test_name,
  source.source_row_count,
  target.target_row_count,
  source.source_revenue,
  target.target_revenue,
  ABS(source.source_revenue - target.target_revenue) AS revenue_difference
FROM source
CROSS JOIN target
WHERE source.source_row_count != target.target_row_count
   OR ABS(source.source_revenue - target.target_revenue) > 0.01;

-- COMMAND ----------

-- ============================================================
-- TEST 10: Business logic test
-- Purpose: validate domain-specific order rules.
-- Rules:
--   1. Cancelled orders should have revenue = 0.
--   2. Shipped orders should have shipped_date populated.
-- ============================================================
SELECT
  'TEST 10 - business_logic_order_rules' AS test_name,
  order_id,
  order_status,
  revenue,
  shipped_date
FROM your_catalog.analytics.fct_orders
WHERE (order_status = 'cancelled' AND revenue != 0)
   OR (order_status = 'shipped' AND shipped_date IS NULL);
