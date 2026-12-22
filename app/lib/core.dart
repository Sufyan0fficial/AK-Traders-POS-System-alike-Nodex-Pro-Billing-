import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------------------
// AK Traders — core: API client, app state, theme, i18n, shared widgets.
// API base URL:
//   * --dart-define=API_BASE_URL=https://your-host/api/v1  (deploy-time)
//   * web default: same origin + /api/v1
//   * mobile default: http://10.0.2.2:3210/api/v1 (Android emulator -> host)
// ---------------------------------------------------------------------------

const String _defineBase = String.fromEnvironment('API_BASE_URL');

String apiBaseUrl() {
  if (_defineBase.isNotEmpty) return _defineBase.replaceAll(RegExp(r'/$'), '');
  if (kIsWeb) return '${Uri.base.origin}/api/v1';
  return 'http://10.0.2.2:3210/api/v1';
}

const navy = Color(0xFF0A1F44);
const navy2 = Color(0xFF102E63);
const accent = Color(0xFF2563EB);
const accent2 = Color(0xFF38BDF8);
const ink = Color(0xFF0F1B2D);

ThemeData akTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.light,
  ).copyWith(primary: accent, secondary: accent2, surface: Colors.white);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF2F5FB),
    appBarTheme: const AppBarTheme(
      backgroundColor: navy,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Color(0xFFDBEAFE),
    ),
  );
}

// ----------------------------- data helpers --------------------------------
typedef J = Map<String, dynamic>;

J asMap(dynamic v) =>
    v is Map ? v.map((k, e) => MapEntry(k.toString(), e)) : <String, dynamic>{};

List<J> asList(dynamic v) {
  if (v is List) return v.map(asMap).toList();
  if (v is Map && v['data'] is List) {
    return (v['data'] as List).map(asMap).toList();
  }
  return [];
}

dynamic unwrap(dynamic v) =>
    (v is Map && v.containsKey('data')) ? v['data'] : v;

String idOf(J m) => (m['_id'] ?? m['id'] ?? '').toString();
String sOf(dynamic v, [String fallback = '']) =>
    v == null || v.toString().isEmpty ? fallback : v.toString();
double dOf(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
bool bOf(dynamic v) => v == true || v == 'true' || v == 1;

String money(double v) {
  final neg = v < 0;
  final a = v.abs();
  final whole = a.truncate();
  final cents = ((a - whole) * 100).round();
  final w = whole.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  final cur = state.currency;
  return '${neg ? '-' : ''}$cur $w${cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}'}';
}

String qtyFmt(double q, {bool weight = false}) {
  if (weight) {
    if (q < 1) return '${(q * 1000).round()} g';
    return '${q == q.truncateToDouble() ? q.toStringAsFixed(0) : q.toStringAsFixed(3).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')} kg';
  }
  return q == q.truncateToDouble()
      ? q.toStringAsFixed(0)
      : q.toStringAsFixed(2);
}

