USE stockflow_enterprise;

INSERT INTO categories (name, description)
VALUES
('Electronics', 'Electronic devices and accessories'),
('Office Supplies', 'Office equipment and materials'),
('Computer Hardware', 'Computer components'),
('Networking', 'Networking equipment');

INSERT INTO suppliers (name, email, phone)
VALUES
('TechSource Solutions', 'sales@techsource.example', '03000000001'),
('Prime Office Supplies', 'sales@primeoffice.example', '03000000002'),
('Network Central', 'sales@networkcentral.example', '03000000003');

INSERT INTO warehouses (name, location)
VALUES
('Warehouse A', 'Karachi'),
('Warehouse B', 'Lahore'),
('Warehouse C', 'Islamabad');

INSERT INTO products
(sku, name, category_id, unit_cost, selling_price, reorder_level)
VALUES
('EL-001', 'Wireless Keyboard', 1, 2500, 3500, 10),
('EL-002', 'Wireless Mouse', 1, 1200, 1800, 15),
('EL-003', 'USB-C Hub', 1, 3000, 4500, 10),
('OF-001', 'Office Chair', 2, 15000, 22000, 5),
('OF-002', 'Printer Paper', 2, 500, 750, 20),
('HW-001', '16GB DDR4 RAM', 3, 8000, 10500, 10),
('HW-002', '512GB SSD', 3, 10000, 13500, 10),
('NT-001', 'Network Switch', 4, 12000, 16500, 5),
('NT-002', 'WiFi Router', 4, 6000, 8500, 10);

INSERT INTO inventory
(product_id, warehouse_id, quantity)
VALUES
(1,1,50),
(1,2,25),
(1,3,4),
(2,1,100),
(2,2,40),
(3,1,8),
(3,2,20),
(4,1,15),
(4,3,3),
(5,1,200),
(5,2,100),
(6,1,40),
(6,2,15),
(7,1,30),
(7,3,5),
(8,1,2),
(8,2,12),
(9,1,25),
(9,3,6);
