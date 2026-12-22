// AK Traders — core: design system, API client, app state, shared widgets,
// generic list/form engines and pickers. Original UI; light theme, soft
// pastel decorative circles, blue/purple primary (#008AE8 family).
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _defineBase = String.fromEnvironment('API_BASE_URL');

String apiBaseUrl() {
  if (_defineBase.isNotEmpty) return _defineBase.replaceAll(RegExp(r'/$'), '');
  if (kIsWeb) return '${Uri.base.origin}/api/v1';
  return 'http://10.0.2.2:3210/api/v1';
}

// ------------------------------- design tokens -----------------------------
const primary = Color(0xFF008AE8);
const primaryDark = Color(0xFF006DB8);
const purple = Color(0xFF6A5AE0);
const ink = Color(0xFF17233B);
const muted = Color(0xFF6B7A90);
const lineColor = Color(0xFFE6ECF5);
const green = Color(0xFF12A150);
const red = Color(0xFFE5484D);
const amber = Color(0xFFF59E0B);

const tileColors = <Color>[
  Color(0xFF008AE8),
  Color(0xFF6A5AE0),
  Color(0xFF12A150),
  Color(0xFFF59E0B),
  Color(0xFFE5484D),
  Color(0xFF0EA5A4),
  Color(0xFFEC4899),
  Color(0xFF3B82F6),
  Color(0xFF8B5CF6),
  Color(0xFF22C55E),
  Color(0xFFF97316),
  Color(0xFF06B6D4),
  Color(0xFFA855F7),
  Color(0xFF14B8A6),
  Color(0xFFEF4444),
  Color(0xFF6366F1),
  Color(0xFF84CC16),
  Color(0xFFEAB308),
  Color(0xFFD946EF),
  Color(0xFF0284C7),
];

ThemeData akTheme({bool dark = false, Color seed = primary}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(primary: seed, secondary: purple);
  final base = dark ? const Color(0xFF101827) : Colors.white;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: base,
    appBarTheme: AppBarTheme(
      backgroundColor: base,
      foregroundColor: dark ? Colors.white : ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: dark ? Colors.white : ink,
        fontSize: 19,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: dark ? const Color(0xFF1A2438) : Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: dark ? const Color(0xFF2A3852) : lineColor),
      ),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1A2438) : const Color(0xFFF7FAFE),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: lineColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: lineColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: seed, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: seed,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: seed,
        side: BorderSide(color: seed.withValues(alpha: 0.5)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: const BorderSide(color: lineColor),
    ),
    dividerTheme: const DividerThemeData(color: lineColor, thickness: 1),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    ),
  );
}

// ------------------------------- data helpers ------------------------------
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

String titleCase(String s) => s
    .replaceAll(RegExp(r'[_-]+'), ' ')
    .split(' ')
    .where((w) => w.isNotEmpty)
    .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

String numFmt(double v) {
  final neg = v < 0;
  final a = v.abs();
  final whole = a.truncate();
  final cents = ((a - whole) * 100).round();
  final w = whole.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  return '${neg ? '-' : ''}$w${cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}'}';
}

String money(double v) => '${state.currency} ${numFmt(v)}';

String qtyFmt(double q, {bool weight = false, String unit = ''}) {
  if (weight) {
    if (q > 0 && q < 1) return '${(q * 1000).round()} g';
    final s = q == q.truncateToDouble()
        ? q.toStringAsFixed(0)
        : q
              .toStringAsFixed(3)
              .replaceAll(RegExp(r'0+$'), '')
              .replaceAll(RegExp(r'\.$'), '');
    return '$s kg';
  }
  final s = q == q.truncateToDouble()
      ? q.toStringAsFixed(0)
      : q.toStringAsFixed(2);
  return unit.isEmpty ? s : '$s $unit';
}

String dateFmt(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return sOf(v);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((e) => e.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'AK';
  if (parts.length == 1) {
    return parts.first
        .substring(0, math.min(2, parts.first.length))
        .toUpperCase();
  }
  return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
}

Color colorFor(String seed) {
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return tileColors[h % tileColors.length];
}

String queryOf(Map<String, String?> params) {
  final parts = <String>[];
  params.forEach((k, v) {
    if (v != null && v.isNotEmpty) {
      parts.add('$k=${Uri.encodeQueryComponent(v)}');
    }
  });
  return parts.isEmpty ? '' : '?${parts.join('&')}';
}

// ---------------------------------- i18n -----------------------------------
const _strings = <String, Map<String, String>>{
  'en': {
    'home': 'Home',
    'dashboard': 'Dashboard',
    'sale': 'Sale',
    'onlineShop': 'Online Shop',
    'setting': 'Setting',
    'settings': 'Settings',
    'login': 'Login',
    'signup': 'Sign Up',
    'logout': 'Log Out',
    'email': 'Email',
    'password': 'Password',
    'name': 'Name',
    'confirmPassword': 'Confirm Password',
    'search': 'Search',
    'save': 'Save',
    'cancel': 'Cancel',
    'delete': 'Delete',
    'edit': 'Edit',
    'add': 'Add',
    'total': 'Total',
    'language': 'Language',
    'welcome': 'Welcome to AK Traders',
    'products': 'Products',
    'walkIn': 'Walk-in customer',
  },
  'ur': {
    'home': 'ہوم',
    'dashboard': 'ڈیش بورڈ',
    'sale': 'فروخت',
    'onlineShop': 'آن لائن شاپ',
    'setting': 'ترتیب',
    'settings': 'ترتیبات',
    'login': 'لاگ ان',
    'signup': 'سائن اپ',
    'logout': 'لاگ آؤٹ',
    'email': 'ای میل',
    'password': 'پاس ورڈ',
    'name': 'نام',
    'confirmPassword': 'پاس ورڈ کی تصدیق',
    'search': 'تلاش',
    'save': 'محفوظ کریں',
    'cancel': 'منسوخ',
    'delete': 'حذف',
    'edit': 'ترمیم',
    'add': 'شامل کریں',
    'total': 'کل',
    'language': 'زبان',
    'welcome': 'اے کے ٹریڈرز میں خوش آمدید',
    'products': 'مصنوعات',
    'walkIn': 'عام گاہک',
  },
};

String tr(String key) =>
    _strings[state.language]?[key] ?? _strings['en']?[key] ?? key;

// ------------------------------- API client --------------------------------
class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;
  bool get isNetwork => status == 0;
  @override
  String toString() => message;
}

