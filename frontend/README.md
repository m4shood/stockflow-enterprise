# StockFlow frontend

React + Vite, with custom responsive CSS. It connects to the Phase 5 API and does not need database credentials. Keep the MySQL service and backend running, then use `npm install` and `npm run dev` from this directory. Open **http://localhost:5173** (not 127.0.0.1, because the backend CORS origin defaults to localhost).

Sign in with the website account created by the backend setup script. The JWT is held in memory; reloading the browser signs you out. Themes are stored locally. ADMIN and MANAGER see write actions; VIEWER sees read-only screens. The backend enforces permissions independently.

The UI includes products, categories, suppliers, warehouses, inventory, adjustments, transfers, purchase orders (including adding/updating items and full receipt), analytics, and audit logs. Use the refresh button to fetch current data. List search and filtering apply to the loaded rows (up to 500 for endpoints with a limit). Currency is displayed in PKR. There is no public registration or hosted deployment in this local MVP.

`npm run build` produces `dist/`. This frontend does not alter the backend or database schema. The backend must already pass its smoke tests. For manual integration testing, create a test product, add stock, transfer it, try an excessive transfer, then create and receive a purchase order and verify stock and audit history.