String dateFmt(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return sOf(v);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

// --------------------------------- i18n ------------------------------------
const _strings = <String, Map<String, String>>{
  'en': {
    'dashboard': 'Dashboard',
    'pos': 'POS',
    'products': 'Products',
    'inventory': 'Inventory',
    'purchases': 'Purchases',
    'parties': 'Parties',
    'expenses': 'Expenses',
    'reports': 'Reports',
    'insights': 'Insights',
    'onlineStore': 'Online Store',
    'staff': 'Staff',
    'notifications': 'Notifications',
    'settings': 'Settings',
    'login': 'Login',
    'signup': 'Sign Up',
    'logout': 'Logout',
    'email': 'Email',
    'password': 'Password',
    'name': 'Name',
    'confirmPassword': 'Confirm Password',
    'search': 'Search',
    'todaySales': "Today's Sales",
    'receivable': 'Dues Receivable',
    'payable': 'Dues Payable',
    'stockValue': 'Stock Value',
    'lowStock': 'Low Stock',
    'checkout': 'Checkout',
    'cart': 'Cart',
    'customers': 'Customers',
    'suppliers': 'Suppliers',
    'add': 'Add',
    'save': 'Save',
    'cancel': 'Cancel',
    'delete': 'Delete',
    'edit': 'Edit',
    'total': 'Total',
    'discount': 'Discount',
    'tax': 'Tax',
    'walkIn': 'Walk-in Customer',
    'language': 'Language',
    'syncNow': 'Sync Now',
    'pendingSync': 'Pending sync',
    'quickActions': 'Quick Actions',
    'salesTrend': 'Sales Trend',
    'welcome': 'Welcome to AK Traders',
  },
  'ur': {
    'dashboard': 'ڈیش بورڈ',
    'pos': 'پوائنٹ آف سیل',
    'products': 'مصنوعات',
    'inventory': 'انوینٹری',
    'purchases': 'خریداری',
    'parties': 'فریقین',
    'expenses': 'اخراجات',
    'reports': 'رپورٹس',
    'insights': 'تجزیات',
    'onlineStore': 'آن لائن اسٹور',
    'staff': 'عملہ',
    'notifications': 'اطلاعات',
    'settings': 'ترتیبات',
    'login': 'لاگ ان',
    'signup': 'سائن اپ',
    'logout': 'لاگ آؤٹ',
    'email': 'ای میل',
    'password': 'پاس ورڈ',
    'name': 'نام',
    'confirmPassword': 'پاس ورڈ کی تصدیق',
    'search': 'تلاش',
    'todaySales': 'آج کی فروخت',
    'receivable': 'وصول طلب بقایا',
    'payable': 'قابل ادائیگی بقایا',
    'stockValue': 'اسٹاک کی قدر',
    'lowStock': 'کم اسٹاک',
    'checkout': 'چیک آؤٹ',
    'cart': 'ٹوکری',
    'customers': 'گاہک',
    'suppliers': 'سپلائرز',
    'add': 'شامل کریں',
    'save': 'محفوظ کریں',
    'cancel': 'منسوخ',
    'delete': 'حذف',
    'edit': 'ترمیم',
    'total': 'کل',
    'discount': 'رعایت',
    'tax': 'ٹیکس',
    'walkIn': 'عام گاہک',
    'language': 'زبان',
    'syncNow': 'ابھی ہم آہنگ کریں',
    'pendingSync': 'زیر التوا ہم آہنگی',
    'quickActions': 'فوری اقدامات',
    'salesTrend': 'فروخت کا رجحان',
    'welcome': 'اے کے ٹریڈرز میں خوش آمدید',
  },
};

String tr(String key) =>
    _strings[state.language]?[key] ?? _strings['en']?[key] ?? key;

// ------------------------------- API client --------------------------------
class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status; // 0 = network failure
  final String message;
  bool get isNetwork => status == 0;
  @override
  String toString() => message;
}

class Api {
  String? accessToken;
  String? refreshToken;
  String? businessId;
  Future<bool>? _refreshing; // single-flight refresh
  void Function()? onAuthLost;

  Future<http.Response> _raw(
    String method,
    String path,
    Object? body, {
    bool auth = true,
    bool tenant = true,
  }) async {
    final uri = Uri.parse('${apiBaseUrl()}$path');
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (auth && accessToken != null) {
      headers['Authorization'] = 'Bearer $accessToken';
    }
    if (tenant && businessId != null) headers['x-business-id'] = businessId!;
    try {
      final req = http.Request(method, uri)
        ..headers.addAll(headers)
        ..body = body == null ? '' : jsonEncode(body);
      final streamed = await req.send().timeout(const Duration(seconds: 30));
      return await http.Response.fromStream(streamed);
    } catch (e) {
      throw ApiException(0, 'Network error — check your connection. ($e)');
    }
  }

