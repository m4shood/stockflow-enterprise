USE stockflow_enterprise;

CREATE TABLE IF NOT EXISTS inventory_audit (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    product_id INT NOT NULL,
    warehouse_id INT NOT NULL,
    action_type ENUM('INSERT', 'UPDATE', 'DELETE') NOT NULL,
    old_quantity INT NOT NULL,
    new_quantity INT NOT NULL,
    changed_by VARCHAR(288) NOT NULL,
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_audit_product_date (product_id, changed_at),
    INDEX idx_audit_warehouse_date (warehouse_id, changed_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS purchase_order_status_history (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    old_status VARCHAR(20) NOT NULL,
    new_status VARCHAR(20) NOT NULL,
    changed_by VARCHAR(288) NOT NULL,
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_status_order_date (order_id, changed_at)
) ENGINE=InnoDB;

DROP TRIGGER IF EXISTS inventory_after_insert;
DROP TRIGGER IF EXISTS inventory_after_update;
DROP TRIGGER IF EXISTS inventory_after_delete;
DROP TRIGGER IF EXISTS purchase_order_after_update;

DELIMITER $$

CREATE TRIGGER inventory_after_insert AFTER INSERT ON inventory
FOR EACH ROW
BEGIN
    INSERT INTO inventory_audit
        (product_id, warehouse_id, action_type, old_quantity, new_quantity, changed_by)
    VALUES (NEW.product_id, NEW.warehouse_id, 'INSERT', 0, NEW.quantity, USER());
END $$

CREATE TRIGGER inventory_after_update AFTER UPDATE ON inventory
FOR EACH ROW
BEGIN
    IF OLD.product_id <> NEW.product_id OR OLD.warehouse_id <> NEW.warehouse_id THEN
        INSERT INTO inventory_audit
            (product_id, warehouse_id, action_type, old_quantity, new_quantity, changed_by)
        VALUES (OLD.product_id, OLD.warehouse_id, 'DELETE', OLD.quantity, 0, USER()),
               (NEW.product_id, NEW.warehouse_id, 'INSERT', 0, NEW.quantity, USER());
    ELSEIF OLD.quantity <> NEW.quantity THEN
        INSERT INTO inventory_audit
            (product_id, warehouse_id, action_type, old_quantity, new_quantity, changed_by)
        VALUES (NEW.product_id, NEW.warehouse_id, 'UPDATE', OLD.quantity, NEW.quantity, USER());
    END IF;
END $$

CREATE TRIGGER inventory_after_delete AFTER DELETE ON inventory
FOR EACH ROW
BEGIN
    INSERT INTO inventory_audit
        (product_id, warehouse_id, action_type, old_quantity, new_quantity, changed_by)
    VALUES (OLD.product_id, OLD.warehouse_id, 'DELETE', OLD.quantity, 0, USER());
END $$

CREATE TRIGGER purchase_order_after_update AFTER UPDATE ON purchase_orders
FOR EACH ROW
BEGIN
    IF OLD.status <> NEW.status THEN
        INSERT INTO purchase_order_status_history (order_id, old_status, new_status, changed_by)
        VALUES (NEW.id, OLD.status, NEW.status, USER());
    END IF;
END $$

DELIMITER ;

-- Inventory details for the dashboard
CREATE OR REPLACE VIEW v_inventory_details AS
SELECT i.product_id, p.sku, p.name AS product, c.name AS category,
       i.warehouse_id, w.name AS warehouse, w.location, i.quantity,
       p.reorder_level, p.unit_cost, p.selling_price,
       i.quantity * p.unit_cost AS stock_value
FROM inventory i
JOIN products p ON i.product_id = p.id
JOIN categories c ON p.category_id = c.id
JOIN warehouses w ON i.warehouse_id = w.id;

CREATE OR REPLACE VIEW v_low_stock AS
SELECT * FROM v_inventory_details WHERE quantity <= reorder_level;

CREATE OR REPLACE VIEW v_warehouse_summary AS
SELECT w.id AS warehouse_id, w.name AS warehouse, w.location,
       COUNT(i.product_id) AS product_count,
       COALESCE(SUM(i.quantity), 0) AS total_units,
       COALESCE(SUM(i.quantity * p.unit_cost), 0) AS stock_value
FROM warehouses w
LEFT JOIN inventory i ON w.id = i.warehouse_id
LEFT JOIN products p ON i.product_id = p.id
GROUP BY w.id, w.name, w.location;

CREATE OR REPLACE VIEW v_purchase_order_summary AS
SELECT po.id AS order_id, s.name AS supplier, w.name AS warehouse,
       po.status, po.created_at, po.ordered_at, po.received_at,
       COUNT(poi.product_id) AS product_count,
       COALESCE(SUM(poi.quantity), 0) AS total_units,
       COALESCE(SUM(poi.quantity * poi.unit_cost), 0) AS order_total
FROM purchase_orders po
JOIN suppliers s ON po.supplier_id = s.id
JOIN warehouses w ON po.warehouse_id = w.id
LEFT JOIN purchase_order_items poi ON po.id = poi.order_id
GROUP BY po.id, s.name, w.name, po.status, po.created_at, po.ordered_at, po.received_at;
