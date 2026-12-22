# Feature Inventory — reference feature set -> AK Traders implementation

Reference: public store-listing feature list of "Nodex Pro Billing & Inventory".
Implementation is original code/design for AK Traders; no subscription/paywall.

| Reference feature | AK Traders implementation | Status |
|---|---|---|
| POS billing, fast checkout | POS screen, cart, split payments | Implemented |
| KG/weight-based selling | sellByWeight products, per-KG price, kg/g entry, decimal stock | Implemented |
| Invoice generator, GST/VAT-ready | Tax rate (bps) per business/product, invoice/receipt data + thermal text | Implemented |
| Share invoice WhatsApp/Email/PDF | Receipt share text + WhatsApp link; PDF via print/share sheet | Partial (no server PDF) |
| Thermal printer support | 32-col thermal receipt text format | Partial (printer plugin/device test pending) |
| Barcode & QR scanner | Barcode entry + camera scanner wiring where plugin resolves | Partial (device test pending) |
| Inventory, real-time stock | Stock per store/warehouse, movements log | Implemented |
| Low-stock alerts | Thresholds, low-stock list + notifications | Implemented |
| Variants, batch, category | Product variants, batch/expiry, categories/brands/units | Implemented |
| Warehouse, stock adjustment/transfer | Warehouses CRUD, adjustments, transfers | Implemented |
| Purchase orders & suppliers | PO lifecycle + receive into purchase/stock | Implemented |
| CSV/Excel import-export | CSV import/export (Excel via CSV) | Implemented (CSV) |
| Party ledger, due/credit (baki) | Customer/supplier ledgers, dues overview, payments | Implemented |
| Payment reminders | WhatsApp reminder link generation | Implemented (link only) |
| CRM customer database | Customers CRUD + ledger + credit limit | Implemented |
| Online store, share products | Public storefront API + slug, COD orders, stock sync on confirm | Implemented |
| Offline POS + cloud sync | Local sale queue with offlineId idempotency, sync on reconnect | Implemented (sales queue) |
| Cloud backup, multi-device | Cloud MongoDB backend, multi-device login | Implemented |
| Staff & roles | Admin/Manager/Cashier RBAC | Implemented |
| Reports daily/weekly/monthly/yearly | Sales trend + summary | Implemented |
| Expense manager, profit & loss | Expenses CRUD, P&L report | Implemented |
| AI business insights | Rule-based analytics: forecast, restock, product/customer trends (labelled, not ML) | Implemented (rule-based) |
| Multi-store/branch | Stores + warehouses per business | Implemented |
| Multi-language, RTL | English/Urdu toggle with RTL | Implemented (core strings) |
| Multi-currency | Business currency setting | Implemented (single currency per business) |
| Subscription / in-app purchases | None — all features unlocked | By design |

Honest limitations: camera scanning, thermal printing and push notifications
need real-device testing; insights are rule-based analytics, not trained ML;
online orders are COD and stock is decremented on confirmation, not reserved.