class Api {
  String? accessToken;
  String? refreshToken;
  String? businessId;
  Future<bool>? _refreshing;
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
      final streamed = await req.send().timeout(const Duration(seconds: 45));
      return await http.Response.fromStream(streamed);
    } catch (e) {
      throw ApiException(0, 'Network error — check your connection.');
    }
  }

  Future<bool> _refresh() {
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

  /// GET list tolerant of failures (returns []), for dropdowns/badges.
  Future<List<J>> listOrEmpty(String path) async {
    try {
      return asList(await get(path));
    } catch (_) {
      return [];
    }
  }

  Future<J> mapOrEmpty(String path) async {
    try {
      return asMap(unwrap(await get(path)));
    } catch (_) {
      return {};
    }
  }
}

// ------------------------------- app state ---------------------------------
class AppState extends ChangeNotifier {
  final api = Api();
  J? user;
  J? business;
  String role = '';
  List<J> businesses = [];
  String language = 'en';
  String currency = 'PKR';
  bool ready = false;
  int pendingSync = 0;
  bool syncing = false;
  J settings = {};
  ThemeMode themeMode = ThemeMode.light;
  Color seedColor = primary;

  bool get loggedIn => api.accessToken != null && user != null;
  bool get hasBusiness => business != null && api.businessId != null;
  bool get isAdmin => role == 'admin';
  String get businessName => sOf(business?['name'], 'AK Traders');
  String get userName => sOf(user?['name'], 'Owner');
  bool get useDebitCredit =>
      bOf(asMap(settings['terminology'])['useDebitCreditLabels']) ||
      settings['debitLabel'] != null &&
          asMap(settings['terminology'])['useDebitCreditLabels'] != false;
  String get debitLabel => sOf(settings['debitLabel'], 'Debit');
  String get creditLabel => sOf(settings['creditLabel'], 'Credit');
  String inLabel(String fallback) => useDebitCredit ? creditLabel : fallback;
  String outLabel(String fallback) => useDebitCredit ? debitLabel : fallback;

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
    themeMode = switch (p.getString('themeMode')) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
    final seed = p.getInt('seedColor');
    if (seed != null) seedColor = Color(seed);
    await refreshPendingCount();
    ready = true;
    notifyListeners();
    if (hasBusiness) loadSettings();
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
    p.setString('themeMode', themeMode.name);
    p.setInt('seedColor', seedColor.toARGB32());
  }

  Future<void> clearSession() async {
    api.accessToken = null;
    api.refreshToken = null;
    api.businessId = null;
    user = null;
    business = null;
    role = '';
    businesses = [];
    settings = {};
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
    businesses = asList(res);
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
    loadSettings();
  }

  Future<void> loadSettings() async {
    if (!hasBusiness) return;
    final s = await api.mapOrEmpty('/settings');
    if (s.isNotEmpty) {
      settings = s;
      currency = sOf(s['currency'], currency);
      if (s['language'] != null) language = sOf(s['language'], language);
      notifyListeners();
    }
  }

  Future<void> setLanguage(String lang) async {
    language = lang;
    await persistSession();
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode mode, [Color? seed]) async {
    themeMode = mode;
    if (seed != null) seedColor = seed;
    await persistSession();
    notifyListeners();
  }

  // Offline sale queue (draft queue kept simple; server idempotent on offlineId)
  Future<List<J>> _queue() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('offline_sales');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map(asMap).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveQueue(List<J> q) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('offline_sales', jsonEncode(q));
    pendingSync = q.length;
    notifyListeners();
  }

  Future<void> refreshPendingCount() async =>
      pendingSync = (await _queue()).length;

  Future<void> queueSale(J payload) async {
    final q = await _queue();
    q.add(payload);
    await _saveQueue(q);
  }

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

/// Set by main.dart so settings can open business switch/create screens.
Widget Function()? businessGateBuilder;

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
          colors: [primary, purple],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33008AE8),
            blurRadius: 14,
            offset: Offset(0, 5),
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
            right: size * 0.15,
            bottom: size * 0.15,
            child: Container(
              width: size * 0.12,
              height: size * 0.12,
              decoration: const BoxDecoration(
                color: Color(0xFF7DD3FC),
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
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }
}

/// Soft pastel decorative circles behind content (verified design language).
class PastelBackground extends StatelessWidget {
  const PastelBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget circle(
      double size,
      Color c, {
      double? top,
      double? left,
      double? right,
      double? bottom,
    }) => Positioned(
      top: top,
      left: left,
      right: right,
      bottom: bottom,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.withValues(alpha: dark ? 0.10 : 0.16),
          ),
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
        ),
        circle(230, const Color(0xFFBFE3FB), top: -90, right: -60),
        circle(150, const Color(0xFFDDD6FE), top: 120, left: -70),
        circle(190, const Color(0xFFCFF7E3), bottom: -80, right: -50),
        circle(110, const Color(0xFFFFE4C7), bottom: 140, left: -45),
        child,
      ],
    );
  }
}

class AkScaffold extends StatelessWidget {
  const AkScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.fab,
    this.bottomBar,
    this.drawer,
  });
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? fab;
  final Widget? bottomBar;
  final Widget? drawer;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    drawer: drawer,
    body: PastelBackground(child: body),
    floatingActionButton: fab,
    bottomNavigationBar: bottomBar,
  );
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: primary));
}

class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    this.message = 'Nothing here yet.',
    this.icon = Icons.inbox_outlined,
  });
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 44, color: primary),
          ),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 15),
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
          const Icon(Icons.cloud_off_outlined, size: 52, color: red),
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

