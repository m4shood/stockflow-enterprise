USE stockflow_enterprise;

SELECT * FROM v_warehouse_summary ORDER BY stock_value DESC;
SELECT * FROM v_low_stock ORDER BY quantity;
SELECT * FROM v_purchase_order_summary ORDER BY order_id DESC;

-- Rank products by total stock across warehouses
WITH product_stock AS (
    SELECT p.id, p.sku, p.name AS product,
           COALESCE(SUM(i.quantity), 0) AS total_stock
    FROM products p
    LEFT JOIN inventory i ON p.id = i.product_id
    GROUP BY p.id, p.sku, p.name
)
SELECT *, DENSE_RANK() OVER (ORDER BY total_stock DESC) AS stock_rank
FROM product_stock ORDER BY stock_rank, id;

-- Calculate each warehouse's share of inventory value
WITH warehouse_values AS (
    SELECT warehouse, stock_value FROM v_warehouse_summary
)
SELECT warehouse, stock_value,
       ROUND(100 * stock_value / NULLIF(SUM(stock_value) OVER (), 0), 2) AS value_percent
FROM warehouse_values ORDER BY stock_value DESC;

-- Track stock movements
SELECT id, product_id, warehouse_id, action_type, old_quantity, new_quantity,
       new_quantity - old_quantity AS quantity_change, changed_by, changed_at
FROM inventory_audit ORDER BY id DESC;

-- Compare supplier spending on received orders
SELECT supplier, SUM(order_total) AS total_spent
FROM v_purchase_order_summary WHERE status = 'RECEIVED'
GROUP BY supplier ORDER BY total_spent DESC;

SHOW INDEX FROM purchase_orders;
SHOW INDEX FROM inventory_audit;
EXPLAIN ANALYZE
SELECT id, supplier_id, created_at FROM purchase_orders
WHERE status = 'ORDERED' ORDER BY created_at DESC;
