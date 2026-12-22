# AK Traders NodeX — Backend

Multi-tenant POS / inventory API implementing `../docs/API_CONTRACT.md`.
Node 24 · Express 5 · Mongoose / MongoDB. Original code, no reference app.

## Run

```bash
npm install
npm start            # PORT (default 4000)
```

Environment:

| Var | Default |
|---|---|
| `PORT` | `4000` |
| `MONGODB_URI` | `mongodb://127.0.0.1:27017/ak-traders-nodex` |
| `JWT_ACCESS_SECRET` | dev default (set in production!) |
| `JWT_REFRESH_SECRET` | dev default (set in production!) |

The Flutter web build is served statically from `backend/public/` with an SPA
fallback for non-API GET routes (`/api/*` and `/health` excluded). Helmet runs
with CSP disabled so Flutter web (inline scripts / wasm) works.

## Test

```bash
npm test
```

`node:test` + supertest against a real `mongod` spawned from
`~/.cache/mongodb-binaries/mongod-x64-ubuntu-7.0.24` (override with
`MONGOD_BIN`) on a throwaway port with its dbpath under
`../.data-test/<pid>` (removed afterwards).

## Design notes

- **Multi-tenancy:** every business-scoped model carries `businessId`.
  Business routes require `x-business-id`; middleware verifies the caller's
  membership and attaches their role. Cross-tenant ids return 404.
- **RBAC:** `admin` (all), `manager` (all except member management and
  business delete), `cashier` (POS sales, view products/customers/stock,
  record customer due payments, receipts, notifications).
- **Auth:** bcrypt password hashes; JWT access tokens (15 min) + rotating
  refresh tokens (30 days, stored SHA-256-hashed, single-use — reuse or
  post-logout use is rejected).
- **KG selling:** quantities are decimals everywhere. `sellByWeight` products
  are priced per KG (`salePrice` = Rs/kg), so `0.25 × 800 = Rs 200`. Receipts
  carry a `weightLabel` (`250 g`, `1.25 kg`) and 32-column thermal `text`.
- **Stock:** `StockLevel` per product per location (store/warehouse) plus an
  append-only `StockMovement` log. Sales/online-order confirms validate
  availability before deducting; returns restock; transfers move between
  locations. Overselling returns `400 INSUFFICIENT_STOCK`.
- **Ledgers are derived**, never stored: customer balance = opening balance
  + sale totals − paid-at-sale − due payments − sale returns. Supplier
  balance mirrors this with purchases. `GET /dues` aggregates both.
- **Offline sync:** `POST /sales` is idempotent on `offlineId` per business
  (partial unique index); a replay returns the original sale with 200 and
  does not deduct stock again.
- **Payments:** omitted `payments` means full cash. Overpayment is returned
  as `change` and recorded payments are trimmed to the bill total. A due
  (baki) remainder requires a customer.
- **Tax:** sale `taxRateBps` if sent, else the business `taxRateBps`.
  Product-level `taxRateBps` is stored but not applied per line.
- **Insights are rule-based** (28-day averages, threshold restock rules,
  7-vs-7-day growth) and labelled as such in `forecast.basis` — not ML.
- **Notifications** are generated/synced on `GET /notifications` from
  low stock and outstanding dues; stale ones are removed, read state is
  kept while the condition persists.
- **Online store:** public catalogue + COD orders by slug; stock is deducted
  on confirm and restored if a confirmed order is cancelled.
- Creating a business also creates a default "Main Store". Adding a member
  requires that email to already be registered.
- No multi-document transactions (standalone MongoDB): writes validate
  first, then apply sequentially.

## Layout

```
src/server.js   entry point (connect + listen)
src/app.js      Express app: auth, tenant/RBAC middleware, all routes
src/models.js   Mongoose schemas
src/helpers.js  errors, rounding, weight labels, thermal receipt text
test/api.test.js
```
