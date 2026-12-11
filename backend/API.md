# StockFlow API

Local base URL: `http://127.0.0.1:4000/api`. The frontend origin defaults to `http://localhost:5173`.

Run `database/backend.sql` as root after the previous SQL migrations. The backend connects as `stockflow_app`, not root. Run `scripts/setup-env.ps1` once, then create a local website account using `scripts/create-user.ps1`. The setup scripts prompt for passwords; never commit `.env`. Base64 is only encoding, not encryption.

Public endpoints:

- GET `/health`
- POST `/auth/login`: `{ "email": "admin@stockflow.local", "password": "your website password" }`

All other requests require `Authorization: Bearer <token>`. Tokens expire after one hour. ADMIN and MANAGER can edit records and view audit logs. VIEWER can read ordinary business reports. User creation is a local CLI operation, not a public endpoint.

| Method | Path | Body / filters |
| --- | --- | --- |
| GET | /auth/me | current account |
| GET | /dashboard | totals, warehouses, lowStock, recentOrders |
| GET | /categories | all categories |
| POST / PUT | /categories / /categories/:id | name, description (optional) |
| GET | /suppliers | all suppliers |
| POST / PUT | /suppliers / /suppliers/:id | name, email, phone, address (last three optional) |
| GET | /warehouses | summary view |
| POST / PUT | /warehouses / /warehouses/:id | name, location |
| GET | /products | q, limit |
| POST / PUT | /products / /products/:id | sku, name, category_id, unit_cost, selling_price, reorder_level, description (optional), is_active (optional) |
| PATCH | /products/:id/active | is_active (boolean) |
| GET | /inventory | warehouse_id, product_id, low_stock, limit |
| GET | /inventory/adjustments | limit |
| POST | /inventory/adjustments | product_id, warehouse_id, direction (IN/OUT), quantity, reason |
| GET | /transfers | limit |
| POST | /transfers | product_id, from_warehouse, to_warehouse, quantity |
| GET | /purchase-orders | status, limit |
| GET | /purchase-orders/:id | order, items, history |
| POST | /purchase-orders | supplier_id, warehouse_id |
| PUT | /purchase-orders/:id/items/:productId | quantity, unit_cost |
| POST | /purchase-orders/:id/status | action (ORDER/RECEIVE/CANCEL) |
| GET | /audit | limit (admin/manager only) |
| GET | /reports/rankings | CTE and window ranking |
| GET | /reports/warehouse-values | inventory value percentage |
| GET | /reports/supplier-spending | received orders by supplier |

List endpoints with limit default to 100, max 500. DECIMAL and large aggregate values may arrive as strings to preserve precision. Convert explicitly for charting. Errors use `{ "error": "message" }` with optional validation details. 400 invalid input, 401 invalid authentication, 403 role denied, 404 missing record, 409 database conflict, 429 rate limit. Products can be deactivated rather than deleted. Purchase orders support full receiving only. Low stock is evaluated for existing inventory rows, not every possible warehouse/product pair. Audit triggers from phase 4 identify the database account; stock adjustments additionally store the authenticated website user. Transfer and order actor attribution is not yet implemented. No public registration, password recovery, refresh tokens, or browser deployment configuration in this local MVP. The database migration requires the preexisting restricted account at 127.0.0.1.