class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.future,
    required this.builder,
    this.onRetry,
    this.isEmpty,
    this.emptyMessage = 'Nothing here yet.',
    this.emptyIcon = Icons.inbox_outlined,
  });
  final Future<T> future;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final bool Function(T data)? isEmpty;
  final String emptyMessage;
  final IconData emptyIcon;
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) {
        return const LoadingView();
      }
      if (snap.hasError) return ErrorView(error: snap.error!, onRetry: onRetry);
      final data = snap.data as T;
      if (isEmpty != null && isEmpty!(data)) {
        return RefreshIndicator(
          onRefresh: () async => onRetry?.call(),
          child: ListView(
            children: [
              SizedBox(
                height: 320,
                child: EmptyView(message: emptyMessage, icon: emptyIcon),
              ),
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

void snack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(msg),
      backgroundColor: error ? red : ink,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

Future<void> copyText(BuildContext context, String text, String label) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    snack(context, '$label copied — paste anywhere to share');
  }
}

Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String body, {
  String confirmLabel = 'Confirm',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<void> infoDialog(BuildContext context, String title, String body) =>
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );

Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action});
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
        ),
        if (action != null) action!,
      ],
    ),
  );
}

class AvatarCircle extends StatelessWidget {
  const AvatarCircle({
    super.key,
    required this.name,
    this.size = 44,
    this.icon,
  });
  final String name;
  final double size;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = colorFor(name);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, color: c, size: size * 0.52)
          : Text(
              initials(name),
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.w800,
                fontSize: size * 0.34,
              ),
            ),
    );
  }
}

class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 46,
  });
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(size * 0.32),
    ),
    child: Icon(icon, color: color, size: size * 0.54),
  );
}

/// Standard list row card.
class RowCard extends StatelessWidget {
  const RowCard({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.trailingSub,
    this.leading,
    this.onTap,
    this.trailingColor,
    this.badge,
    this.onLongPress,
  });
  final String title;
  final String? subtitle;
  final String? trailing;
  final String? trailingSub;
  final Widget? leading;
  final VoidCallback? onTap;
  final Color? trailingColor;
  final String? badge;
  final VoidCallback? onLongPress;
  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            leading ?? AvatarCircle(name: title),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: amber.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: muted, fontSize: 12.5),
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    trailing!,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: trailingColor ?? ink,
                    ),
                  ),
                  if (trailingSub != null)
                    Text(
                      trailingSub!,
                      style: const TextStyle(color: muted, fontSize: 11.5),
                    ),
                ],
              ),
            if (onTap != null)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.chevron_right, color: muted, size: 20),
              ),
          ],
        ),
      ),
    ),
  );
}

class SummaryRow extends StatelessWidget {
  const SummaryRow(
    this.label,
    this.value, {
    super.key,
    this.bold = false,
    this.color,
  });
  final String label;
  final String value;
  final bool bold;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: bold ? ink : muted,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              fontSize: bold ? 15.5 : 14,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: bold ? 16.5 : 14.5,
            color: color ?? ink,
          ),
        ),
      ],
    ),
  );
}

class StatMini extends StatelessWidget {
  const StatMini({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color = primary,
    this.onTap,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(icon: icon, color: color, size: 40),
            const SizedBox(height: 10),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: muted, fontSize: 12)),
          ],
        ),
      ),
    ),
  );
}

class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
    this.suffix,
  });
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final Widget? suffix;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search, color: muted),
      suffixIcon: suffix,
      isDense: true,
    ),
  );
}

/// Horizontally scrolling selectable chips (tabs/filters).
class ChipTabs extends StatelessWidget {
  const ChipTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 42,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      itemCount: labels.length,
      separatorBuilder: (_, __) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final sel = i == index;
        return ChoiceChip(
          label: Text(labels[i]),
          selected: sel,
          showCheckmark: false,
          selectedColor: primary,
          backgroundColor: Colors.white,
          labelStyle: TextStyle(
            color: sel ? Colors.white : ink,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
          onSelected: (_) => onChanged(i),
        );
      },
    ),
  );
}

// ------------------------------ period filter ------------------------------
enum Period { daily, weekly, monthly, yearly, all, custom }

extension PeriodX on Period {
  String get label => switch (this) {
    Period.daily => 'Daily',
    Period.weekly => 'Weekly',
    Period.monthly => 'Monthly',
    Period.yearly => 'Yearly',
    Period.all => 'All Time',
    Period.custom => 'Custom Range',
  };
  String get apiValue => name;
}

class PeriodSelection {
  PeriodSelection(this.period, {this.from, this.to});
  Period period;
  DateTime? from;
  DateTime? to;

  /// Query params for endpoints accepting from/to (and period for dashboard).
  Map<String, String?> get params {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (period) {
      case Period.daily:
        return {
          'from': isoDate(today),
          'to': isoDate(today.add(const Duration(days: 1))),
        };
      case Period.weekly:
        final monday = today.subtract(Duration(days: today.weekday - 1));
        return {
          'from': isoDate(monday),
          'to': isoDate(today.add(const Duration(days: 1))),
        };
      case Period.monthly:
        return {
          'from': isoDate(DateTime(now.year, now.month, 1)),
          'to': isoDate(today.add(const Duration(days: 1))),
        };
      case Period.yearly:
        return {
          'from': isoDate(DateTime(now.year, 1, 1)),
          'to': isoDate(today.add(const Duration(days: 1))),
        };
      case Period.all:
        return {};
      case Period.custom:
        return {
          'from': from == null ? null : isoDate(from!),
          'to': to == null ? null : isoDate(to!.add(const Duration(days: 1))),
        };
    }
  }

  String get rangeLabel {
    final p = params;
    if (period == Period.all) return 'All Time';
    return '${p['from'] ?? ''}  →  ${to != null && period == Period.custom ? isoDate(to!) : isoDate(DateTime.now())}';
  }
}

class PeriodFilter extends StatelessWidget {
  const PeriodFilter({
    super.key,
    required this.selection,
    required this.onChanged,
    this.includeAll = true,
  });
  final PeriodSelection selection;
  final ValueChanged<PeriodSelection> onChanged;
  final bool includeAll;

