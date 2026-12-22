// AK Traders — app entry, auth, business gate, home, dashboard, drawer,
// bottom navigation with center Sale button, rule-based assistant.
import 'dart:async';

import 'package:flutter/material.dart';

import 'core.dart';
import 'screens_catalog.dart';
import 'screens_finance.dart';
import 'screens_manage.dart';
import 'screens_trade.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  businessGateBuilder = () => const BusinessGateScreen(canGoBack: true);
  runApp(const AkApp());
}

class AkApp extends StatefulWidget {
  const AkApp({super.key});
  @override
  State<AkApp> createState() => _AkAppState();
}

class _AkAppState extends State<AkApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    state.addListener(_onState);
    state.api.onAuthLost = () => state.bump();
    state.init().then((_) => state.syncOfflineSales());
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) state.syncOfflineSales();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    state.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AK Traders',
      debugShowCheckedModeBanner: false,
      theme: akTheme(seed: state.seedColor),
      darkTheme: akTheme(dark: true, seed: state.seedColor),
      themeMode: state.themeMode,
      builder: (context, child) => Directionality(
        textDirection: state.language == 'ur'
            ? TextDirection.rtl
            : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      home: !state.ready
          ? const Scaffold(body: PastelBackground(child: LoadingView()))
          : !state.loggedIn
          ? const AuthScreen()
          : !state.hasBusiness
          ? const BusinessGateScreen()
          : const ShellScreen(),
    );
  }
}

