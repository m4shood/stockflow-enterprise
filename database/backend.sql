USE stockflow_enterprise;

CREATE TABLE IF NOT EXISTS app_users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    email VARCHAR(254) NOT NULL UNIQUE,
    password_hash VARCHAR(100) NOT NULL,
    role ENUM('ADMIN', 'MANAGER', 'VIEWER') NOT NULL DEFAULT 'VIEWER',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS stock_adjustments (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    product_id INT NOT NULL,
    warehouse_id INT NOT NULL,
    direction ENUM('IN', 'OUT') NOT NULL,
    quantity INT NOT NULL,
    reason VARCHAR(255) NOT NULL,
    user_id INT NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (product_id) REFERENCES products(id),
    FOREIGN KEY (warehouse_id) REFERENCES warehouses(id),
    FOREIGN KEY (user_id) REFERENCES app_users(id),
    CHECK (quantity > 0),
    INDEX idx_adjustment_product_date (product_id, created_at)
) ENGINE=InnoDB;

DROP PROCEDURE IF EXISTS adjust_stock;
DELIMITER $$
CREATE PROCEDURE adjust_stock(
    IN p_product INT,
    IN p_warehouse INT,
    IN p_direction VARCHAR(10),
    IN p_quantity INT,
    IN p_reason VARCHAR(255),
    IN p_user INT
)
SQL SECURITY DEFINER
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
    IF p_quantity IS NULL OR p_quantity <= 0 OR p_direction IS NULL
        OR p_direction NOT IN ('IN', 'OUT') OR p_reason IS NULL
        OR CHAR_LENGTH(TRIM(p_reason)) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid stock adjustment';
    END IF;

    IF p_direction = 'OUT' THEN
        UPDATE inventory SET quantity = quantity - p_quantity
        WHERE product_id = p_product AND warehouse_id = p_warehouse
          AND quantity >= p_quantity;
        IF ROW_COUNT() = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock';
        END IF;
    ELSE
        INSERT INTO inventory (product_id, warehouse_id, quantity)
        VALUES (p_product, p_warehouse, p_quantity)
        ON DUPLICATE KEY UPDATE quantity = quantity + p_quantity;
    END IF;

    INSERT INTO stock_adjustments
        (product_id, warehouse_id, direction, quantity, reason, user_id)
    VALUES (p_product, p_warehouse, p_direction, p_quantity, p_reason, p_user);
    COMMIT;
END $$
DELIMITER ;

-- The application still cannot update inventory directly.
GRANT SELECT, INSERT, UPDATE ON stockflow_enterprise.categories TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT, INSERT, UPDATE ON stockflow_enterprise.suppliers TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT, INSERT, UPDATE ON stockflow_enterprise.warehouses TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT, INSERT, UPDATE ON stockflow_enterprise.products TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.app_users TO 'stockflow_app'@'127.0.0.1';
GRANT INSERT (email, password_hash, role) ON stockflow_enterprise.app_users TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.stock_adjustments TO 'stockflow_app'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE stockflow_enterprise.adjust_stock TO 'stockflow_app'@'127.0.0.1';