  Future<void> _pick(BuildContext context, Period p) async {
    if (p == Period.custom) {
      final now = DateTime.now();
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(now.year - 5),
        lastDate: DateTime(now.year + 1),
        initialDateRange: selection.from != null && selection.to != null
            ? DateTimeRange(start: selection.from!, end: selection.to!)
            : DateTimeRange(start: DateTime(now.year, now.month, 1), end: now),
      );
      if (range == null) return;
      onChanged(
        PeriodSelection(Period.custom, from: range.start, to: range.end),
      );
    } else {
      onChanged(PeriodSelection(p));
    }
  }

  @override
  Widget build(BuildContext context) {
    final periods = Period.values
        .where((p) => includeAll || p != Period.all)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChipTabs(
          labels: periods.map((p) => p.label).toList(),
          index: periods.indexOf(selection.period),
          onChanged: (i) => _pick(context, periods[i]),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 4),
          child: Row(
            children: [
              const Icon(Icons.calendar_month_outlined, size: 15, color: muted),
              const SizedBox(width: 5),
              Text(
                selection.rangeLabel,
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Compact period dropdown (home summary card).
class PeriodDropdown extends StatelessWidget {
  const PeriodDropdown({
    super.key,
    required this.selection,
    required this.onChanged,
  });
  final PeriodSelection selection;
  final ValueChanged<PeriodSelection> onChanged;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(12),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<Period>(
        value: selection.period == Period.all
            ? Period.monthly
            : selection.period,
        dropdownColor: primaryDark,
        iconEnabledColor: Colors.white,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
        items: [
          Period.daily,
          Period.weekly,
          Period.monthly,
          Period.yearly,
          Period.custom,
        ].map((p) => DropdownMenuItem(value: p, child: Text(p.label))).toList(),
        onChanged: (p) async {
          if (p == null) return;
          if (p == Period.custom) {
            final now = DateTime.now();
            final range = await showDateRangePicker(
              context: context,
              firstDate: DateTime(now.year - 5),
              lastDate: DateTime(now.year + 1),
            );
            if (range == null) return;
            onChanged(
              PeriodSelection(Period.custom, from: range.start, to: range.end),
            );
          } else {
            onChanged(PeriodSelection(p));
          }
        },
      ),
    ),
  );
}

// ------------------------------- form fields -------------------------------
String? requiredV(String? v) =>
    (v == null || v.trim().isEmpty) ? 'Required' : null;
String? numV(String? v) =>
    (v == null || v.trim().isEmpty || double.tryParse(v.trim()) == null)
    ? 'Enter a valid number'
    : null;

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.required = false});
  final String text;
  final bool required;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6, top: 2),
    child: RichText(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
          color: ink,
        ),
        children: [
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: red, fontWeight: FontWeight.w800),
            ),
        ],
      ),
    ),
  );
}

Widget akField(
  TextEditingController c,
  String label, {
  bool required = false,
  TextInputType? keyboard,
  String? hint,
  IconData? icon,
  int maxLines = 1,
  ValueChanged<String>? onChanged,
  Widget? suffix,
  bool readOnly = false,
  VoidCallback? onTap,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FieldLabel(label, required: required),
      TextFormField(
        controller: c,
        keyboardType: keyboard,
        maxLines: maxLines,
        onChanged: onChanged,
        readOnly: readOnly,
        onTap: onTap,
        validator: required ? requiredV : null,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: icon == null ? null : Icon(icon, color: muted),
          suffixIcon: suffix,
        ),
      ),
    ],
  ),
);

Widget numField(
  TextEditingController c,
  String label, {
  bool required = false,
  String? hint,
  ValueChanged<String>? onChanged,
  IconData? icon,
}) => akField(
  c,
  label,
  required: required,
  hint: hint ?? '0',
  icon: icon,
  onChanged: onChanged,
  keyboard: const TextInputType.numberWithOptions(decimal: true),
);

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.validator,
  });
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(widget.label, required: true),
        TextFormField(
          controller: widget.controller,
          obscureText: !_visible,
          validator: widget.validator ?? requiredV,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.lock_outline, color: muted),
            suffixIcon: IconButton(
              icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
              tooltip: _visible ? 'Hide password' : 'Show password',
              onPressed: () => setState(() => _visible = !_visible),
            ),
          ),
        ),
      ],
    ),
  );
}

class DropField<T> extends StatelessWidget {
  const DropField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.required = false,
    this.hint,
  });
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool required;
  final String? hint;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label, required: required),
        DropdownButtonFormField<T>(
          initialValue: items.any((i) => i.value == value) ? value : null,
          items: items,
          onChanged: onChanged,
          isExpanded: true,
          decoration: InputDecoration(hintText: hint),
          validator: required ? (v) => v == null ? 'Required' : null : null,
        ),
      ],
    ),
  );
}

List<DropdownMenuItem<String>> dropItems(List<(String, String)> pairs) => pairs
    .map(
      (p) => DropdownMenuItem(
        value: p.$1,
        child: Text(p.$2, overflow: TextOverflow.ellipsis),
      ),
    )
    .toList();

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.required = false,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool required;
  @override
  Widget build(BuildContext context) {
    final c = TextEditingController(text: value == null ? '' : isoDate(value!));
    return akField(
      c,
      label,
      required: required,
      readOnly: true,
      hint: 'Select date',
      icon: Icons.calendar_month_outlined,
      suffix: value == null
          ? null
          : IconButton(
              icon: const Icon(Icons.clear, size: 18),
              onPressed: () => onChanged(null),
            ),
      onTap: () async {
        final now = DateTime.now();
        final d = await showDatePicker(
          context: context,
          initialDate: value ?? now,
          firstDate: DateTime(now.year - 10),
          lastDate: DateTime(now.year + 10),
        );
        if (d != null) onChanged(d);
      },
    );
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Card(
      child: SwitchListTile(
        title: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
        ),
        subtitle: subtitle == null
            ? null
            : Text(subtitle!, style: const TextStyle(fontSize: 12)),
        value: value,
        activeThumbColor: primary,
        onChanged: onChanged,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
  );
}

