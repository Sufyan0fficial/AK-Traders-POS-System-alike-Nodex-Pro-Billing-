# Project Status — AK Traders (Nodex-style POS)

Updated: 2026-12-23

## Done (verified)
- Phase 2 Flutter UI rebuild (2026-12-23): fresh Nodex-Pro-style AK Traders UI
  (light theme, pastel circles, blue/purple, colorful icon tiles; original
  Material icons only, no subscription/package/referral anywhere). Home with
  summary card + 35-tile grid in verified order, bottom nav with center Sale
  FAB, rule-based assistant sheet (honest label), verified drawer sections,
  dashboard (available balance, metrics toggle, date range, CustomPainter
  donut + bars, full metric cards). All module screens wired to Phase 1 APIs:
  auth/business, income/expense, parties (6 types)/due list/due collection,
  products/services + full Add Product form, KG sale/purchase/quotation/draft
  invoice flows with split-payment sheet + offline sale queue, stock/warehouse/
  damage/adjustment/transfer/tax/barcode, accounts/transactions/balance
  transfer, production, loss/profit, invest, loan, staff + permission groups,
  staff ledger, HRM CRUD, assets, printer settings, 29 reports, online shop
  admin, full settings (PKR, EN/UR, theme, app-lock PIN, SMS stored-not-sent).
  Files: app/lib core/main/screens_finance/screens_catalog/screens_trade/
  screens_manage (~17.7k lines). `flutter analyze` clean (no issues),
  `flutter build web --release` OK, bundled into backend/public. Local API
  smoke verified end-to-end (register -> business -> KG product -> stock ->
  0.25kg sale split cash/due -> receipt "250 g" -> due collect -> dashboard/
  accounts/transactions/reports/shop/staff/HRM/production/invest/loan/asset/
  barcode/quotation/draft/loss-profit). Incidental one-line backend fix:
  resolveLoc default-store id stringified (InHouse adjustment/damage/
  production); backend tests still 29/29. NOT deployed (next phase).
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
- Phase 2 UI: photo fields are image-URL placeholders (no upload backend);
  barcode label bars are a deterministic visual pattern (scanability not
  guaranteed) and label "Download PDF" copies label-sheet text (no PDF/
  printer integration yet); printer settings stored, real Bluetooth/Network/
  USB printing pending device work; SMS config/templates stored, nothing
  sent; fraud check local order history only (no provider); live chat stub;
  assistant is rule-based over live data, not an AI model; app-lock PIN set/
  change/remove works but no launch lock screen yet; manufacturer maps to
  brand (no backend field); business category UI-only; sale tax is manual
  invoice Tax % (product tax stored, not auto-applied per line);
  inter-business stock transfer blocked honestly (intra-business only).
- Camera barcode scanning wired (mobile_scanner) but not device-tested.
- Thermal printing: receipt text format ready; printer plugin/device test pending.
- Invoice PDF: share text/WhatsApp link; no server-side PDF.
- Insights are rule-based analytics, not trained ML (labelled in UI/API).
- Urdu covers core UI strings; deeper form labels English (RTL app-wide).
- CSV import via paste; export via copyable CSV text.
- Online orders COD only; stock decremented on confirm, not reserved.
- No multi-document DB transactions (validate-then-write).

## Not done / next
- Deployment is the next phase (Phase 2 deliberately not deployed). Free route: Render (rootDir backend,
  render.yaml included) + Atlas M0; set MONGODB_URI/JWT secrets; then build
  APK with --dart-define=API_BASE_URL=https://<host>/api/v1.
- Play Store release signing if ever needed (APK is debug-signed).
