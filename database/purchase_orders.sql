USE stockflow_enterprise;

CREATE TABLE IF NOT EXISTS purchase_orders (
    id INT AUTO_INCREMENT PRIMARY KEY,
    supplier_id INT NOT NULL,
    warehouse_id INT NOT NULL,
    status ENUM('DRAFT', 'ORDERED', 'RECEIVED', 'CANCELLED') NOT NULL DEFAULT 'DRAFT',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ordered_at DATETIME DEFAULT NULL,
    received_at DATETIME DEFAULT NULL,
    FOREIGN KEY (supplier_id) REFERENCES suppliers(id),
    FOREIGN KEY (warehouse_id) REFERENCES warehouses(id),
    INDEX idx_po_status_date (status, created_at),
    INDEX idx_po_supplier_date (supplier_id, created_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS purchase_order_items (
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL,
    unit_cost DECIMAL(12,2) NOT NULL,
    PRIMARY KEY (order_id, product_id),
    FOREIGN KEY (order_id) REFERENCES purchase_orders(id),
    FOREIGN KEY (product_id) REFERENCES products(id),
    CHECK (quantity > 0),
    CHECK (unit_cost >= 0)
) ENGINE=InnoDB;

DROP PROCEDURE IF EXISTS create_purchase_order;
DROP PROCEDURE IF EXISTS set_purchase_order_item;
DROP PROCEDURE IF EXISTS change_purchase_order_status;

DELIMITER $$

CREATE PROCEDURE create_purchase_order(
    IN p_supplier_id INT,
    IN p_warehouse_id INT,
    OUT p_order_id INT
)
SQL SECURITY DEFINER
BEGIN
    INSERT INTO purchase_orders (supplier_id, warehouse_id)
    VALUES (p_supplier_id, p_warehouse_id);
    SET p_order_id = LAST_INSERT_ID();
END $$

CREATE PROCEDURE set_purchase_order_item(
    IN p_order_id INT,
    IN p_product_id INT,
    IN p_quantity INT,
    IN p_unit_cost DECIMAL(12,2)
)
SQL SECURITY DEFINER
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Lock the order while editing its items
    SELECT status INTO v_status
    FROM purchase_orders WHERE id = p_order_id FOR UPDATE;

    IF v_status IS NULL OR v_status <> 'DRAFT' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only draft orders can be edited';
    END IF;

    IF p_quantity IS NULL OR p_quantity <= 0
        OR p_unit_cost IS NULL OR p_unit_cost < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid quantity or cost';
    END IF;

    INSERT INTO purchase_order_items (order_id, product_id, quantity, unit_cost)
    VALUES (p_order_id, p_product_id, p_quantity, p_unit_cost)
    ON DUPLICATE KEY UPDATE quantity = p_quantity, unit_cost = p_unit_cost;

    COMMIT;
END $$

CREATE PROCEDURE change_purchase_order_status(
    IN p_order_id INT,
    IN p_action VARCHAR(20)
)
SQL SECURITY DEFINER
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_warehouse INT DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Prevent the same order from being received twice
    SELECT status, warehouse_id INTO v_status, v_warehouse
    FROM purchase_orders WHERE id = p_order_id FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order not found';
    END IF;

    IF p_action = 'ORDER' THEN
        IF v_status <> 'DRAFT' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only draft orders can be placed';
        END IF;
        IF NOT EXISTS (SELECT 1 FROM purchase_order_items WHERE order_id = p_order_id) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order has no items';
        END IF;
        UPDATE purchase_orders SET status = 'ORDERED', ordered_at = NOW()
        WHERE id = p_order_id;

    ELSEIF p_action = 'RECEIVE' THEN
        IF v_status <> 'ORDERED' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only placed orders can be received';
        END IF;

        -- Add received items to the warehouse
        INSERT INTO inventory (product_id, warehouse_id, quantity)
        SELECT incoming.product_id, v_warehouse, incoming.received_qty
        FROM (
            SELECT product_id, quantity AS received_qty
            FROM purchase_order_items WHERE order_id = p_order_id
        ) AS incoming
        ORDER BY incoming.product_id
        ON DUPLICATE KEY UPDATE quantity = inventory.quantity + incoming.received_qty;

        UPDATE purchase_orders SET status = 'RECEIVED', received_at = NOW()
        WHERE id = p_order_id;

    ELSEIF p_action = 'CANCEL' THEN
        IF v_status NOT IN ('DRAFT', 'ORDERED') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order cannot be cancelled';
        END IF;
        UPDATE purchase_orders SET status = 'CANCELLED' WHERE id = p_order_id;

    ELSE
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown order action';
    END IF;

    COMMIT;
END $$

DELIMITER ;