/// Photo placeholder (image URL based; no upload backend yet — honest).
class PhotoPlaceholder extends StatelessWidget {
  const PhotoPlaceholder({
    super.key,
    required this.label,
    required this.url,
    required this.onChanged,
    this.height = 110,
  });
  final String label;
  final String url;
  final ValueChanged<String> onChanged;
  final double height;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () async {
        final c = TextEditingController(text: url);
        final r = await showDialog<String>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text(label),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Photo upload is not connected yet. Paste an image URL to show a photo, or leave empty.',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: c,
                  decoration: const InputDecoration(hintText: 'https://…'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, c.text.trim()),
                child: const Text('Save'),
              ),
            ],
          ),
        );
        if (r != null) onChanged(r);
      },
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: primary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: lineColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: url.isNotEmpty
            ? Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: muted,
                    size: 36,
                  ),
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.add_a_photo_outlined,
                    color: primary,
                    size: 34,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: const TextStyle(
                      color: primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
      ),
    ),
  );
}

/// Form page shell with sticky save bar.
class FormScaffold extends StatelessWidget {
  const FormScaffold({
    super.key,
    required this.title,
    required this.children,
    required this.onSave,
    this.saveLabel = 'Save',
    this.saving = false,
    this.extraActions,
    this.formKey,
  });
  final String title;
  final List<Widget> children;
  final VoidCallback onSave;
  final String saveLabel;
  final bool saving;
  final List<Widget>? extraActions;
  final GlobalKey<FormState>? formKey;
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: title,
    body: Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: children,
      ),
    ),
    bottomBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            if (extraActions != null) ...extraActions!,
            Expanded(
              child: FilledButton.icon(
                onPressed: saving ? null : onSave,
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check),
                label: Text(saveLabel),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Runs an async action with error snackbar; returns true on success.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() fn, {
  String? success,
}) async {
  try {
    await fn();
    if (success != null && context.mounted) snack(context, success);
    return true;
  } catch (e) {
    if (context.mounted) snack(context, '$e', error: true);
    return false;
  }
}

