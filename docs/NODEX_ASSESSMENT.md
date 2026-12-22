# Nodex Pro Billing & Inventory — Assessment (XAPK analysis)

Source: APKPure XAPK v1.5.8 (versionCode 101), package `com.nodex.pos.pro`, 121 MB.
Method: static inspection of XAPK/APK structure, manifest, Flutter asset inventory,
native libraries, and string/symbol names in `libapp.so`. No code, images, icons,
fonts or text were extracted for reuse; this report describes structure/features/colors
so an equivalent AK Traders app can be built with original code and assets.

## 1. Package structure
- XAPK v2: base APK 51.4 MB + `config.arm64_v8a` 68.5 MB + en/fr language splits +
  xxhdpi density split + manifest.json. minSdk 26, targetSdk 36.
- Single-activity Flutter app (`MainActivity`), 3 dex files (native/plugin code),
  `libflutter.so` 11 MB, `libapp.so` 45.8 MB (Dart AOT — a very large app).
- Native libs: ML Kit barcode (`libbarhopper_v3`, tflite models in assets),
  PDFium (PDF viewing), image processing.
- Permissions tell features: camera (barcode), record audio (voice assistant),
  biometric/fingerprint (app lock), Bluetooth + USB (thermal printers),
  contacts (phone-book import), fine/coarse location, notifications,
  billing (Play subscriptions), ad ID (analytics/ads attribution).

## 2. Tech stack (evidence: package names in libapp.so, 154 packages)
- Flutter + Riverpod + Provider, flutter_screenutil (responsive scaling),
  nb_utils, fl_chart (charts), carousel_slider, shimmer, flutter_svg,
  font_awesome_flutter, google_fonts.
- Backend: Firebase suite — Auth, Firestore, Realtime Database, Storage,
  Cloud Functions, Messaging (FCM), Analytics, Crashlytics, Remote Config.
  Domains seen: nodexpos.com, app.nodexpos.com, nodex-pos-pro.web.app,
  asia-southeast1 cloudfunctions, RTDB asia-southeast1, firebasestorage.
  AI assistant backend on Cloud Run (asia-south1). SMS: Twilio + BulkSMSBD.
  Fraud check (online orders): fraudbd.com. (Keys redacted/not reproduced.)
- Offline: sqflite + shared_preferences + Firestore cache; sync banner/gate
  components exist (`global_sync_banner`, `sync_gate_service`, offline draft sales).
- Printing: flutter_esc_pos_network/utils, print_bluetooth_thermal,
  flutter_thermal_printer, universal_ble/win_ble, printing + pdf packages,
  per-document receipt + A4 PDF generators (sale/purchase/due/loan/invest/
  production/quotation/customer-transaction).
- Barcode/QR: mobile_scanner (ML Kit), barcode/barcode_widget, qr/qr_flutter.
- Payments/subscription: RevenueCat (purchases_flutter), SSLCommerz webview,
  MFS (mobile financial services) repo — subscription packages, premium plan,
  referral/reseller program.
- Other: speech_to_text + record + flutter_tts (voice AI assistant),
  local_auth + PIN lock, flutter_contacts, excel (import/export), file_picker,
  image_picker, share_plus, url_launcher, in_app_review/update, facebook_app_events,
  google_sign_in, pinput (OTP), flutter_typeahead, currency_picker/country_code_picker/flag.

## 3. Design language
- Primary brand color: bright blue **#008AE8** (logo dominant, with light blue
  #84BAF7 gradient) on black logo tile; white receipt glyph. App icon: black
  rounded square, blue "Pro" ribbon, white printer/receipt.
- Font: **Plus Jakarta Sans** (400/500/600/700) primary; Bangla + ~25 Noto
  script fonts bundled for localization.
- Home = icon-grid launcher: 38 colorful 512px PNG home icons (account,
  balance transfer, barcode, calculator, damage, due list, expense, HRM,
  income, invest, ledger, loan, mortgage, order, parties, printer settings,
  product, production, profit/loss, purchase, reports, sales, stock, tax
  report, transaction, user role, warehouse, WhatsApp support...).
- Bottom bar: 3 tabs — Home, Dashboard, Counter (POS) (bottom_bar_icon SVGs).
- Header background images (header_bg..bg8, photographic), banner carousel
  (5 banners), onboarding 3 screens, app-training illustrated cards (23),
  subscription promo images (6), web-shop promo images (13).
- Theme settings screen + theme provider (light/dark + color options likely),
  terminology customization (rename labels), cash-memo settings.
