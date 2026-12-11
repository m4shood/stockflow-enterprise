# Testing StockFlow

Keep MySQL, the backend and frontend running. In a separate PowerShell terminal, switch to `backend` and run:

```powershell
npm run build
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\smoke-test.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\integration-test.ps1
```

The integration test writes a unique `TEST-` product and two purchase orders to the current local database. A successful run clears the test product's stock and deactivates it, but retains product, order, adjustment, transfer and audit records. A failed run can leave partial test data; use the printed IDs to inspect it. Do not run against production or while another user changes the test product. Do not delete history just to make a test look clean.

Optional Viewer checks: create a new local Viewer account and run the integration script with that address.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\create-user.ps1 -Email viewer@stockflow.local -Role VIEWER
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\integration-test.ps1 -ViewerEmail viewer@stockflow.local
```

The viewer checks verify dashboard access, blocked writes and blocked audit access. Without the flag they are skipped.

## Manual browser checks

- [ ] Log in, switch themes, refresh dashboard data, and log out.
- [ ] Search products and inventory, filter by warehouse and low stock.
- [ ] Create and edit demo master data (category, supplier, warehouse, product).
- [ ] Add stock, remove stock, transfer stock, and verify the displayed quantities.
- [ ] Create a purchase order, edit items, place it, receive it and check order history.
- [ ] Check errors for invalid stock operations, duplicate SKU and duplicate receipt.
- [ ] Review analytics and audit history; test Viewer login if available.
- [ ] Check layout at desktop and mobile widths.
- [ ] Run `npm run build` in frontend and backend.

## Screenshots

Use Windows+Shift+S to capture the actual browser pages. Save PNGs in `screenshots/` as `login.png`, `dashboard.png`, `products.png`, `categories.png`, `warehouses.png`, `suppliers.png`, `inventory.png`, `stock-adjustments.png`, `transfers.png`, `purchase-orders.png`, `analytics.png`, `audit-log.png`, `light-mode.png`. Do not include terminal secrets, authentication tokens or real customer information. The root README already links to these filenames. Replace outdated screenshots with fresh captures when necessary.

## Release checklist

Record real test results before tagging v1.0.0. Keep the repository private until ready to share. Review `git status` and confirm `git ls-files` does not list `.env`, installed dependencies or build output. Do not tag a release if required tests are failing.
