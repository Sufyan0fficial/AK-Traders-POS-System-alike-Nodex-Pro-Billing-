import 'package:flutter/material.dart';

import 'core.dart';
import 'screens_catalog.dart';
import 'screens_home.dart';
import 'screens_more.dart';
import 'screens_ops.dart';
import 'screens_pos.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await state.init();
  runApp(const AkTradersApp());
}

class AkTradersApp extends StatelessWidget {
  const AkTradersApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => MaterialApp(
        title: 'AK Traders',
        debugShowCheckedModeBanner: false,
        theme: akTheme(),
        builder: (context, child) => Directionality(
          textDirection: state.language == 'ur'
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: child!,
        ),
        home: !state.ready
            ? const Scaffold(body: LoadingView())
            : !state.loggedIn
            ? const AuthScreen()
            : !state.hasBusiness
            ? const BusinessPickerScreen()
            : const ShellScreen(),
      ),
    );
  }
}

class _Dest {
  const _Dest(this.labelKey, this.icon);
  final String labelKey;
  final IconData icon;
}

const _dests = [
  _Dest('dashboard', Icons.dashboard_outlined),
  _Dest('pos', Icons.point_of_sale),
  _Dest('products', Icons.inventory_2_outlined),
  _Dest('inventory', Icons.warehouse_outlined),
  _Dest('purchases', Icons.shopping_cart_outlined),
  _Dest('parties', Icons.people_outline),
  _Dest('expenses', Icons.receipt_long_outlined),
  _Dest('reports', Icons.bar_chart),
  _Dest('insights', Icons.insights),
  _Dest('onlineStore', Icons.storefront_outlined),
  _Dest('staff', Icons.group_outlined),
  _Dest('notifications', Icons.notifications_outlined),
  _Dest('settings', Icons.settings_outlined),
];

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});
  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> with WidgetsBindingObserver {
  int _index = 0;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      state.syncOfflineSales();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) state.syncOfflineSales();
  }

  void _go(int i) => setState(() => _index = i);

  Widget _body(int i) => switch (i) {
    0 => DashboardScreen(go: _go),
    1 => const PosScreen(),
    2 => const ProductsScreen(),
    3 => const InventoryScreen(),
    4 => const PurchasesScreen(),
    5 => const PartiesScreen(),
    6 => const ExpensesScreen(),
    7 => const ReportsScreen(),
    8 => const InsightsScreen(),
    9 => const OnlineStoreScreen(),
    10 => const StaffScreen(),
    11 => const NotificationsScreen(),
    _ => const SettingsScreen(),
  };

  Future<void> _logout() async {
    if (!await confirmDialog(context, tr('logout'), 'Log out of AK Traders?')) {
      return;
    }
    try {
      await state.api.post('/auth/logout', {
        'refreshToken': state.api.refreshToken,
      }, tenant: false);
    } catch (_) {}
    await state.clearSession();
  }

  Future<void> _switchBusiness() async {
    await state.loadBusinesses();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Switch Business',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final e in state.businesses)
              ListTile(
                leading: const AkLogo(size: 36),
                title: Text(sOf(asMap(e['business'])['name'])),
                subtitle: Text(sOf(e['role'])),
                trailing: idOf(asMap(e['business'])) == state.api.businessId
                    ? const Icon(Icons.check_circle, color: accent)
                    : null,
                onTap: () async {
                  await state.selectBusiness(
                    asMap(e['business']),
                    sOf(e['role']),
                  );
                  if (mounted) {
                    Navigator.pop(context);
                    setState(() => _index = 0);
                  }
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 900;
    final visible = state.isCashier
        ? const [0, 1, 2, 5, 11, 12]
        : List.generate(_dests.length, (i) => i);
    final idx = visible.contains(_index) ? _index : 0;

    final drawer = Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [navy, navy2]),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AkLogo(size: 52),
                  const SizedBox(height: 12),
                  Text(
                    sOf(state.business?['name'], 'AK Traders'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${sOf(state.user?['name'])} • ${sOf(state.user?['email'])} • ${state.role}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final i in visible)
                    ListTile(
                      leading: Icon(
                        _dests[i].icon,
                        color: idx == i ? accent : null,
                      ),
                      title: Text(tr(_dests[i].labelKey)),
                      selected: idx == i,
                      selectedTileColor: accent.withValues(alpha: 0.08),
                      onTap: () {
                        Navigator.pop(context);
                        _go(i);
                      },
                    ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.swap_horiz),
                    title: const Text('Switch Business'),
                    onTap: () {
                      Navigator.pop(context);
                      _switchBusiness();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.language),
                    title: Text(tr('language')),
                    trailing: Text(state.language == 'ur' ? 'اردو' : 'English'),
                    onTap: () =>
                        state.setLanguage(state.language == 'ur' ? 'en' : 'ur'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.logout, color: Colors.redAccent),
                    title: Text(tr('logout')),
                    onTap: () {
                      Navigator.pop(context);
                      _logout();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    const bottomDests = [0, 1, 2, 5];
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: Row(
          children: [
            const AkLogo(size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${tr(_dests[idx].labelKey)} — ${sOf(state.business?['name'], 'AK Traders')}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          ListenableBuilder(
            listenable: state,
            builder: (context, _) => state.pendingSync == 0
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: '${tr('pendingSync')}: ${state.pendingSync}',
                    onPressed: () async {
                      final n = await state.syncOfflineSales();
                      if (context.mounted) {
                        snack(context, 'Synced $n offline sale(s)');
                      }
                    },
                    icon: Badge(
                      label: Text('${state.pendingSync}'),
                      child: const Icon(Icons.cloud_upload_outlined),
                    ),
                  ),
          ),
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            tooltip: tr('notifications'),
            onPressed: () => _go(11),
          ),
          if (wide) ...[
            IconButton(
              icon: const Icon(Icons.swap_horiz),
              tooltip: 'Switch Business',
              onPressed: _switchBusiness,
            ),
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: tr('logout'),
              onPressed: _logout,
            ),
          ],
        ],
      ),
      drawer: wide ? null : drawer,
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: visible.indexOf(idx),
                  onDestinationSelected: (i) => _go(visible[i]),
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: Colors.white,
                  leading: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: AkLogo(size: 44),
                  ),
                  destinations: [
                    for (final i in visible)
                      NavigationRailDestination(
                        icon: Icon(_dests[i].icon),
                        label: Text(tr(_dests[i].labelKey)),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _body(idx)),
              ],
            )
          : _body(idx),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: bottomDests.contains(idx)
                  ? bottomDests.indexOf(idx)
                  : 4,
              onDestinationSelected: (i) {
                if (i < 4) {
                  _go(bottomDests[i]);
                } else {
                  _scaffoldKey.currentState?.openDrawer();
                }
              },
              destinations: [
                for (final i in bottomDests)
                  NavigationDestination(
                    icon: Icon(_dests[i].icon),
                    label: tr(_dests[i].labelKey),
                  ),
                const NavigationDestination(
                  icon: Icon(Icons.menu),
                  label: 'More',
                ),
              ],
            ),
    );
  }
}