  Future<bool> _refresh() {
    // Single-flight: concurrent 401s share one refresh attempt.
    return _refreshing ??= () async {
      try {
        if (refreshToken == null) return false;
        final res = await _raw(
          'POST',
          '/auth/refresh',
          {'refreshToken': refreshToken},
          auth: false,
          tenant: false,
        );
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final j = asMap(jsonDecode(res.body));
          accessToken = sOf(j['accessToken']);
          refreshToken = sOf(j['refreshToken'], refreshToken!);
          if (j['user'] is Map) state.user = asMap(j['user']);
          await state.persistSession();
          return true;
        }
        return false;
      } catch (_) {
        return false;
      } finally {
        _refreshing = null;
      }
    }();
  }

  Future<dynamic> request(
    String method,
    String path, {
    Object? body,
    bool auth = true,
    bool tenant = true,
  }) async {
    var res = await _raw(method, path, body, auth: auth, tenant: tenant);
    if (res.statusCode == 401 && auth && refreshToken != null) {
      if (await _refresh()) {
        res = await _raw(method, path, body, auth: auth, tenant: tenant);
      } else {
        // Refresh failed: only now do we log out.
        await state.clearSession();
        onAuthLost?.call();
        throw ApiException(401, 'Session expired. Please log in again.');
      }
    }
    dynamic decoded;
    try {
      decoded = res.body.isEmpty ? null : jsonDecode(res.body);
    } catch (_) {
      decoded = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;
    var msg = 'Request failed (${res.statusCode})';
    if (decoded is Map && decoded['error'] is Map) {
      msg = sOf(asMap(decoded['error'])['message'], msg);
    } else if (decoded is Map && decoded['message'] != null) {
      msg = sOf(decoded['message']);
    }
    throw ApiException(res.statusCode, msg);
  }

  Future<dynamic> get(String p, {bool tenant = true}) =>
      request('GET', p, tenant: tenant);
  Future<dynamic> post(
    String p,
    Object? b, {
    bool tenant = true,
    bool auth = true,
  }) => request('POST', p, body: b, tenant: tenant, auth: auth);
  Future<dynamic> patch(String p, Object? b, {bool tenant = true}) =>
      request('PATCH', p, body: b, tenant: tenant);
  Future<dynamic> delete(String p, {bool tenant = true}) =>
      request('DELETE', p, tenant: tenant);
}

// ------------------------------- app state ---------------------------------
class CartLine {
  CartLine(this.product, this.qty);
  J product;
  double qty;
  bool get weight => bOf(product['sellByWeight']);
  double get rate => dOf(product['salePrice']);
  double get amount => rate * qty;
}

class AppState extends ChangeNotifier {
  final api = Api();
  J? user;
  J? business;
  String role = '';
  List<J> businesses = []; // [{business, role}]
  String language = 'en';
  String currency = 'PKR';
  bool ready = false;
  final List<CartLine> cart = [];
  int pendingSync = 0;
  bool syncing = false;