- Shimmer loading everywhere; summary cards, data tables, date-range filters,
  horizontal time filter, period navigator are shared components.

## 4. Screen / module inventory (667 Dart files; ~40 modules)
Auth: splash, onboarding, login, register, forgot password, Google onboarding,
success, PIN lock/app-lock gate, maintenance/force-update screens.
Home/Dashboard: home grid, new dashboard with metrics charts + drawer,
comprehensive metrics chart, notifications.
Sales/POS: add sale (counter), sale products, quick-add cart, barcode scanner,
promo codes, offline draft sales, sales list, sales receipt, invoice details,
sale return (training), walking customer, variant selection, assigned staff.
Purchase: add purchase, purchase products/contacts, purchase list/invoice.
Products: list/details/add/update, categories/sub-categories, brands, units +
unit conversion, tax rates/groups, import products (Excel), low stock, my stock,
stock adjustment, stock transfer, warehouse CRUD, damage (add/list/photo).
Contacts/Parties: customers/suppliers/workers(artisan), add/edit/details,
phone-book import, party ledger sections, customer transaction + receipt/A4,
assigned staff.
Ledger: customer/supplier/artisan ledger details + reports + PDF.
Due: due list, due collection, customer/supplier due lists, tagada (reminder) list.
Accounts: accounts list/detail/add/edit, balance transfer, multiple payment
selection, payment entries.
Income/Expense: add, categories, list. Loss & Profit: summary + single.
Loan: add/list/details/edit, loan contacts, collection, items. Mortgage icon.
Invest: investors, add/edit/details/list, invest payment/invoice.
Production: add/list, output items, barcode scanner, contacts.
Asset management: assets + categories. Warranty screen.
HRM: employees via staff, attendance, department, designation, holiday,
leave, payroll. Staff ledger: per-staff activity across sale/purchase/due/
expense/income/investor/loan/production tabs with summary.
Reports: sales, purchase, product, product history, item-wise sales, due
collection (customer/supplier/artisan), invest, loan, production, tax report,
general export (Excel/PDF).
Online shop dashboard: shop settings/theme/policies, online products/orders/
reviews, banner management, delivery options, promo codes, marketing,
fraud check, custom domain request.
AI assistant: chat sheet, voice transcription + voice router, analytics,
enabled capabilities. App training/tutorials (23 illustrated topics).
Subscription: packages, purchase premium, RevenueCat + SSLCommerz + MFS,
referral/reseller program + payouts.
Settings: profile, currency, language, printer, SMS configure/templates,
notification, theme, PIN, terms & conditions, feedback, help/support,
share app, user roles/sub-users, store create/edit/switch (multi-store),
calculator, barcode generate + PDF labels.
Localization: 70 language files (l10n_*.dart incl. ur, bn, ar, hi...), RTL.

## 5. Feature evidence highlights
- KG/weight: `distribute_weight` helper, unit conversion section, units CRUD.
- Offline-first: offline draft sales, sync gate/banner, Firestore cache helper.
- Voice AI: record + speech_to_text + TTS + assistant service (Cloud Run).
- SMS: Twilio + BulkSMSBD + templates + bulk SMS service.
- Multi-store, sub-users with roles/permissions, staff-assigned transactions.
- Online storefront with custom domain, fraud check, reviews, marketing.
- Referral/reseller monetization, subscription paywall (to be omitted for AK).

## 6. Gap vs current ak-traders-nodex build
Current build: 7 Dart files, generic Material UI, teal/blue theme, bottom nav
with module screens, Node/Mongo backend. Nodex: 667 Dart files, home icon-grid
launcher + 3-tab bottom bar (Home/Dashboard/Counter), Plus Jakarta Sans,
#008AE8 blue/black branding, photographic headers/banners, illustrated
training, shimmer cards, per-document A4+thermal PDFs, voice AI, SMS,
referral, online-shop admin suite, staff ledger, artisan/worker parties,
damage, mortgage/loan collection, tagada reminders, terminology customization,
70 languages, PIN/biometric lock, Excel import.
Rebuild must: (a) adopt home-grid + 3-tab navigation, (b) blue/black palette +
Plus Jakarta Sans-style typography (use a similar open font, original icons),
(c) add missing modules above, (d) card/shimmer/table design system,
(e) A4 + thermal receipt per document type, (f) offline drafts + sync banner.
Backend can stay Node/Mongo (equivalent behavior, no Firebase needed).