// --------------------------------- charts ----------------------------------
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.segments,
    this.size = 190,
    this.centerLabel,
    this.centerValue,
  });
  final List<(String, double, Color)> segments;
  final double size;
  final String? centerLabel;
  final String? centerValue;
  @override
  Widget build(BuildContext context) {
    final total = segments.fold<double>(0, (a, s) => a + s.$2.abs());
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: Size(size, size), painter: _DonutPainter(segments)),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (centerValue != null)
                Text(
                  centerValue!,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              Text(
                centerLabel ?? (total == 0 ? 'No data' : 'Total'),
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.segments);
  final List<(String, double, Color)> segments;
  @override
  void paint(Canvas canvas, Size size) {
    final total = segments.fold<double>(0, (a, s) => a + s.$2.abs());
    final rect = Offset.zero & size;
    final stroke = size.width * 0.16;
    final bg = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect.deflate(stroke / 2), 0, math.pi * 2, false, bg);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final s in segments) {
      final sweep = (s.$2.abs() / total) * math.pi * 2;
      if (sweep <= 0) continue;
      final paint = Paint()
        ..color = s.$3
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect.deflate(stroke / 2), start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.segments != segments;
}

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
    if (values.isEmpty || values.every((v) => v == 0)) {
      return const SizedBox(
        height: 90,
        child: EmptyView(message: 'No data for this period yet.'),
      );
    }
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
      ..color = lineColor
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
          colors: [Color(0xFF38BDF8), primary],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(x, y, barW, h));
      canvas.drawRRect(rect, paint);
      final vtp = TextPainter(
        text: TextSpan(
          text: values[i] >= 1000
              ? '${(values[i] / 1000).toStringAsFixed(1)}k'
              : values[i].toStringAsFixed(0),
          style: const TextStyle(fontSize: 9, color: muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slot);
      vtp.paint(canvas, Offset(slot * i + (slot - vtp.width) / 2, y - 13));
      final label = i < labels.length ? labels[i] : '';
      final tp = TextPainter(
        text: TextSpan(
          text: label.length > 8 ? label.substring(label.length - 5) : label,
          style: const TextStyle(fontSize: 9.5, color: muted),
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

/// Deterministic barcode-style bars for label previews (visual pattern from
/// the code text; use a printer/scanner test before relying on scanability).
class BarcodeView extends StatelessWidget {
  const BarcodeView({super.key, required this.code, this.height = 54});
  final String code;
  final double height;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _BarcodePainter(code)),
      ),
      const SizedBox(height: 3),
      Text(
        code,
        style: const TextStyle(
          fontSize: 12,
          letterSpacing: 2,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

class _BarcodePainter extends CustomPainter {
  _BarcodePainter(this.code);
  final String code;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = ink;
    var seed = 7;
    for (final c in code.codeUnits) {
      seed = (seed * 31 + c) & 0x7fffffff;
    }
    double x = 0;
    var i = 0;
    while (x < size.width) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      final w = 1.0 + (seed % 4);
      if (i.isEven) canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      x += w + 1.2;
      i++;
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter old) => old.code != code;
}

// ------------------------------- barcode scan ------------------------------
Future<String?> scanBarcode(BuildContext context) =>
    push<String>(context, const _ScannerScreen());

class _ScannerScreen extends StatefulWidget {
  const _ScannerScreen();
  @override
  State<_ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<_ScannerScreen> {
  final _manual = TextEditingController();
  bool _done = false;
  void _finish(String v) {
    if (_done || v.trim().isEmpty) return;
    _done = true;
    Navigator.pop(context, v.trim());
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Scan Barcode',
    body: Column(
      children: [
        Expanded(
          child: kIsWeb
              ? const EmptyView(
                  message:
                      'Camera scanning works in the mobile app.\nEnter the barcode / code manually below.',
                  icon: Icons.qr_code_scanner,
                )
              : MobileScanner(
                  onDetect: (capture) {
                    for (final b in capture.barcodes) {
                      if (b.rawValue != null) {
                        _finish(b.rawValue!);
                        break;
                      }
                    }
                  },
                  errorBuilder: (context, error) => EmptyView(
                    message:
                        'Camera unavailable.\nEnter the barcode manually below.',
                    icon: Icons.qr_code_scanner,
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _manual,
                  decoration: const InputDecoration(
                    labelText: 'Barcode / code (manual entry)',
                    prefixIcon: Icon(Icons.keyboard_outlined),
                  ),
                  onSubmitted: _finish,
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () => _finish(_manual.text),
                child: const Text('Find'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// --------------------------------- pickers ---------------------------------
/// Generic searchable picker sheet/page over an API list endpoint.
Future<J?> pickFromApi(
  BuildContext context, {
  required String title,
  required String path,
  required String Function(J) titleOf,
  String Function(J)? subtitleOf,
  String Function(J)? trailingOf,
  IconData icon = Icons.list,
  Widget Function(VoidCallback reload)? addBuilder,
  String addLabel = 'Add',
  List<J> extraTop = const [],
  bool serverSearch = true,
}) => push<J>(
  context,
  _PickerScreen(
    title: title,
    path: path,
    titleOf: titleOf,
    subtitleOf: subtitleOf,
    trailingOf: trailingOf,
    icon: icon,
    addBuilder: addBuilder,
    addLabel: addLabel,
    extraTop: extraTop,
    serverSearch: serverSearch,
  ),
);

class _PickerScreen extends StatefulWidget {
  const _PickerScreen({
    required this.title,
    required this.path,
    required this.titleOf,
    this.subtitleOf,
    this.trailingOf,
    required this.icon,
    this.addBuilder,
    required this.addLabel,
    required this.extraTop,
    required this.serverSearch,
  });
  final String title;
  final String path;
  final String Function(J) titleOf;
  final String Function(J)? subtitleOf;
  final String Function(J)? trailingOf;
  final IconData icon;
  final Widget Function(VoidCallback reload)? addBuilder;
  final String addLabel;
  final List<J> extraTop;
  final bool serverSearch;
  @override
  State<_PickerScreen> createState() => _PickerScreenState();
}

class _PickerScreenState extends State<_PickerScreen> {
  late Future<List<J>> _future;
  String _q = '';
  Timer? _debounce;

  Future<List<J>> _load() async {
    var path = widget.path;
    if (widget.serverSearch && _q.isNotEmpty) {
      path += path.contains('?')
          ? '&search=${Uri.encodeQueryComponent(_q)}'
          : '?search=${Uri.encodeQueryComponent(_q)}';
    }
    final rows = asList(await state.api.get(path));
    if (!widget.serverSearch && _q.isNotEmpty) {
      final q = _q.toLowerCase();
      return rows
          .where((r) => widget.titleOf(r).toLowerCase().contains(q))
          .toList();
    }
    return rows;
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: widget.title,
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SearchField(
            hint: 'Search…',
            onChanged: (v) {
              _q = v;
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), _reload);
            },
          ),
        ),
        if (widget.addBuilder != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: OutlinedButton.icon(
              onPressed: () async {
                await push(context, widget.addBuilder!(_reload));
                _reload();
              },
              icon: const Icon(Icons.add),
              label: Text(widget.addLabel),
            ),
          ),
        Expanded(
          child: AsyncView<List<J>>(
            future: _future,
            onRetry: _reload,
            isEmpty: (d) => d.isEmpty && widget.extraTop.isEmpty,
            emptyMessage: 'Nothing found. Add one to get started.',
            builder: (rows) => ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: widget.extraTop.length + rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                if (i < widget.extraTop.length) {
                  final e = widget.extraTop[i];
                  return RowCard(
                    title: widget.titleOf(e),
                    subtitle: widget.subtitleOf?.call(e),
                    leading: IconBadge(icon: widget.icon, color: purple),
                    onTap: () => Navigator.pop(context, e),
                  );
                }
                final r = rows[i - widget.extraTop.length];
                return RowCard(
                  title: widget.titleOf(r),
                  subtitle: widget.subtitleOf?.call(r),
                  trailing: widget.trailingOf?.call(r),
                  leading: AvatarCircle(name: widget.titleOf(r)),
                  onTap: () => Navigator.pop(context, r),
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
}

// --------------------------- generic CRUD engine ---------------------------
/// Field specification for the generic form engine.
class FSpec {
  const FSpec(
    this.key,
    this.label, {
    this.type =
        'text', // text|num|phone|email|date|dropdown|switch|textarea|password
    this.required = false,
    this.options = const [],
    this.optionsLoader,
    this.hint,
    this.defaultValue,
  });
  final String key;
  final String label;
  final String type;
  final bool required;
  final List<(String, String)> options;
  final Future<List<(String, String)>> Function()? optionsLoader;
  final String? hint;
  final dynamic defaultValue;
}

/// Generic create/edit form posting to [path] (PATCH path/id when editing).
class GenericForm extends StatefulWidget {
  const GenericForm({
    super.key,
    required this.title,
    required this.path,
    required this.specs,
    this.existing,
    this.extraPayload,
    this.saveLabel = 'Save',
    this.header,
    this.idKey,
  });
  final String title;
  final String path;
  final List<FSpec> specs;
  final J? existing;
  final Map<String, dynamic> Function()? extraPayload;
  final String saveLabel;
  final Widget? header;
  final String? idKey; // e.g. userId for staff
  @override
  State<GenericForm> createState() => _GenericFormState();
}

class _GenericFormState extends State<GenericForm> {
  final _formKey = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  final _values = <String, dynamic>{};
  final _options = <String, List<(String, String)>>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final s in widget.specs) {
      final existing = widget.existing?[s.key] ?? s.defaultValue;
      switch (s.type) {
        case 'switch':
          _values[s.key] = bOf(existing);
        case 'date':
          _values[s.key] = existing == null
              ? null
              : DateTime.tryParse('$existing');
        case 'dropdown':
          _values[s.key] = existing?.toString();
          _options[s.key] = s.options;
          if (s.optionsLoader != null) {
            s.optionsLoader!().then((o) {
              if (mounted) setState(() => _options[s.key] = o);
            });
          }
        default:
          _controllers[s.key] = TextEditingController(
            text: existing == null
                ? ''
                : (existing is num
                      ? numFmtPlain(existing.toDouble())
                      : '$existing'),
          );
      }
    }
  }

  String numFmtPlain(double v) =>
      v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final payload = <String, dynamic>{};
    for (final s in widget.specs) {
      switch (s.type) {
        case 'switch':
          payload[s.key] = _values[s.key] == true;
        case 'date':
          final d = _values[s.key] as DateTime?;
          if (d != null) payload[s.key] = isoDate(d);
        case 'dropdown':
          final v = _values[s.key] as String?;
          if (v != null && v.isNotEmpty) payload[s.key] = v;
        case 'num':
          final t = _controllers[s.key]!.text.trim();
          if (t.isNotEmpty) {
            payload[s.key] = double.tryParse(t) ?? 0;
          } else if (s.required) {
            payload[s.key] = 0;
          }
        default:
          final t = _controllers[s.key]!.text.trim();
          if (t.isNotEmpty || s.required) payload[s.key] = t;
      }
    }
    if (widget.extraPayload != null) payload.addAll(widget.extraPayload!());
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        final id = widget.idKey != null
            ? sOf(widget.existing![widget.idKey])
            : idOf(widget.existing!);
        await state.api.patch('${widget.path}/$id', payload);
      } else {
        await state.api.post(widget.path, payload);
      }
    }, success: 'Saved successfully');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: widget.title,
    formKey: _formKey,
    saving: _saving,
    saveLabel: widget.saveLabel,
    onSave: _save,
    children: [
      if (widget.header != null) widget.header!,
      for (final s in widget.specs)
        switch (s.type) {
          'switch' => SwitchRow(
            label: s.label,
            value: _values[s.key] == true,
            onChanged: (v) => setState(() => _values[s.key] = v),
          ),
          'date' => DateField(
            label: s.label,
            required: s.required,
            value: _values[s.key] as DateTime?,
            onChanged: (d) => setState(() => _values[s.key] = d),
          ),
          'dropdown' => DropField<String>(
            label: s.label,
            required: s.required,
            hint: s.hint ?? 'Select',
            value: _values[s.key] as String?,
            items: dropItems(_options[s.key] ?? s.options),
            onChanged: (v) => setState(() => _values[s.key] = v),
          ),
          'password' => PasswordField(
            controller: _controllers[s.key]!,
            label: s.label,
          ),
          'num' => numField(
            _controllers[s.key]!,
            s.label,
            required: s.required,
            hint: s.hint,
          ),
          'textarea' => akField(
            _controllers[s.key]!,
            s.label,
            required: s.required,
            hint: s.hint,
            maxLines: 3,
          ),
          'phone' => akField(
            _controllers[s.key]!,
            s.label,
            required: s.required,
            hint: s.hint,
            icon: Icons.phone_outlined,
            keyboard: TextInputType.phone,
          ),
          'email' => akField(
            _controllers[s.key]!,
            s.label,
            required: s.required,
            hint: s.hint,
            icon: Icons.email_outlined,
            keyboard: TextInputType.emailAddress,
          ),
          _ => akField(
            _controllers[s.key]!,
            s.label,
            required: s.required,
            hint: s.hint,
          ),
        },
    ],
  );
}

/// Generic searchable list over an API endpoint with add/edit/delete.
class CrudList extends StatefulWidget {
  const CrudList({
    super.key,
    required this.title,
    required this.path,
    required this.tileTitle,
    this.tileSubtitle,
    this.tileTrailing,
    this.tileTrailingSub,
    this.icon = Icons.list,
    this.searchHint = 'Search…',
    this.emptyMessage = 'Nothing here yet.',
    this.formBuilder,
    this.addLabel,
    this.onTap,
    this.header,
    this.queryParams,
    this.clientFilter,
    this.canDelete = true,
    this.actions,
    this.fabLabel,
    this.embedded = false,
  });
  final String title;
  final String path;
  final String Function(J) tileTitle;
  final String Function(J)? tileSubtitle;
  final String Function(J)? tileTrailing;
  final String Function(J)? tileTrailingSub;
  final IconData icon;
  final String searchHint;
  final String emptyMessage;
  final Widget Function(J? existing)? formBuilder;
  final String? addLabel;
  final void Function(J row, VoidCallback reload)? onTap;
  final Widget Function(List<J> rows)? header;
  final Map<String, String?> Function()? queryParams;
  final bool Function(J row)? clientFilter;
  final bool canDelete;
  final List<Widget>? actions;
  final String? fabLabel;
  final bool embedded;
  @override
  State<CrudList> createState() => _CrudListState();
}

class _CrudListState extends State<CrudList> {
  late Future<List<J>> _future;
  String _q = '';
  Timer? _debounce;

  Future<List<J>> _load() async {
    final params = <String, String?>{
      ...?widget.queryParams?.call(),
      if (_q.isNotEmpty) 'search': _q,
      'limit': '200',
    };
    var rows = asList(await state.api.get('${widget.path}${queryOf(params)}'));
    if (widget.clientFilter != null) {
      rows = rows.where(widget.clientFilter!).toList();
    }
    return rows;
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _openForm(J? existing) async {
    if (widget.formBuilder == null) return;
    final r = await push<bool>(context, widget.formBuilder!(existing));
    if (r == true) _reload();
  }

  Future<void> _delete(J row) async {
    final ok = await confirmDialog(
      context,
      'Delete ${widget.tileTitle(row)}?',
      'This cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    final done = await runAction(
      context,
      () async => state.api.delete('${widget.path}/${idOf(row)}'),
      success: 'Deleted',
    );
    if (done) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final fab = widget.formBuilder == null
        ? null
        : FloatingActionButton.extended(
            onPressed: () => _openForm(null),
            backgroundColor: primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: Text(widget.fabLabel ?? widget.addLabel ?? 'Add'),
          );
    final content = _content(context);
    if (widget.embedded) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: fab,
        body: content,
      );
    }
    return AkScaffold(
      title: widget.title,
      actions: widget.actions,
      fab: fab,
      body: content,
    );
  }

  Widget _content(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: SearchField(
          hint: widget.searchHint,
          onChanged: (v) {
            _q = v;
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 350), _reload);
          },
        ),
      ),
      Expanded(
        child: AsyncView<List<J>>(
          future: _future,
          onRetry: _reload,
          isEmpty: (d) => d.isEmpty && widget.header == null,
          emptyMessage: widget.emptyMessage,
          emptyIcon: widget.icon,
          builder: (rows) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
            children: [
              if (widget.header != null) widget.header!(rows),
              if (rows.isEmpty)
                SizedBox(
                  height: 260,
                  child: EmptyView(
                    message: widget.emptyMessage,
                    icon: widget.icon,
                  ),
                ),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: RowCard(
                    title: widget.tileTitle(r),
                    subtitle: widget.tileSubtitle?.call(r),
                    trailing: widget.tileTrailing?.call(r),
                    trailingSub: widget.tileTrailingSub?.call(r),
                    leading: AvatarCircle(
                      name: widget.tileTitle(r),
                      icon: widget.icon,
                    ),
                    onTap: widget.onTap != null
                        ? () => widget.onTap!(r, _reload)
                        : (widget.formBuilder != null
                              ? () => _openForm(r)
                              : null),
                    onLongPress: widget.canDelete && widget.formBuilder != null
                        ? () => _delete(r)
                        : null,
                  ),
                ),
              if (widget.canDelete &&
                  widget.formBuilder != null &&
                  rows.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Tap to open • Long-press to delete',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 11.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Detail sheet showing key/value rows + actions.
Future<void> detailSheet(
  BuildContext context, {
  required String title,
  required List<(String, String)> rows,
  List<Widget> actions = const [],
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: lineColor,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                children: [for (final r in rows) SummaryRow(r.$1, r.$2)],
              ),
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: actions),
          ],
        ],
      ),
    ),
  ),
);

/// Payment split sheet: rows of method+amount (+account), due remainder.
/// Returns payments list or null.
Future<List<J>?> paymentSheet(
  BuildContext context, {
  required double total,
  required bool allowDue,
  String title = 'Payment',
}) => showModalBottomSheet<List<J>>(
  context: context,
  isScrollControlled: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => _PaymentSheet(total: total, allowDue: allowDue, title: title),
);

class _PayRow {
  String method = 'cash';
  final amount = TextEditingController();
  String? accountId;
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({
    required this.total,
    required this.allowDue,
    required this.title,
  });
  final double total;
  final bool allowDue;
  final String title;
  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  final _rows = <_PayRow>[_PayRow()];
  List<J> _accounts = [];

  @override
  void initState() {
    super.initState();
    _rows.first.amount.text = widget.total.toStringAsFixed(0);
    state.api.listOrEmpty('/accounts').then((a) {
      if (mounted) setState(() => _accounts = a);
    });
  }

  double get _paid =>
      _rows.fold(0, (a, r) => a + (double.tryParse(r.amount.text) ?? 0));
  double get _due => (widget.total - _paid).clamp(0, double.infinity);
  double get _change => (_paid - widget.total).clamp(0, double.infinity);

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: lineColor,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            SummaryRow('Total payable', money(widget.total), bold: true),
            const Divider(),
            for (var i = 0; i < _rows.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: _rows[i].method,
                      isExpanded: true,
                      items: dropItems(const [
                        ('cash', 'Cash'),
                        ('bank', 'Bank'),
                        ('mobile_money', 'Mobile Money'),
                        ('card', 'Card'),
                        ('wallet', 'Wallet'),
                      ]),
                      onChanged: (v) =>
                          setState(() => _rows[i].method = v ?? 'cash'),
                      decoration: const InputDecoration(labelText: 'Method'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _rows[i].amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Amount'),
                    ),
                  ),
                  if (_rows.length > 1)
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline, color: red),
                      onPressed: () => setState(() => _rows.removeAt(i)),
                    ),
                ],
              ),
              if (_accounts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: DropdownButtonFormField<String>(
                    initialValue: _rows[i].accountId,
                    isExpanded: true,
                    hint: const Text('Account (default Cash)'),
                    items: _accounts
                        .map(
                          (a) => DropdownMenuItem(
                            value: idOf(a),
                            child: Text(
                              '${sOf(a['name'])} • ${money(dOf(a['balance']))}',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _rows[i].accountId = v),
                  ),
                ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: () => setState(() => _rows.add(_PayRow())),
              icon: const Icon(Icons.add),
              label: const Text('Add split payment'),
            ),
            const SizedBox(height: 12),
            SummaryRow('Paid', money(_paid), color: green),
            if (_due > 0)
              SummaryRow(
                widget.allowDue ? 'Due (baki)' : 'Remaining',
                money(_due),
                color: red,
                bold: true,
              ),
            if (_change > 0)
              SummaryRow(
                'Change to return',
                money(_change),
                color: primary,
                bold: true,
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _rows
                        ..clear()
                        ..add(
                          _PayRow()
                            ..amount.text = widget.total.toStringAsFixed(0),
                        );
                    }),
                    child: const Text('Full Cash'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () {
                      if (_due > 0 && !widget.allowDue) {
                        snack(
                          context,
                          'Select a customer/party for due, or pay in full.',
                          error: true,
                        );
                        return;
                      }
                      final payments = <J>[
                        for (final r in _rows)
                          if ((double.tryParse(r.amount.text) ?? 0) > 0)
                            {
                              'method': r.method,
                              'amount': double.parse(r.amount.text),
                              if (r.accountId != null) 'accountId': r.accountId,
                            },
                        if (_due > 0) {'method': 'due', 'amount': _due},
                      ];
                      Navigator.pop(context, payments);
                    },
                    child: const Text('Confirm Payment'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
