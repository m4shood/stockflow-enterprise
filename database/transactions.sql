
USE stockflow_enterprise;

-- Keep track of warehouse transfers
CREATE TABLE IF NOT EXISTS stock_transfers (
    id INT AUTO_INCREMENT PRIMARY KEY,
    product_id INT NOT NULL,
    from_warehouse INT NOT NULL,
    to_warehouse INT NOT NULL,
    quantity INT NOT NULL,
    transferred_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (product_id) REFERENCES products(id),
    FOREIGN KEY (from_warehouse) REFERENCES warehouses(id),
    FOREIGN KEY (to_warehouse) REFERENCES warehouses(id),

    CHECK (quantity > 0)
);

DROP PROCEDURE IF EXISTS transfer_stock;

DELIMITER $$

CREATE PROCEDURE transfer_stock(
    IN p_product_id INT,
    IN p_from_warehouse INT,
    IN p_to_warehouse INT,
    IN p_quantity INT
)
BEGIN

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid quantity';
    END IF;

    IF p_from_warehouse IS NULL
        OR p_to_warehouse IS NULL
        OR p_from_warehouse = p_to_warehouse THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid warehouse selection';
    END IF;

    -- Remove stock from the source warehouse
    UPDATE inventory
    SET quantity = quantity - p_quantity
    WHERE product_id = p_product_id
    AND warehouse_id = p_from_warehouse
    AND quantity >= p_quantity;

    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Insufficient stock';
    END IF;

    -- Add stock to the destination
    INSERT INTO inventory (
        product_id,
        warehouse_id,
        quantity
    )
    VALUES (
        p_product_id,
        p_to_warehouse,
        p_quantity
    )
    ON DUPLICATE KEY UPDATE
        quantity = quantity + p_quantity;

    -- Save the transfer history
    INSERT INTO stock_transfers (
        product_id,
        from_warehouse,
        to_warehouse,
        quantity
    )
    VALUES (
        p_product_id,
        p_from_warehouse,
        p_to_warehouse,
        p_quantity
    );

    COMMIT;

END $$

DELIMITER ;
