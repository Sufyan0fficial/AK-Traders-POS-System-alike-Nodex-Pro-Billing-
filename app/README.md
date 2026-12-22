# AK Traders — Flutter App

Original AK Traders POS & inventory app (Material 3, dark navy/blue).
All features unlocked — no subscription/premium UI. No Firebase.

## API base URL

Resolution order (see `lib/core.dart` → `apiBaseUrl()`):

1. `--dart-define=API_BASE_URL=https://your-host/api/v1` (deploy-time override)
2. Web default: same origin + `/api/v1`
3. Mobile default: `http://10.0.2.2:3210/api/v1` (Android emulator → host machine)

Examples:

```bash
# Web (served by the backend, same origin — no define needed)
flutter build web --release

# Android APK against a deployed backend
flutter build apk --release --dart-define=API_BASE_URL=https://your-host/api/v1

# Android emulator against a local backend on port 3210 (default)
flutter run
```

## Screens

Auth (login/signup, confirm-password validation, eye toggles, token refresh
with single-flight retry on 401) → business picker/creator → Dashboard,
POS (KG weight dialog, split payments, offline queue with auto-sync,
barcode scan + manual entry, receipt share), Products (variants,
batch/expiry, CSV import/export), Inventory (adjust/transfer/movements/
low-stock), Purchases + Purchase Orders + returns, Parties (ledger, due
payments, WhatsApp reminders, dues overview), Expenses, Reports,
Insights (rule-based analytics), Online Store, Staff, Notifications,
Settings (EN/UR with RTL, stores/warehouses, tax, currency).

## Dependencies

`http`, `shared_preferences`, `mobile_scanner` (camera barcode on mobile;
manual entry fallback everywhere, including web).
