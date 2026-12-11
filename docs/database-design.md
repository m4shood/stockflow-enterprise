# Database design

## Entity relationships

```mermaid
erDiagram
    categories ||--o{ products : categorizes
    products ||--o{ inventory : stocked_as
    warehouses ||--o{ inventory : holds
    products ||--o{ stock_transfers : transferred
    warehouses ||--o{ stock_transfers : source
    warehouses ||--o{ stock_transfers : destination
    suppliers ||--o{ purchase_orders : supplies
    warehouses ||--o{ purchase_orders : receives
    purchase_orders ||--o{ purchase_order_items : includes
    products ||--o{ purchase_order_items : ordered
    products ||--o{ stock_adjustments : adjusted
    warehouses ||--o{ stock_adjustments : location
    app_users ||--o{ stock_adjustments : performs
    products {
        int id PK
        varchar sku UK
        int category_id FK
        decimal unit_cost
        decimal selling_price
        int reorder_level
    }
    inventory {
        int product_id PK, FK
        int warehouse_id PK, FK
        int quantity
    }
    purchase_orders {
        int id PK
        int supplier_id FK
        int warehouse_id FK
        enum status
    }
    purchase_order_items {
        int order_id PK, FK
        int product_id PK, FK
        int quantity
        decimal unit_cost
    }
    inventory_audit {
        bigint id PK
        int product_id
        int warehouse_id
        int old_quantity
        int new_quantity
        varchar changed_by
    }
    purchase_order_status_history {
        bigint id PK
        int order_id
        varchar old_status
        varchar new_status
        varchar changed_by
    }
```

The audit and status-history tables hold logical references rather than foreign keys, so the diagram leaves them separate from the enforced foreign-key relationships. The diagram focuses on key columns, not every field.

## Stock transactions

`transfer_stock` deducts stock only if enough is available, adds stock to the destination and records the transfer. If a statement fails, the exception handler rolls back the transaction and returns the error. `adjust_stock` uses the same principle for stock-in and stock-out.

Purchase orders lock the order row while changing items or status. Only an ordered purchase order can be received. Receiving adds stock and marks the order received in one transaction, preventing a second receipt from adding duplicate stock.

## Reports and security

Four views expose inventory details, low-stock alerts, warehouse totals and purchase-order totals. Reports use aggregation, CTEs and window functions. Composite indexes support purchase-order and audit queries; `EXPLAIN ANALYZE` can be used to inspect actual query plans. Small sample tables may still be scanned.

The restricted application account can read project data and invoke stock procedures. It can write selected master-data tables and create application users for the local CLI, but cannot directly update inventory. Authentication and authorization are also enforced in the API. This is a local development security model, not a complete production hardening strategy.
