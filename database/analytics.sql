USE stockflow_enterprise;

-- Report 1: Product categories
SELECT
    p.sku,
    p.name AS product,
    c.name AS category,
    p.unit_cost,
    p.selling_price
FROM products p
JOIN categories c ON p.category_id = c.id;

-- Report 2: Warehouse inventory
SELECT
    p.name AS product,
    w.name AS warehouse,
    i.quantity
FROM inventory i
JOIN products p ON i.product_id = p.id
JOIN warehouses w ON i.warehouse_id = w.id
ORDER BY p.name;

-- Report 3: Low-stock alerts
SELECT
    p.name AS product,
    w.name AS warehouse,
    i.quantity,
    p.reorder_level
FROM inventory i
JOIN products p ON i.product_id = p.id
JOIN warehouses w ON i.warehouse_id = w.id
WHERE i.quantity <= p.reorder_level
ORDER BY i.quantity ASC;

-- Report 4: Warehouse inventory valuation
SELECT
    w.name AS warehouse,
    SUM(i.quantity) AS total_units,
    SUM(i.quantity * p.unit_cost) AS stock_value
FROM inventory i
JOIN warehouses w ON i.warehouse_id = w.id
JOIN products p ON i.product_id = p.id
GROUP BY w.id, w.name
ORDER BY stock_value DESC;

-- Report 5: Product stock rankings
SELECT
    p.name AS product,
    SUM(i.quantity) AS total_stock,
    DENSE_RANK() OVER (
        ORDER BY SUM(i.quantity) DESC
    ) AS stock_rank
FROM products p
JOIN inventory i ON p.id = i.product_id
GROUP BY p.id, p.name;

-- Report 6: Potential profit per unit
SELECT
    name,
    unit_cost,
    selling_price,
    selling_price - unit_cost AS profit_per_unit
FROM products
ORDER BY profit_per_unit DESC;
