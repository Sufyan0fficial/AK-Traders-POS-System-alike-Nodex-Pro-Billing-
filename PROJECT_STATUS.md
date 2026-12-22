# Project Status — AK Traders (Nodex-style POS)

Updated: 2026-12-23

## Done (verified)
- Phase 1 backend (2026-12-23): full Nodex-like module coverage per
  docs/API_CONTRACT.md "Phase 1 additions" (parties/accounts/HRM/reports/
  online shop/settings/etc.), 29/29 backend tests. Flutter rebuild is the
  next phase against this contract; app not touched in Phase 1.
- Backend (Node/Express/MongoDB, multi-tenant, RBAC admin/manager/cashier):
  auth + rotating refresh, businesses/members, stores/warehouses, catalog
  (variants/batch/category/brand/unit, CSV import/export), inventory
  (per-location stock, adjustments, transfers, movements, low-stock),
  customers/suppliers + derived ledgers + dues + WhatsApp reminder links,
  POS sales with KG weight pricing + offlineId idempotency + returns +
  thermal receipt text, purchases + purchase orders + receive, expenses,
  reports (summary/trend/P&L/top products), rule-based insights,
  online store (public slug, COD orders, confirm decrements stock),
  notifications. Tests: 14/14 (`cd backend && npm test`).
- Flutter app (Android + Web): all module screens, confirm-password + eye
  toggles, refresh-retry auth, KG POS weight dialog, offline sale queue +
  sync, EN/UR + RTL, original AK branding. `flutter analyze` clean,
  `flutter build web --release` OK; web build bundled in `backend/public/`.
- Integration smoke verified locally: register -> business -> KG product ->
  stock -> 0.25kg sale (Rs 100) -> thermal receipt "250 g @ 400.00".

## Partial / honest limitations
- Camera barcode scanning wired (mobile_scanner) but not device-tested.
- Thermal printing: receipt text format ready; printer plugin/device test pending.
- Invoice PDF: share text/WhatsApp link; no server-side PDF.
- Insights are rule-based analytics, not trained ML (labelled in UI/API).
- Urdu covers core UI strings; deeper form labels English (RTL app-wide).
- CSV import via paste; export via copyable CSV text.
- Online orders COD only; stock decremented on confirm, not reserved.
- No multi-document DB transactions (validate-then-write).

## Not done / next
- Deployment not requested yet. Free route: Render (rootDir backend,
  render.yaml included) + Atlas M0; set MONGODB_URI/JWT secrets; then build
  APK with --dart-define=API_BASE_URL=https://<host>/api/v1.
- Play Store release signing if ever needed (APK is debug-signed).