// ---------------------------------- Auth -----------------------------------
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _login = true;
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_login && _password.text != _confirm.text) {
      snack(context, 'Password and confirm password do not match', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final res = _login
          ? await state.api.post(
              '/auth/login',
              {'email': _email.text.trim(), 'password': _password.text},
              tenant: false,
              auth: false,
            )
          : await state.api.post(
              '/auth/register',
              {
                'name': _name.text.trim(),
                'email': _email.text.trim(),
                'phone': _phone.text.trim(),
                'password': _password.text,
                'confirmPassword': _confirm.text,
              },
              tenant: false,
              auth: false,
            );
      await state.setAuth(res);
      await state.loadBusinesses();
      if (mounted) {
        snack(
          context,
          _login
              ? 'Login successful'
              : 'Account created — welcome to AK Traders',
        );
      }
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PastelBackground(
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  const AkLogo(size: 84),
                  const SizedBox(height: 16),
                  const Text(
                    'AK Traders',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  const Text(
                    'POS • KG Weight Selling • Dues • Stock • Online Shop',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 13.5),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            SegmentedButton<bool>(
                              segments: [
                                ButtonSegment(
                                  value: true,
                                  label: Text(tr('login')),
                                ),
                                ButtonSegment(
                                  value: false,
                                  label: Text(tr('signup')),
                                ),
                              ],
                              selected: {_login},
                              onSelectionChanged: (s) =>
                                  setState(() => _login = s.first),
                            ),
                            const SizedBox(height: 18),
                            if (!_login) ...[
                              akField(
                                _name,
                                'Full Name',
                                required: true,
                                icon: Icons.person_outline,
                              ),
                              akField(
                                _phone,
                                'Phone Number',
                                icon: Icons.phone_outlined,
                                keyboard: TextInputType.phone,
                              ),
                            ],
                            akField(
                              _email,
                              'Email Address',
                              required: true,
                              icon: Icons.email_outlined,
                              keyboard: TextInputType.emailAddress,
                            ),
                            PasswordField(
                              controller: _password,
                              label: 'Password',
                            ),
                            if (!_login)
                              PasswordField(
                                controller: _confirm,
                                label: 'Confirm Password',
                                validator: (v) => v != _password.text
                                    ? 'Passwords do not match'
                                    : null,
                              ),
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _busy ? null : _submit,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        _login
                                            ? Icons.login
                                            : Icons.person_add_alt,
                                      ),
                                label: Text(
                                  _login ? tr('login') : 'Create Account',
                                ),
                              ),
                            ),
                            if (_login)
                              TextButton(
                                onPressed: () => infoDialog(
                                  context,
                                  'Forgot Password?',
                                  'Password reset by email is not connected yet. '
                                      'Ask your business admin to reset your staff password, '
                                      'or contact support.',
                                ),
                                child: const Text('Forgot Password?'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// ------------------------------ Business gate ------------------------------
class BusinessGateScreen extends StatefulWidget {
  const BusinessGateScreen({super.key, this.canGoBack = false});
  final bool canGoBack;
  @override
  State<BusinessGateScreen> createState() => _BusinessGateScreenState();
}

class _BusinessGateScreenState extends State<BusinessGateScreen> {
  late Future<void> _future;
  @override
  void initState() {
    super.initState();
    _future = state.loadBusinesses();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: widget.canGoBack ? 'Switch / Manage Business' : 'Select Business',
    body: FutureBuilder<void>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const LoadingView();
        }
        if (snap.hasError) {
          return ErrorView(
            error: snap.error!,
            onRetry: () => setState(() => _future = state.loadBusinesses()),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Center(
              child: Column(
                children: [
                  const AkLogo(size: 64),
                  const SizedBox(height: 12),
                  Text(
                    'Assalam-o-Alaikum, ${state.userName}',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Text(
                    'Choose a business to continue, or create a new one.',
                    style: TextStyle(color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (state.businesses.isEmpty)
              const SizedBox(
                height: 180,
                child: EmptyView(
                  message:
                      'No business yet.\nCreate your first business below.',
                  icon: Icons.storefront_outlined,
                ),
              ),
            for (final entry in state.businesses)
              Builder(
                builder: (context) {
                  final b = asMap(entry['business']);
                  final selected = idOf(b) == state.api.businessId;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: RowCard(
                      title: sOf(b['name'], 'Business'),
                      subtitle:
                          '${titleCase(sOf(entry['role']))} • ${sOf(b['currency'], 'PKR')}${sOf(b['address']).isEmpty ? '' : ' • ${sOf(b['address'])}'}',
                      trailing: selected ? '✓ Current' : null,
                      leading: AvatarCircle(
                        name: sOf(b['name']),
                        icon: Icons.storefront_outlined,
                      ),
                      onTap: () async {
                        await state.selectBusiness(b, sOf(entry['role']));
                        state.syncOfflineSales();
                        if (context.mounted && widget.canGoBack) {
                          Navigator.pop(context, true);
                        }
                      },
                    ),
                  );
                },
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () async {
                final r = await push<bool>(
                  context,
                  const CreateBusinessScreen(),
                );
                if (r == true) {
                  setState(() => _future = state.loadBusinesses());
                  if (context.mounted && widget.canGoBack) {
                    Navigator.pop(context, true);
                  }
                }
              },
              icon: const Icon(Icons.add_business_outlined),
              label: const Text('Create New Business'),
            ),
            if (!widget.canGoBack)
              TextButton.icon(
                onPressed: () async {
                  try {
                    await state.api.post('/auth/logout', {
                      'refreshToken': state.api.refreshToken,
                    }, tenant: false);
                  } catch (_) {}
                  await state.clearSession();
                },
                icon: const Icon(Icons.logout_outlined),
                label: const Text('Log Out'),
              ),
          ],
        );
      },
    ),
  );
}

class CreateBusinessScreen extends StatefulWidget {
  const CreateBusinessScreen({super.key});
  @override
  State<CreateBusinessScreen> createState() => _CreateBusinessScreenState();
}

class _CreateBusinessScreenState extends State<CreateBusinessScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _opening = TextEditingController();
  String _category = 'Retail / General Store';
  String _currency = 'PKR';
  bool _online = false;
  String _logoUrl = '';
  bool _saving = false;

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      final res = await state.api.post('/businesses', {
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'address': _address.text.trim(),
        'currency': _currency,
        'language': state.language,
        if (_logoUrl.isNotEmpty) 'logoUrl': _logoUrl,
      }, tenant: false);
      final created = asMap(unwrap(res));
      final business = created['business'] is Map
          ? asMap(created['business'])
          : created;
      await state.loadBusinesses();
      final entry = state.businesses
          .where((e) => idOf(asMap(e['business'])) == idOf(business))
          .firstOrNull;
      await state.selectBusiness(
        business,
        entry == null ? 'admin' : sOf(entry['role'], 'admin'),
      );
      final opening = double.tryParse(_opening.text.trim()) ?? 0;
      if (opening > 0) {
        final accounts = await state.api.listOrEmpty('/accounts');
        final cash =
            accounts.where((a) => bOf(a['isDefault'])).firstOrNull ??
            accounts.firstOrNull;
        if (cash != null) {
          await state.api.patch('/accounts/${idOf(cash)}', {
            'openingBalance': opening,
          });
        }
      }
      if (_online) {
        await state.api.patch('/online-shop', {
          'enabled': true,
          'slug': _name.text.trim().toLowerCase().replaceAll(
            RegExp(r'[^a-z0-9]+'),
            '-',
          ),
        });
      }
    }, success: 'Business created');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Create New Business',
    formKey: _formKey,
    saving: _saving,
    saveLabel: 'Create Business',
    onSave: _save,
    children: [
      PhotoPlaceholder(
        label: 'Business Logo',
        url: _logoUrl,
        height: 110,
        onChanged: (v) => setState(() => _logoUrl = v),
      ),
      DropField<String>(
        label: 'Business Category',
        required: true,
        value: _category,
        items: dropItems(const [
          ('Retail / General Store', 'Retail / General Store'),
          ('Wholesale', 'Wholesale'),
          ('Grocery / Kiryana', 'Grocery / Kiryana'),
          ('Pharmacy', 'Pharmacy'),
          ('Garments', 'Garments'),
          ('Electronics', 'Electronics'),
          ('Restaurant', 'Restaurant'),
          ('Other', 'Other'),
        ]),
        onChanged: (v) => setState(() => _category = v ?? _category),
      ),
      akField(
        _name,
        'Business Name',
        required: true,
        icon: Icons.storefront_outlined,
      ),
      akField(
        _phone,
        'Phone',
        icon: Icons.phone_outlined,
        keyboard: TextInputType.phone,
      ),
      akField(_address, 'Address', maxLines: 2),
      DropField<String>(
        label: 'Currency',
        value: _currency,
        items: dropItems(const [
          ('PKR', 'PKR — Pakistani Rupee'),
          ('USD', 'USD — US Dollar'),
          ('AED', 'AED — UAE Dirham'),
          ('SAR', 'SAR — Saudi Riyal'),
        ]),
        onChanged: (v) => setState(() => _currency = v ?? 'PKR'),
      ),
      numField(_opening, 'Opening Balance (Cash)'),
      SwitchRow(
        label: 'Enable Online Business',
        subtitle: 'Turn on your online shop right away',
        value: _online,
        onChanged: (v) => setState(() => _online = v),
      ),
    ],
  );
}

// ---------------------------------- Shell ----------------------------------
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});
  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const HomeScreen(),
      const DashboardScreen(),
      const OnlineShopScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(index: _index, children: pages),
          Positioned(
            right: 16,
            bottom: 96,
            child: FloatingActionButton(
              heroTag: 'aiAssistant',
              backgroundColor: purple,
              foregroundColor: Colors.white,
              tooltip: 'AI Assistant',
              onPressed: () => showAssistantSheet(context),
              child: const Icon(Icons.auto_awesome),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomAppBar(
        height: 72,
        padding: EdgeInsets.zero,
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: Row(
          children: [
            _navItem(0, Icons.home_outlined, Icons.home, tr('home')),
            _navItem(
              1,
              Icons.dashboard_outlined,
              Icons.dashboard,
              tr('dashboard'),
            ),
            const SizedBox(width: 72),
            _navItem(
              2,
              Icons.storefront_outlined,
              Icons.storefront,
              tr('onlineShop'),
            ),
            _navItem(3, Icons.settings_outlined, Icons.settings, tr('setting')),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'saleFab',
        backgroundColor: primary,
        foregroundColor: Colors.white,
        tooltip: 'Add Sale',
        shape: const CircleBorder(),
        onPressed: () => push(context, const SaleScreen()),
        child: const Icon(Icons.point_of_sale, size: 28),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }

  Widget _navItem(int index, IconData icon, IconData activeIcon, String label) {
    final selected = _index == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _index = index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? activeIcon : icon,
              color: selected ? primary : muted,
              size: 24,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: selected ? primary : muted,
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------- Home tiles --------------------------------
typedef TileDef = (String, IconData, Widget Function());

List<TileDef> homeTiles() => [
  (
    'Income/Expense',
    Icons.swap_vert_circle_outlined,
    () => const IncomeExpenseScreen(),
  ),
  ('All Party', Icons.people_outline, () => const PartiesScreen()),
  ('Products', Icons.inventory_2_outlined, () => const ProductsScreen()),
  ('Sale', Icons.point_of_sale_outlined, () => const SaleScreen()),
  ('Sales List', Icons.receipt_long_outlined, () => const SalesListScreen()),
  (
    'Due List',
    Icons.account_balance_wallet_outlined,
    () => const DueListScreen(),
  ),
  ('Purchase', Icons.local_shipping_outlined, () => const PurchaseScreen()),
  (
    'Purchase List',
    Icons.assignment_outlined,
    () => const PurchaseListScreen(),
  ),
  (
    'Due Collection',
    Icons.payments_outlined,
    () => const DueCollectionScreen(),
  ),
  ('My Stock', Icons.warehouse_outlined, () => const MyStockScreen()),
  ('Accounts', Icons.account_balance_outlined, () => const AccountsScreen()),
  ('Transactions', Icons.swap_horiz_outlined, () => const TransactionsScreen()),
  (
    'Production',
    Icons.precision_manufacturing_outlined,
    () => const ProductionScreen(),
  ),
  (
    'Production List',
    Icons.factory_outlined,
    () => const ProductionListScreen(),
  ),
  ('Loss/Profit', Icons.trending_up, () => const LossProfitScreen()),
  ('Invest', Icons.savings_outlined, () => const InvestScreen()),
  (
    'Invest List',
    Icons.account_balance_wallet_outlined,
    () => const InvestScreen(listMode: true),
  ),
  ('Reports', Icons.assessment_outlined, () => const ReportsScreen()),
  ('Loan', Icons.handshake_outlined, () => const LoanScreen()),
  ('Quotations', Icons.request_quote_outlined, () => const QuotationsScreen()),
  (
    'Balance Transfer',
    Icons.compare_arrows_outlined,
    () => const BalanceTransferScreen(),
  ),
  (
    'Products Ledger',
    Icons.menu_book_outlined,
    () => const ProductsScreen(ledgerMode: true),
  ),
  ('Warehouse', Icons.warehouse_outlined, () => const WarehouseScreen()),
  (
    'Parties Ledger',
    Icons.people_alt_outlined,
    () => const PartiesScreen(ledgerMode: true, title: 'Parties Ledger'),
  ),
  ('Damage', Icons.report_problem_outlined, () => const DamageScreen()),
  (
    'Stock Adjustment',
    Icons.tune_outlined,
    () => const StockAdjustmentScreen(),
  ),
  (
    'Stock Transfer',
    Icons.swap_horiz_outlined,
    () => const StockTransferScreen(),
  ),
  ('Tax Rates', Icons.percent_outlined, () => const TaxRatesScreen()),
  ('Staff', Icons.badge_outlined, () => const StaffScreen()),
  ('Staff Ledger', Icons.menu_book_outlined, () => const StaffLedgerScreen()),
  ('Barcode', Icons.qr_code_2_outlined, () => const BarcodeScreen()),
  ('HRM', Icons.groups_outlined, () => const HrmScreen()),
  ('Asset Management', Icons.domain_outlined, () => const AssetsScreen()),
  (
    'Printer Settings',
    Icons.print_outlined,
    () => const PrinterSettingsScreen(),
  ),
  ('Help & Support', Icons.help_outline, () => const HelpScreen()),
];

// ---------------------------------- Home -----------------------------------
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PeriodSelection _period = PeriodSelection(Period.daily);
  late Future<(J, double, int)> _future;

  Future<(J, double, int)> _load() async {
    final dashParams = _period.period == Period.custom
        ? queryOf({'period': 'custom', ..._period.params})
        : queryOf({'period': _period.period.apiValue});
    final results = await Future.wait([
      state.api.mapOrEmpty('/dashboard$dashParams'),
      state.api.listOrEmpty('/due-collection${queryOf(_period.params)}'),
      state.api.listOrEmpty('/notifications'),
      state.api.mapOrEmpty('/due-list'),
    ]);
    final dueCollect = (results[1] as List<J>)
        .where((r) => sOf(r['kind']) != 'payment')
        .fold<double>(0, (a, r) => a + dOf(r['amount']));
    final unread = (results[2] as List<J>).where((n) => !bOf(n['read'])).length;
    final dash = results[0] as J;
    final dueTotals = asMap((results[3] as J)['totals']);
    dash['_receivable'] =
        dOf(dueTotals['partyReceivable']) + dOf(dueTotals['receivable']);
    dash['_payable'] =
        dOf(dueTotals['partyPayable']) + dOf(dueTotals['payable']);
    return (dash, dueCollect, unread);
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) {
    final tiles = homeTiles();
    return Scaffold(
      drawer: const AppDrawer(),
      body: PastelBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
              children: [
                Row(
                  children: [
                    Builder(
                      builder: (ctx) => IconButton(
                        icon: const Icon(Icons.menu, color: ink),
                        onPressed: () => Scaffold.of(ctx).openDrawer(),
                      ),
                    ),
                    const AkLogo(size: 42),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.businessName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                          const Text(
                            'AK Traders',
                            style: TextStyle(color: muted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    FutureBuilder<(J, double, int)>(
                      future: _future,
                      builder: (context, snap) => IconButton(
                        tooltip: 'Notifications',
                        icon: Badge(
                          isLabelVisible: (snap.data?.$3 ?? 0) > 0,
                          label: Text('${snap.data?.$3 ?? 0}'),
                          child: const Icon(
                            Icons.notifications_outlined,
                            color: ink,
                          ),
                        ),
                        onPressed: () async {
                          await push(context, const NotificationsScreen());
                          _reload();
                        },
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => push(context, const ProfileScreen()),
                      child: AvatarCircle(name: state.userName, size: 42),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AsyncView<(J, double, int)>(
                  future: _future,
                  onRetry: _reload,
                  builder: (data) {
                    final (dash, dueCollect, _) = data;
                    final sales = asMap(dash['sales']);
                    final purchases = asMap(dash['purchases']);
                    return Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [primary, purple],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33008AE8),
                            blurRadius: 18,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Business Summary',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              PeriodDropdown(
                                selection: _period,
                                onChanged: (p) {
                                  _period = p;
                                  _reload();
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _summaryCell('Sale', dOf(sales['total'])),
                              _summaryCell('Expense', dOf(dash['expenses'])),
                              _summaryCell('Purchase', dOf(purchases['total'])),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _summaryCell(
                                'Sale Due',
                                dOf(dash['_receivable']),
                              ),
                              _summaryCell('Due Collect', dueCollect),
                              _summaryCell('Balance', dOf(dash['cashBalance'])),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                if (state.pendingSync > 0) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const IconBadge(
                        icon: Icons.cloud_off_outlined,
                        color: amber,
                      ),
                      title: Text(
                        '${state.pendingSync} offline sale(s) pending sync',
                      ),
                      trailing: FilledButton(
                        onPressed: () async {
                          final n = await state.syncOfflineSales();
                          if (context.mounted) {
                            snack(
                              context,
                              n > 0
                                  ? 'Synced $n sale(s)'
                                  : 'Still offline — will retry later.',
                            );
                          }
                          _reload();
                        },
                        child: const Text('Sync'),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.9,
                  ),
                  itemCount: tiles.length,
                  itemBuilder: (_, i) {
                    final color = tileColors[i % tileColors.length];
                    return Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => push(context, tiles[i].$3()),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconBadge(
                                icon: tiles[i].$2,
                                color: color,
                                size: 50,
                              ),
                              const SizedBox(height: 9),
                              Text(
                                tiles[i].$1,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                Card(
                  child: ListTile(
                    leading: const IconBadge(
                      icon: Icons.chat_outlined,
                      color: green,
                    ),
                    title: const Text(
                      'Need Help? Chat on WhatsApp',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Copy a support message and send it to us',
                    ),
                    trailing: const Icon(Icons.chevron_right, color: muted),
                    onTap: () => copyText(
                      context,
                      'Assalam-o-Alaikum, I need help with AK Traders app.',
                      'Support message',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  child: ListTile(
                    leading: const IconBadge(
                      icon: Icons.star_outline,
                      color: amber,
                    ),
                    title: const Text(
                      'Do you like us? Rate Us',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text('Your feedback helps us improve'),
                    trailing: const Icon(Icons.chevron_right, color: muted),
                    onTap: () => infoDialog(
                      context,
                      'Rate AK Traders',
                      'Thank you for using AK Traders! Store rating will be available when the app is published.',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _summaryCell(String label, double value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 2),
        Text(
          '${state.currency} ${numFmt(value)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
      ],
    ),
  );
}

// --------------------------------- Drawer ----------------------------------
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  Widget _item(
    BuildContext context,
    IconData icon,
    String label,
    Widget page,
  ) => ListTile(
    dense: true,
    leading: Icon(icon, color: primary, size: 22),
    title: Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
    ),
    onTap: () {
      Navigator.pop(context);
      push(context, page);
    },
  );

  Widget _group(BuildContext context, String title, List<Widget> children) =>
      ExpansionTile(
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        childrenPadding: const EdgeInsets.only(left: 12),
        children: children,
      );

  @override
  Widget build(BuildContext context) => Drawer(
    child: SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [primary, purple]),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AkLogo(size: 54),
                const SizedBox(height: 12),
                Text(
                  state.businessName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${state.userName} • ${titleCase(state.role)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          _group(context, 'Main Menu', [
            _item(
              context,
              Icons.swap_vert_circle_outlined,
              'Income/Expense',
              const IncomeExpenseScreen(),
            ),
            _group(context, 'Sales', [
              _item(
                context,
                Icons.point_of_sale_outlined,
                'Add Sale',
                const SaleScreen(),
              ),
              _item(
                context,
                Icons.receipt_long_outlined,
                'Sales List',
                const SalesListScreen(),
              ),
              _item(
                context,
                Icons.request_quote_outlined,
                'Quotations',
                const QuotationsScreen(),
              ),
              _item(
                context,
                Icons.drafts_outlined,
                'Draft Sales',
                const DraftsScreen(),
              ),
            ]),
            _group(context, 'Purchase', [
              _item(
                context,
                Icons.local_shipping_outlined,
                'Add Purchase',
                const PurchaseScreen(),
              ),
              _item(
                context,
                Icons.assignment_outlined,
                'Purchase List',
                const PurchaseListScreen(),
              ),
            ]),
            _group(context, 'Products', [
              _item(
                context,
                Icons.inventory_2_outlined,
                'Products',
                const ProductsScreen(),
              ),
              _item(
                context,
                Icons.add_box_outlined,
                'Add Product',
                const ProductForm(),
              ),
              _item(
                context,
                Icons.warehouse_outlined,
                'My Stock',
                const MyStockScreen(),
              ),
            ]),
            _group(context, 'Stock / Inventory', [
              _item(
                context,
                Icons.warehouse_outlined,
                'Warehouse',
                const WarehouseScreen(),
              ),
              _item(
                context,
                Icons.tune_outlined,
                'Stock Adjustment',
                const StockAdjustmentScreen(),
              ),
              _item(
                context,
                Icons.swap_horiz_outlined,
                'Stock Transfer',
                const StockTransferScreen(),
              ),
              _item(
                context,
                Icons.report_problem_outlined,
                'Damage',
                const DamageScreen(),
              ),
            ]),
            _group(context, 'Parties', [
              _item(
                context,
                Icons.people_outline,
                'All Party',
                const PartiesScreen(),
              ),
              _item(
                context,
                Icons.account_balance_wallet_outlined,
                'Due List',
                const DueListScreen(),
              ),
              _item(
                context,
                Icons.payments_outlined,
                'Due Collection',
                const DueCollectionScreen(),
              ),
              _item(
                context,
                Icons.menu_book_outlined,
                'Parties Ledger',
                const PartiesScreen(ledgerMode: true, title: 'Parties Ledger'),
              ),
            ]),
          ]),
          _group(context, 'Finance & Mgmt', [
            _item(
              context,
              Icons.account_balance_outlined,
              'Accounts',
              const AccountsScreen(),
            ),
            _item(
              context,
              Icons.receipt_long_outlined,
              'Transactions',
              const TransactionsScreen(),
            ),
            _item(
              context,
              Icons.compare_arrows_outlined,
              'Balance Transfer',
              const BalanceTransferScreen(),
            ),
            _item(
              context,
              Icons.menu_book_outlined,
              'Ledger',
              const PartiesScreen(ledgerMode: true, title: 'Parties Ledger'),
            ),
            _item(
              context,
              Icons.account_balance_wallet_outlined,
              'Due List',
              const DueListScreen(),
            ),
            _item(
              context,
              Icons.trending_up,
              'Loss/Profit',
              const LossProfitScreen(),
            ),
            _item(
              context,
              Icons.admin_panel_settings_outlined,
              'User Role',
              const StaffScreen(),
            ),
          ]),
          _group(context, 'Reports & More', [
            _item(
              context,
              Icons.assessment_outlined,
              'Reports',
              const ReportsScreen(),
            ),
            _item(
              context,
              Icons.menu_book_outlined,
              'Products Ledger',
              const ProductsScreen(ledgerMode: true),
            ),
            _item(
              context,
              Icons.percent_outlined,
              'Tax Rates',
              const TaxRatesScreen(),
            ),
            _item(
              context,
              Icons.qr_code_2_outlined,
              'Barcode',
              const BarcodeScreen(),
            ),
            _item(
              context,
              Icons.domain_outlined,
              'Asset Management',
              const AssetsScreen(),
            ),
            _item(
              context,
              Icons.verified_user_outlined,
              'Warranty',
              const WarrantyScreen(),
            ),
          ]),
          _group(context, 'Production & More', [
            _item(
              context,
              Icons.precision_manufacturing_outlined,
              'Production',
              const ProductionScreen(),
            ),
            _item(
              context,
              Icons.factory_outlined,
              'Production List',
              const ProductionListScreen(),
            ),
            _item(
              context,
              Icons.savings_outlined,
              'Invest',
              const InvestScreen(),
            ),
            _item(
              context,
              Icons.handshake_outlined,
              'Loan',
              const LoanScreen(),
            ),
            _item(context, Icons.groups_outlined, 'HRM', const HrmScreen()),
            _item(
              context,
              Icons.print_outlined,
              'Printer Settings',
              const PrinterSettingsScreen(),
            ),
            _item(
              context,
              Icons.help_outline,
              'Help & Support',
              const HelpScreen(),
            ),
            _item(context, Icons.star_outline, 'Rate Us', const HelpScreen()),
          ]),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.settings_outlined, color: primary),
            title: const Text(
              'Setting',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            onTap: () {
              Navigator.pop(context);
              push(context, const SettingsScreen());
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout_outlined, color: red),
            title: const Text(
              'Log Out',
              style: TextStyle(fontWeight: FontWeight.w700, color: red),
            ),
            onTap: () async {
              Navigator.pop(context);
              final ok = await confirmDialog(
                context,
                'Log Out?',
                'You will need to log in again.',
                confirmLabel: 'Log Out',
              );
              if (!ok) return;
              try {
                await state.api.post('/auth/logout', {
                  'refreshToken': state.api.refreshToken,
                }, tenant: false);
              } catch (_) {}
              await state.clearSession();
            },
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'AK Traders • Version 1.0.0',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ),
        ],
      ),
    ),
  );
}

// ------------------------------- Dashboard ---------------------------------
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  PeriodSelection _period = PeriodSelection(Period.monthly);
  bool _showMetrics = true;
  late Future<J> _future;

  Future<J> _load() async {
    final dashParams = _period.period == Period.custom
        ? queryOf({'period': 'custom', ..._period.params})
        : queryOf({'period': _period.period.apiValue});
    final results = await Future.wait([
      state.api.mapOrEmpty('/dashboard$dashParams'),
      state.api
          .get('/transactions${queryOf({..._period.params, 'limit': '500'})}')
          .then((r) => r)
          .catchError((_) => null),
      state.api.listOrEmpty('/due-collection${queryOf(_period.params)}'),
      state.api.listOrEmpty('/loans?limit=200'),
      state.api.mapOrEmpty('/invest'),
      state.api.listOrEmpty('/production?limit=200'),
      state.api.mapOrEmpty('/reports/sale-return${queryOf(_period.params)}'),
      state.api.mapOrEmpty(
        '/reports/purchase-return${queryOf(_period.params)}',
      ),
      state.api.mapOrEmpty('/due-list'),
    ]);
    final dash = results[0] as J;
    final txnRows = asList(results[1]);
    final dueRows = results[2] as List<J>;
    final loans = results[3] as List<J>;
    final invest = results[4] as J;
    final production = results[5] as List<J>;
    final saleReturns = asList(asMap(results[6])['rows']);
    final purchaseReturns = asList(asMap(results[7])['rows']);
    final dueTotals = asMap((results[8] as J)['totals']);
    double sumDir(String dir) => txnRows
        .where((r) => sOf(r['direction']) == dir)
        .fold<double>(0, (a, r) => a + dOf(r['amount']));
    return {
      ...dash,
      '_received': sumDir('in'),
      '_paid': sumDir('out'),
      '_dueReceived': dueRows
          .where((r) => sOf(r['kind']) != 'payment')
          .fold<double>(0, (a, r) => a + dOf(r['amount'])),
      '_duePaid': dueRows
          .where((r) => sOf(r['kind']) == 'payment')
          .fold<double>(0, (a, r) => a + dOf(r['amount'])),
      '_loanCount': loans.length,
      '_loanBalance': loans.fold<double>(0, (a, r) => a + dOf(r['balance'])),
      '_investBalance': dOf(asMap(invest['totals'])['balance']),
      '_investCount': asList(invest['investors']).length,
      '_productionCount': production.length,
      '_saleReturn': saleReturns.fold<double>(0, (a, r) => a + dOf(r['total'])),
      '_purchaseReturn': purchaseReturns.fold<double>(
        0,
        (a, r) => a + dOf(r['total']),
      ),
      '_receivable':
          dOf(dueTotals['partyReceivable']) + dOf(dueTotals['receivable']),
      '_payable': dOf(dueTotals['partyPayable']) + dOf(dueTotals['payable']),
    };
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppDrawer(),
    appBar: AppBar(title: Text(tr('dashboard'))),
    body: PastelBackground(
      child: AsyncView<J>(
        future: _future,
        onRetry: _reload,
        builder: (dash) {
          final sales = asMap(dash['sales']);
          final purchases = asMap(dash['purchases']);
          final profit = asMap(dash['profit']);
          final trend = asList(dash['salesTrend']);
          final segments = <(String, double, Color)>[
            ('Sale', dOf(sales['total']), primary),
            ('Purchase', dOf(purchases['total']), purple),
            ('Income', dOf(dash['income']), green),
            ('Expense', dOf(dash['expenses']), red),
          ];
          final metrics = <(String, String, IconData, Color)>[
            (
              'Received / ${state.creditLabel}',
              money(dOf(dash['_received'])),
              Icons.south_west,
              green,
            ),
            (
              'Paid / ${state.debitLabel}',
              money(dOf(dash['_paid'])),
              Icons.north_east,
              red,
            ),
            ('Income', money(dOf(dash['income'])), Icons.south_west, green),
            ('Expense', money(dOf(dash['expenses'])), Icons.north_east, red),
            (
              'Sale',
              money(dOf(sales['total'])),
              Icons.point_of_sale_outlined,
              primary,
            ),
            (
              'Purchase',
              money(dOf(purchases['total'])),
              Icons.local_shipping_outlined,
              purple,
            ),
            (
              'Sale Due (AR)',
              money(dOf(dash['_receivable'])),
              Icons.account_balance_wallet_outlined,
              amber,
            ),
            (
              'Purchase Due (AP)',
              money(dOf(dash['_payable'])),
              Icons.handshake_outlined,
              red,
            ),
            (
              'Due Received',
              money(dOf(dash['_dueReceived'])),
              Icons.payments_outlined,
              green,
            ),
            (
              'Due Paid',
              money(dOf(dash['_duePaid'])),
              Icons.payments_outlined,
              amber,
            ),
            (
              'Loss / Profit',
              money(dOf(profit['netProfit'])),
              Icons.trending_up,
              dOf(profit['netProfit']) >= 0 ? green : red,
            ),
            (
              'Loan',
              money(dOf(dash['_loanBalance'])),
              Icons.handshake_outlined,
              purple,
            ),
            (
              'Invest',
              money(dOf(dash['_investBalance'])),
              Icons.savings_outlined,
              primary,
            ),
            (
              'Production Count',
              '${dash['_productionCount'] ?? 0}',
              Icons.precision_manufacturing_outlined,
              purple,
            ),
            (
              'Sale Count',
              '${sales['count'] ?? 0}',
              Icons.receipt_long_outlined,
              primary,
            ),
            (
              'Purchase Count',
              '${purchases['count'] ?? 0}',
              Icons.assignment_outlined,
              purple,
            ),
            (
              'Sale Return',
              money(dOf(dash['_saleReturn'])),
              Icons.assignment_return_outlined,
              amber,
            ),
            (
              'Purchase Return',
              money(dOf(dash['_purchaseReturn'])),
              Icons.assignment_returned_outlined,
              amber,
            ),
            (
              'Loan Count',
              '${dash['_loanCount'] ?? 0}',
              Icons.handshake_outlined,
              purple,
            ),
            (
              'Invest Count',
              '${dash['_investCount'] ?? 0}',
              Icons.savings_outlined,
              primary,
            ),
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [primary, purple]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet,
                      color: Colors.white,
                      size: 38,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Available Balance',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            money(dOf(dash['cashBalance'])),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 27,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Stock value ${money(dOf(asMap(dash['stock'])['stockValue']))}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Metrics',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Switch(
                    value: _showMetrics,
                    activeThumbColor: primary,
                    onChanged: (v) => setState(() => _showMetrics = v),
                  ),
                ],
              ),
              PeriodFilter(
                selection: _period,
                onChanged: (p) {
                  _period = p;
                  _reload();
                },
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          DonutChart(
                            segments: segments,
                            size: 150,
                            centerValue: money(dOf(sales['total'])),
                            centerLabel: 'Sale',
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final s in segments)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: s.$3,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            s.$1,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          money(s.$2),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 28),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Sales Trend',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 8),
                      BarChart(
                        labels: [for (final t in trend) sOf(t['label'])],
                        values: [for (final t in trend) dOf(t['sales'])],
                      ),
                    ],
                  ),
                ),
              ),
              if (_showMetrics) ...[
                const SectionTitle('Business Metrics'),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.5,
                  ),
                  itemCount: metrics.length,
                  itemBuilder: (_, i) => StatMini(
                    label: metrics[i].$1,
                    value: metrics[i].$2,
                    icon: metrics[i].$3,
                    color: metrics[i].$4,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

// ------------------------------ Notifications ------------------------------
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<J>> _future;
  Future<List<J>> _load() async =>
      asList(await state.api.get('/notifications'));
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Notifications',
    body: AsyncView<List<J>>(
      future: _future,
      onRetry: _reload,
      isEmpty: (d) => d.isEmpty,
      emptyMessage:
          'No notifications. Low stock and due alerts will appear here.',
      emptyIcon: Icons.notifications_outlined,
      builder: (rows) => ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final n = rows[i];
          final icon = switch (sOf(n['type'])) {
            'low_stock' => Icons.warning_amber_outlined,
            'customer_due' => Icons.payments_outlined,
            'supplier_due' => Icons.handshake_outlined,
            _ => Icons.notifications_outlined,
          };
          return RowCard(
            title: sOf(n['title'], 'Notification'),
            subtitle: sOf(n['message']),
            badge: bOf(n['read']) ? null : 'New',
            leading: IconBadge(icon: icon, color: colorFor(sOf(n['type']))),
            onTap: () async {
              if (!bOf(n['read'])) {
                await state.api.patch('/notifications/${idOf(n)}/read', {});
                _reload();
              }
            },
          );
        },
      ),
    ),
  );
}

// --------------------------- Rule-based assistant --------------------------
Future<void> showAssistantSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _AssistantSheet(),
    );

class _AssistantSheet extends StatefulWidget {
  const _AssistantSheet();
  @override
  State<_AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<_AssistantSheet> {
  final _input = TextEditingController();
  final _messages = <(bool, String)>[
    (
      false,
      'Assalam-o-Alaikum! How can I help with sales, dues, ledger, accounts, reports, or stock?',
    ),
  ];
  bool _busy = false;

  static const _chips = [
    "Today's sale",
    'Due to collect',
    'Low stock',
    'Available balance',
    'This month profit',
    'Stock value',
  ];

  Future<String> _answer(String question) async {
    final q = question.toLowerCase();
    try {
      if (q.contains('due') || q.contains('baki') || q.contains('collect')) {
        final data = asMap(unwrap(await state.api.get('/due-list')));
        final totals = asMap(data['totals']);
        final receivable =
            dOf(totals['partyReceivable']) + dOf(totals['receivable']);
        final payable = dOf(totals['partyPayable']) + dOf(totals['payable']);
        final top = asList(data['parties'])
            .take(3)
            .map(
              (r) =>
                  '• ${sOf(asMap(r['party'])['name'])}: ${money(dOf(r['balance']).abs())}',
            );
        return 'Due to collect: ${money(receivable)}\nDue to pay: ${money(payable)}'
            '${top.isEmpty ? '' : '\nTop dues:\n${top.join('\n')}'}';
      }
      if (q.contains('low stock') || q.contains('stock')) {
        final low = asList(await state.api.get('/inventory/low-stock'));
        final dash = await state.api.mapOrEmpty('/dashboard?period=monthly');
        final stockValue = dOf(asMap(dash['stock'])['stockValue']);
        if (q.contains('value')) {
          return 'Current stock value: ${money(stockValue)}';
        }
        if (low.isEmpty) {
          return 'No low-stock products. Stock value: ${money(stockValue)}';
        }
        final lines = low.take(5).map((r) {
          final p = asMap(r['product']);
          return '• ${sOf(p['name'])}: ${qtyFmt(dOf(r['quantity']), weight: isWeightProduct(p))} left';
        });
        return '${low.length} product(s) are low on stock:\n${lines.join('\n')}';
      }
      if (q.contains('profit') || q.contains('loss')) {
        final lp = await state.api.mapOrEmpty('/loss-profit');
        return 'Net ${dOf(lp['netProfit']) >= 0 ? 'profit' : 'loss'}: ${money(dOf(lp['netProfit']).abs())}\n'
            'Revenue ${money(dOf(lp['revenue']))} • Expenses ${money(dOf(lp['expenses']))}';
      }
      if (q.contains('balance') ||
          q.contains('cash') ||
          q.contains('account')) {
        final accounts = await state.api.listOrEmpty('/accounts');
        final lines = accounts.map(
          (a) => '• ${sOf(a['name'])}: ${money(dOf(a['balance']))}',
        );
        final total = accounts.fold<double>(0, (a, r) => a + dOf(r['balance']));
        return 'Available balance: ${money(total)}\n${lines.join('\n')}';
      }
      if (q.contains('sale') || q.contains('today') || q.contains('sell')) {
        final period = q.contains('month') ? 'monthly' : 'daily';
        final dash = await state.api.mapOrEmpty('/dashboard?period=$period');
        final sales = asMap(dash['sales']);
        return '${period == 'daily' ? "Today's" : "This month's"} sale: ${money(dOf(sales['total']))} '
            '(${sales['count'] ?? 0} invoice(s))\nPaid: ${money(dOf(sales['paid']))} • Due: ${money(dOf(sales['due']))}';
      }
      if (q.contains('purchase')) {
        final dash = await state.api.mapOrEmpty('/dashboard?period=monthly');
        final purchases = asMap(dash['purchases']);
        return 'This month purchase: ${money(dOf(purchases['total']))} (${purchases['count'] ?? 0} invoice(s))';
      }
      if (q.contains('expense')) {
        final dash = await state.api.mapOrEmpty('/dashboard?period=monthly');
        return 'This month expense: ${money(dOf(dash['expenses']))}\nIncome: ${money(dOf(dash['income']))}';
      }
      return 'I can answer from your live business data. Try:\n'
          '• "Today\'s sale"\n• "Due to collect"\n• "Low stock"\n'
          '• "Available balance"\n• "This month profit"\n• "Stock value"';
    } catch (e) {
      return 'Sorry, I could not load that right now. ($e)';
    }
  }

  Future<void> _ask(String question) async {
    if (question.trim().isEmpty || _busy) return;
    setState(() {
      _messages.add((true, question.trim()));
      _busy = true;
      _input.clear();
    });
    final answer = await _answer(question);
    if (mounted) {
      setState(() {
        _messages.add((false, answer));
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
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
            const SizedBox(height: 12),
            const Row(
              children: [
                IconBadge(icon: Icons.auto_awesome, color: purple, size: 44),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AK Assistant',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Rule-based assistant — answers from your live business data, not an AI model.',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                children: [
                  for (final m in _messages)
                    Align(
                      alignment: m.$1
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.78,
                        ),
                        decoration: BoxDecoration(
                          color: m.$1 ? primary : const Color(0xFFF1F5FB),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          m.$2,
                          style: TextStyle(
                            color: m.$1 ? Colors.white : ink,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                  if (_busy)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _chips.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ActionChip(
                  label: Text(_chips[i]),
                  onPressed: () => _ask(_chips[i]),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    decoration: const InputDecoration(
                      hintText: 'Ask about sales, dues, stock…',
                      prefixIcon: Icon(Icons.chat_outlined),
                    ),
                    onSubmitted: _ask,
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () => _ask(_input.text),
                  child: const Icon(Icons.send_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
