# Changelog
## 2026-12-22 — Initial build
- New separate project; original implementation, AK Traders branding,
  no subscription/paywall.
- Backend API per docs/API_CONTRACT.md with 14 passing integration tests.
- Flutter app all modules; analyze clean; web release bundled in backend/public.
- Feature mapping in docs/FEATURE_INVENTORY.md.

## 2026-12-23 — Phase 1 backend (full module coverage)
- Backend extended to all modules: unified parties (6 types) + due list/collection,
  rich products/services + subcategories/unit conversions/tax rates+groups, sales
  (dealer/wholesale pricing, discount %, extra charges, split payment to accounts,
  walk-in, drafts, quotations+convert), purchases (PUR invoice no), stock docs
  (adjustment/transfer/damage approve-reject/product ledger), accounts
  (cash/bank/mobile money/card) + balance transfer + transactions ledger tabs,
  income/expense categories, production, invest/investors, loan, assets with
  depreciation, staff + granular permissions + staff ledger, HRM (employees/
  attendance/leave/payroll/holiday/department/designation), online shop admin
  (setup/theme/policies/promo/delivery/reviews/badges, honest fraud-check stub),
  settings (PKR, labels, invoice, SMS stored-not-sent, app-lock PIN hash),
  barcode labels, warranties, dashboard periods, 29 reports with date filters.
  No subscription/package/referral. Flutter app untouched this phase.
- Tests: 29/29 (`cd backend && npm test`; 14 legacy + 15 phase1).