  bool get loggedIn => api.accessToken != null && user != null;
  bool get hasBusiness => business != null && api.businessId != null;
  bool get isAdmin => role == 'admin';
  bool get isCashier => role == 'cashier';

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    api.accessToken = p.getString('accessToken');
    api.refreshToken = p.getString('refreshToken');
    api.businessId = p.getString('businessId');
    language = p.getString('language') ?? 'en';
    final u = p.getString('user');
    final b = p.getString('business');
    if (u != null) user = asMap(jsonDecode(u));
    if (b != null) business = asMap(jsonDecode(b));
    role = p.getString('role') ?? '';
    currency = sOf(business?['currency'], 'PKR');
    await refreshPendingCount();
    ready = true;
    notifyListeners();
  }

  Future<void> persistSession() async {
    final p = await SharedPreferences.getInstance();
    if (api.accessToken != null) p.setString('accessToken', api.accessToken!);
    if (api.refreshToken != null) {
      p.setString('refreshToken', api.refreshToken!);
    }
    if (api.businessId != null) p.setString('businessId', api.businessId!);
    if (user != null) p.setString('user', jsonEncode(user));
    if (business != null) p.setString('business', jsonEncode(business));
    p.setString('role', role);
    p.setString('language', language);
  }

  Future<void> clearSession() async {
    api.accessToken = null;
    api.refreshToken = null;
    api.businessId = null;
    user = null;
    business = null;
    role = '';
    businesses = [];
    cart.clear();
    final p = await SharedPreferences.getInstance();
    for (final k in [
      'accessToken',
      'refreshToken',
      'businessId',
      'user',
      'business',
      'role',
    ]) {
      await p.remove(k);
    }
    notifyListeners();
  }

  Future<void> setAuth(dynamic res) async {
    final j = asMap(res);
    user = asMap(j['user']);
    api.accessToken = sOf(j['accessToken']);
    api.refreshToken = sOf(j['refreshToken']);
    await persistSession();
    notifyListeners();
  }

  Future<void> loadBusinesses() async {
    final res = await api.get('/businesses', tenant: false);
    businesses = asList(unwrap(res));
    // Restore previously selected business if still a member.
    if (api.businessId != null) {
      for (final e in businesses) {
        final b = asMap(e['business']);
        if (idOf(b) == api.businessId) {
          business = b;
          role = sOf(e['role']);
          currency = sOf(b['currency'], 'PKR');
        }
      }
    }
    notifyListeners();
  }

  Future<void> selectBusiness(J b, String r) async {
    business = b;
    role = r;
    api.businessId = idOf(b);
    currency = sOf(b['currency'], 'PKR');
    if (b['language'] != null) language = sOf(b['language'], language);
    await persistSession();
    notifyListeners();
  }

  Future<void> setLanguage(String lang) async {
    language = lang;
    await persistSession();
    notifyListeners();
  }

  // ------------------------- offline sale queue ---------------------------
  Future<List<J>> _queue() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('offline_sales');
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map(asMap).toList();
  }

  Future<void> _saveQueue(List<J> q) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('offline_sales', jsonEncode(q));
    pendingSync = q.length;
    notifyListeners();
  }

  Future<void> refreshPendingCount() async {
    pendingSync = (await _queue()).length;
  }

  Future<void> queueSale(J payload) async {
    final q = await _queue();
    q.add(payload);
    await _saveQueue(q);
  }

  /// Push queued offline sales; server is idempotent on offlineId.
  Future<int> syncOfflineSales() async {
    if (syncing || !hasBusiness) return 0;
    syncing = true;
    var done = 0;
    try {
      final q = await _queue();
      final remaining = <J>[];
      for (final sale in q) {
        try {
          await api.post('/sales', sale);
          done++;
        } catch (_) {
          remaining.add(sale);
        }
      }
      await _saveQueue(remaining);
    } finally {
      syncing = false;
      notifyListeners();
    }
    return done;
  }

  void bump() => notifyListeners();
}

final state = AppState();

// ----------------------------- shared widgets ------------------------------
class AkLogo extends StatelessWidget {
  const AkLogo({super.key, this.size = 56, this.showName = false});
  final double size;
  final bool showName;
  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [navy, accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x332563EB),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            'AK',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.38,
              letterSpacing: 0.5,
            ),
          ),
          Positioned(
            right: size * 0.16,
            bottom: size * 0.16,
            child: Container(
              width: size * 0.12,
              height: size * 0.12,
              decoration: const BoxDecoration(
                color: accent2,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
    if (!showName) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'AK Traders',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            Text(
              'POS & Inventory',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: accent));
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, this.message = 'Nothing here yet.'});
  final String message;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inbox_outlined, size: 56, color: Colors.grey),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    ),
  );
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 56,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 12),
          Text('$error', textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ],
      ),
    ),
  );
}

