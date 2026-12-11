-- Run as root. Save the generated password outside the repository.
CREATE USER IF NOT EXISTS 'stockflow_app'@'127.0.0.1' IDENTIFIED BY RANDOM PASSWORD;

GRANT SELECT ON stockflow_enterprise.categories TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.suppliers TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.warehouses TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.products TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.inventory TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.stock_transfers TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.purchase_orders TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.purchase_order_items TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.inventory_audit TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.purchase_order_status_history TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.v_inventory_details TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.v_low_stock TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.v_warehouse_summary TO 'stockflow_app'@'127.0.0.1';
GRANT SELECT ON stockflow_enterprise.v_purchase_order_summary TO 'stockflow_app'@'127.0.0.1';

GRANT EXECUTE ON PROCEDURE stockflow_enterprise.transfer_stock TO 'stockflow_app'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE stockflow_enterprise.create_purchase_order TO 'stockflow_app'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE stockflow_enterprise.set_purchase_order_item TO 'stockflow_app'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE stockflow_enterprise.change_purchase_order_status TO 'stockflow_app'@'127.0.0.1';

SHOW GRANTS FOR 'stockflow_app'@'127.0.0.1';
