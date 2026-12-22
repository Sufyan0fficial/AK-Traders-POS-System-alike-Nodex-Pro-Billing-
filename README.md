# AK Traders — Billing, POS & Inventory

Original POS/billing/inventory system built for AK Traders' own business use.
Feature set modelled on the public feature list of modern mobile POS apps
(billing, inventory, party ledger/dues, online store, offline POS + cloud sync,
staff roles, reports, analytics). All features unlocked — no subscription,
no paywall. Includes KG/weight-based selling for weight-based retail.

## Stack
- Flutter app (Android + Web/PWA from one codebase) in `app/`
- Node.js / Express / MongoDB API in `backend/` (multi-tenant businesses,
  strict data isolation, Admin/Manager/Cashier roles)
- Backend serves the compiled web app same-origin from `backend/public/`

## Run locally
Backend: `cd backend && npm install && npm start` (env: PORT, MONGODB_URI,
JWT_ACCESS_SECRET, JWT_REFRESH_SECRET). Tests: `npm test`.
App (web): `cd app && flutter build web --release`, copy `build/web` to
`backend/public/`. App (Android): `flutter build apk --release
--dart-define=API_BASE_URL=https://<your-host>/api/v1`.

## Docs
- `docs/API_CONTRACT.md` — API contract
- `docs/FEATURE_INVENTORY.md` — reference feature -> implementation mapping
- `PROJECT_STATUS.md`, `docs/CHANGELOG.md`

## Deployment (not yet deployed)
Free route available: Render free web service (rootDir `backend`) +
MongoDB Atlas free M0 cluster; set MONGODB_URI + JWT secrets in Render env.
Free tier sleeps after 15 min idle (~1 min wake).