/// FutureBuilder wrapper with loading / empty / error states + pull refresh.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.future,
    required this.builder,
    this.onRetry,
    this.isEmpty,
    this.emptyMessage = 'Nothing here yet.',
  });
  final Future<T> future;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final bool Function(T data)? isEmpty;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const LoadingView();
        }
        if (snap.hasError) {
          return ErrorView(error: snap.error!, onRetry: onRetry);
        }
        final data = snap.data as T;
        if (isEmpty != null && isEmpty!(data)) {
          return RefreshIndicator(
            onRefresh: () async => onRetry?.call(),
            child: ListView(
              children: [
                SizedBox(height: 160, child: EmptyView(message: emptyMessage)),
              ],
            ),
          );
        }
        if (onRetry == null) return builder(data);
        return RefreshIndicator(
          onRefresh: () async => onRetry!.call(),
          child: builder(data),
        );
      },
    );
  }
}

void snack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(msg),
      backgroundColor: error ? Colors.red.shade700 : navy2,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Future<void> copyText(BuildContext context, String text, String label) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) snack(context, '$label copied to clipboard');
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action});
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ),
        if (action != null) action!,
      ],
    ),
  );
}

class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color = accent,
    this.onTap,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: Colors.grey, fontSize: 12.5),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Password field with eye visibility toggle (used on every password field).
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.validator,
    this.autofillHints,
  });
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final Iterable<String>? autofillHints;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: !_visible,
    validator: widget.validator,
    autofillHints: widget.autofillHints,
    decoration: InputDecoration(
      labelText: widget.label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
        tooltip: _visible ? 'Hide password' : 'Show password',
        onPressed: () => setState(() => _visible = !_visible),
      ),
    ),
  );
}

Widget textField(
  TextEditingController c,
  String label, {
  TextInputType? keyboard,
  String? Function(String?)? validator,
  int maxLines = 1,
  String? hint,
  IconData? icon,
  ValueChanged<String>? onChanged,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextFormField(
    controller: c,
    keyboardType: keyboard,
    validator: validator,
    maxLines: maxLines,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon),
    ),
  ),
);

String? requiredV(String? v) =>
    (v == null || v.trim().isEmpty) ? 'Required' : null;

Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String body,
) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Simple bar chart (custom painter) for sales trend data.
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.labels,
    required this.values,
    this.height = 170,
  });
  final List<String> labels;
  final List<double> values;
  final double height;
  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const EmptyView(message: 'No sales data yet.');
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _BarPainter(labels, values),
        size: Size.infinite,
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.labels, this.values);
  final List<String> labels;
  final List<double> values;
  @override
  void paint(Canvas canvas, Size size) {
    final maxV = values.fold<double>(0, (a, b) => b > a ? b : a);
    if (maxV <= 0) return;
    const labelH = 22.0;
    final chartH = size.height - labelH - 18;
    final slot = size.width / values.length;
    final barW = (slot * 0.55).clamp(6.0, 42.0);
    final grid = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = 18 + chartH * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (var i = 0; i < values.length; i++) {
      final h = chartH * (values[i] / maxV);
      final x = slot * i + (slot - barW) / 2;
      final y = 18 + chartH - h;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, y, barW, h),
        topLeft: const Radius.circular(5),
        topRight: const Radius.circular(5),
      );
      final paint = Paint()
        ..shader = const LinearGradient(
          colors: [accent2, accent],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(x, y, barW, h));
      canvas.drawRRect(rect, paint);
      // value label
      final vtp = TextPainter(
        text: TextSpan(
          text: values[i] >= 1000
              ? '${(values[i] / 1000).toStringAsFixed(1)}k'
              : values[i].toStringAsFixed(0),
          style: const TextStyle(fontSize: 9, color: Colors.grey),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slot);
      vtp.paint(canvas, Offset(slot * i + (slot - vtp.width) / 2, y - 13));
      // x label
      final label = i < labels.length ? labels[i] : '';
      final tp = TextPainter(
        text: TextSpan(
          text: label.length > 8 ? label.substring(label.length - 5) : label,
          style: const TextStyle(fontSize: 9.5, color: Colors.grey),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: slot);
      tp.paint(
        canvas,
        Offset(slot * i + (slot - tp.width) / 2, size.height - labelH + 4),
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.values != values || old.labels != labels;
}
