import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core.dart';

// ------------------------------- Reports -----------------------------------
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _period = 'daily';
  late Future<J> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<J> _load() async {
    final r = await Future.wait([
      state.api.get('/reports/summary'),
      state.api.get('/reports/sales-trend?period=$_period'),
      state.api.get('/reports/profit-loss'),
      state.api.get('/reports/top-products'),
    ]);
    return {
      'summary': asMap(unwrap(r[0])),
      'trend': asList(unwrap(r[1])),
      'pl': asMap(unwrap(r[2])),
      'top': asList(unwrap(r[3])),
    };
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SalesScreen()),
            ),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Sales History / Returns'),
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'daily', label: Text('Daily')),
            ButtonSegment(value: 'weekly', label: Text('Weekly')),
            ButtonSegment(value: 'monthly', label: Text('Monthly')),
            ButtonSegment(value: 'yearly', label: Text('Yearly')),
          ],
          selected: {_period},
          onSelectionChanged: (s) {
            _period = s.first;
            _reload();
          },
        ),
        const SizedBox(height: 12),
        AsyncView<J>(
          future: _future,
          onRetry: _reload,
          builder: (data) {
            final summary = asMap(data['summary']);
            final trend = asList(data['trend']);
            final pl = asMap(data['pl']);
            final top = asList(data['top']);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GridView.count(
                  crossAxisCount: MediaQuery.sizeOf(context).width > 900
                      ? 4
                      : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.5,
                  children: [
                    StatCard(
                      label: 'Sales',
                      value: money(dOf(summary['sales'])),
                      icon: Icons.point_of_sale,
                    ),
                    StatCard(
                      label: 'Purchases',
                      value: money(dOf(summary['purchases'])),
                      icon: Icons.shopping_cart,
                      color: navy2,
                    ),
                    StatCard(
                      label: tr('expenses'),
                      value: money(dOf(summary['expenses'])),
                      icon: Icons.receipt_long,
                      color: Colors.red.shade600,
                    ),
                    StatCard(
                      label: 'Gross Profit',
                      value: money(dOf(summary['grossProfit'])),
                      icon: Icons.trending_up,
                      color: Colors.teal.shade700,
                    ),
                    StatCard(
                      label: 'Net Profit',
                      value: money(dOf(summary['netProfit'])),
                      icon: Icons.account_balance_wallet,
                      color: Colors.green.shade700,
                    ),
                    StatCard(
                      label: tr('stockValue'),
                      value: money(dOf(summary['stockValue'])),
                      icon: Icons.inventory_2,
                      color: navy2,
                    ),
                  ],
                ),
                SectionTitle('${tr('salesTrend')} ($_period)'),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: BarChart(
                      labels: trend.map((e) => sOf(e['label'])).toList(),
                      values: trend.map((e) => dOf(e['sales'])).toList(),
                      height: 200,
                    ),
                  ),
                ),
                const SectionTitle('Profit & Loss'),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _plRow('Revenue', dOf(pl['revenue'])),
                      _plRow('COGS', -dOf(pl['cogs'])),
                      _plRow(
                        'Gross Profit',
                        dOf(pl['grossProfit']),
                        bold: true,
                      ),
                      _plRow(tr('expenses'), -dOf(pl['expenses'])),
                      const Divider(),
                      _plRow('Net Profit', dOf(pl['netProfit']), bold: true),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                const SectionTitle('Top Products'),
                if (top.isEmpty)
                  const EmptyView(message: 'No product sales yet.'),
                for (var i = 0; i < top.length; i++)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: accent.withValues(alpha: 0.12),
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Text(
                        sOf(
                          asMap(top[i]['product'])['name'],
                          sOf(top[i]['name'], 'Product'),
                        ),
                      ),
                      subtitle: Text(
                        'Qty ${qtyFmt(dOf(top[i]['qty'] ?? top[i]['quantity']))}',
                      ),
                      trailing: Text(
                        money(dOf(top[i]['revenue'] ?? top[i]['sales'])),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _plRow(String label, double value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.normal,
            ),
          ),
        ),
        Text(
          money(value),
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: value < 0 ? Colors.redAccent : ink,
          ),
        ),
      ],
    ),
  );
}

// ------------------------------- Insights ----------------------------------
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late Future<J> _future;
  @override
  void initState() {
    super.initState();
    _future = state.api.get('/insights').then((r) => asMap(unwrap(r)));
  }

  void _reload() => setState(
    () => _future = state.api.get('/insights').then((r) => asMap(unwrap(r))),
  );

  @override
  Widget build(BuildContext context) {
    return AsyncView<J>(
      future: _future,
      onRetry: _reload,
      builder: (data) {
        final forecast = asMap(data['forecast']);
        final growth = asMap(data['growth']);
        final restock = asList(data['restock']);
        final performance = asList(data['productPerformance']);
        final trends = asList(data['customerTrends']);
        final pct = dOf(growth['salesChangePct']);
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              margin: EdgeInsets.zero,
              color: const Color(0xFFEFF6FF),
              child: const ListTile(
                leading: Icon(Icons.info_outline, color: accent),
                title: Text(
                  'Rule-based analytics',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'These insights are computed from your sales & stock history with transparent rules — not AI predictions.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: StatCard(
                    label: 'Forecast: next 7 days sales',
                    value: money(dOf(forecast['next7DaysSales'])),
                    icon: Icons.online_prediction,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    label: 'Growth (${sOf(growth['period'], 'recent period')})',
                    value: '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}%',
                    icon: pct >= 0 ? Icons.trending_up : Icons.trending_down,
                    color: pct >= 0
                        ? Colors.green.shade700
                        : Colors.red.shade600,
                  ),
                ),
              ],
            ),
            if (sOf(forecast['basis']).isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  'Basis: ${sOf(forecast['basis'])}',
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
            const SectionTitle('Restock Suggestions'),
            if (restock.isEmpty)
              const EmptyView(message: 'Nothing needs restocking right now.'),
            for (final e in restock)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: const Icon(Icons.add_shopping_cart, color: accent),
                  title: Text(
                    sOf(asMap(e['product'])['name'], sOf(e['name'], 'Product')),
                  ),
                  subtitle: Text(
                    'In stock ${qtyFmt(dOf(e['quantity']))} • ${sOf(e['reason'])}',
                  ),
                  trailing: Chip(
                    label: Text('Order ${qtyFmt(dOf(e['suggestedQty']))}'),
                  ),
                ),
              ),
            const SectionTitle('Product Performance'),
            if (performance.isEmpty)
              const EmptyView(message: 'No performance data yet.'),
            for (final e in performance)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  title: Text(
                    sOf(asMap(e['product'])['name'], sOf(e['name'], 'Product')),
                  ),
                  subtitle: Text(
                    [
                      if (e['qty'] != null) 'Sold ${qtyFmt(dOf(e['qty']))}',
                      if (e['marginPct'] != null)
                        'Margin ${dOf(e['marginPct']).toStringAsFixed(1)}%',
                      if (sOf(e['trend']).isNotEmpty) sOf(e['trend']),
                    ].join(' • '),
                  ),
                  trailing: Text(
                    money(dOf(e['revenue'] ?? e['sales'])),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
              ),
            const SectionTitle('Customer Trends'),
            if (trends.isEmpty)
              const EmptyView(message: 'No customer trend data yet.'),
            for (final e in trends)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: const Icon(Icons.person_outline, color: accent),
                  title: Text(
                    sOf(
                      asMap(e['customer'])['name'],
                      sOf(e['name'], 'Customer'),
                    ),
                  ),
                  subtitle: Text(
                    [
                      if (e['orders'] != null)
                        '${dOf(e['orders']).round()} orders',
                      if (sOf(e['trend']).isNotEmpty) sOf(e['trend']),
                      if (e['lastOrderDays'] != null)
                        'Last order ${dOf(e['lastOrderDays']).round()}d ago',
                    ].join(' • '),
                  ),
                  trailing: Text(
                    money(dOf(e['totalSpent'] ?? e['revenue'])),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}

// ----------------------------- Online store --------------------------------
class OnlineStoreScreen extends StatefulWidget {
  const OnlineStoreScreen({super.key});
  @override
  State<OnlineStoreScreen> createState() => _OnlineStoreScreenState();
}

class _OnlineStoreScreenState extends State<OnlineStoreScreen> {
  late Future<List<J>> _orders;
  late final _slug = TextEditingController(
    text: sOf(asMap(state.business?['onlineStore'])['slug']),
  );
  late final _tagline = TextEditingController(
    text: sOf(asMap(state.business?['onlineStore'])['tagline']),
  );
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    _enabled = bOf(asMap(state.business?['onlineStore'])['enabled']);
    _orders = _load();
  }

  Future<List<J>> _load() =>
      state.api.get('/online-orders').then((r) => asList(unwrap(r)));

  void _reload() => setState(() => _orders = _load());

  String get _storeLink {
    final slug = _slug.text.trim();
    if (kIsWeb) return '${Uri.base.origin}/store/$slug';
    return '${apiBaseUrl().replaceAll('/api/v1', '')}/store/$slug';
  }

  Future<void> _saveSettings() async {
    try {
      final res = await state.api.patch('/businesses/${state.api.businessId}', {
        'onlineStore': {
          'enabled': _enabled,
          'slug': _slug.text.trim().toLowerCase(),
          'tagline': _tagline.text.trim(),
        },
      });
      final b = asMap(unwrap(res));
      if (b.isNotEmpty) await state.selectBusiness(b, state.role);
      if (mounted) snack(context, 'Online store settings saved.');
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _setStatus(J order, String status) async {
    try {
      await state.api.patch('/online-orders/${idOf(order)}', {
        'status': status,
      });
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Enable online store',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Customers can browse products and place COD orders.',
                  ),
                  value: _enabled,
                  activeThumbColor: accent,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
                textField(_slug, 'Store slug (e.g. ak-traders)'),
                textField(_tagline, 'Tagline'),
                FilledButton.icon(
                  onPressed: _saveSettings,
                  icon: const Icon(Icons.save),
                  label: Text(tr('save')),
                ),
                if (_slug.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SelectableText(
                    _storeLink,
                    style: const TextStyle(color: accent),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () =>
                            copyText(context, _storeLink, 'Store link'),
                        icon: const Icon(Icons.link),
                        label: const Text('Copy Store Link'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => copyText(
                          context,
                          'https://wa.me/?text=${Uri.encodeComponent('Order online from ${sOf(state.business?['name'], 'AK Traders')}: $_storeLink')}',
                          'WhatsApp share link',
                        ),
                        icon: const Icon(Icons.chat),
                        label: const Text('WhatsApp Share'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SectionTitle('Online Orders'),
        AsyncView<List<J>>(
          future: _orders,
          onRetry: _reload,
          isEmpty: (d) => d.isEmpty,
          emptyMessage: 'No online orders yet.',
          builder: (orders) => Column(
            children: [
              for (final o in orders)
                Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    leading: const Icon(Icons.storefront, color: accent),
                    title: Text(
                      sOf(o['customerName'], 'Customer'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${sOf(o['phone'])} • ${dateFmt(o['createdAt'])} • ${asList(o['items']).length} item(s)\n${sOf(o['address'])}',
                    ),
                    isThreeLine: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              money(dOf(o['total'])),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Chip(
                              label: Text(sOf(o['status'], 'pending')),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        PopupMenuButton<String>(
                          onSelected: (v) => _setStatus(o, v),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'confirmed',
                              child: Text('Confirm'),
                            ),
                            PopupMenuItem(
                              value: 'delivered',
                              child: Text('Delivered'),
                            ),
                            PopupMenuItem(
                              value: 'cancelled',
                              child: Text('Cancel'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// -------------------------------- Staff ------------------------------------
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  late Future<List<J>> _future;
  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<J>> _load() => state.api
      .get('/businesses/${state.api.businessId}/members', tenant: false)
      .then((r) => asList(unwrap(r)));

  void _reload() => setState(() => _future = _load());

  Future<void> _invite() async {
    final email = TextEditingController();
    var role = 'cashier';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          title: const Text('Invite Member'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              textField(
                email,
                tr('email'),
                keyboard: TextInputType.emailAddress,
              ),
              DropdownButtonFormField<String>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: const ['admin', 'manager', 'cashier']
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) => setS(() => role = v ?? 'cashier'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Invite'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || email.text.trim().isEmpty) return;
    try {
      await state.api.post('/businesses/${state.api.businessId}/members', {
        'email': email.text.trim(),
        'role': role,
      }, tenant: false);
      if (mounted) snack(context, 'Member invited.');
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _changeRole(J member) async {
    var role = sOf(member['role'], 'cashier');
    final userId = idOf(
      asMap(member['user']).isEmpty ? member : asMap(member['user']),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          title: const Text('Change Role'),
          content: DropdownButtonFormField<String>(
            initialValue: role,
            decoration: const InputDecoration(labelText: 'Role'),
            items: const [
              'admin',
              'manager',
              'cashier',
            ].map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
            onChanged: (v) => setS(() => role = v ?? role),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('save')),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await state.api.patch(
        '/businesses/${state.api.businessId}/members/$userId',
        {'role': role},
        tenant: false,
      );
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _remove(J member) async {
    final userId = idOf(
      asMap(member['user']).isEmpty ? member : asMap(member['user']),
    );
    if (!await confirmDialog(
      context,
      'Remove member?',
      'Remove this member from the business?',
    )) {
      return;
    }
    try {
      await state.api.delete(
        '/businesses/${state.api.businessId}/members/$userId',
        tenant: false,
      );
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AsyncView<List<J>>(
        future: _future,
        onRetry: _reload,
        isEmpty: (d) => d.isEmpty,
        emptyMessage: 'No members yet.',
        builder: (members) => ListView.builder(
          padding: const EdgeInsets.only(bottom: 90),
          itemCount: members.length,
          itemBuilder: (_, i) {
            final m = members[i];
            final u = asMap(m['user']);
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: accent.withValues(alpha: 0.12),
                  child: const Icon(Icons.person, color: accent),
                ),
                title: Text(
                  sOf(u['name'], sOf(m['name'], 'Member')),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(sOf(u['email'], sOf(m['email']))),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Chip(
                      label: Text(sOf(m['role'])),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (state.isAdmin)
                      PopupMenuButton<String>(
                        onSelected: (v) =>
                            v == 'role' ? _changeRole(m) : _remove(m),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'role',
                            child: Text('Change role'),
                          ),
                          PopupMenuItem(value: 'remove', child: Text('Remove')),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      floatingActionButton: state.isAdmin
          ? FloatingActionButton.extended(
              onPressed: _invite,
              backgroundColor: accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add),
              label: const Text('Invite'),
            )
          : null,
    );
  }
}

// ---------------------------- Notifications --------------------------------
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<J>> _future;
  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<J>> _load() =>
      state.api.get('/notifications').then((r) => asList(unwrap(r)));

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<J>>(
      future: _future,
      onRetry: _reload,
      isEmpty: (d) => d.isEmpty,
      emptyMessage:
          'No notifications. Low-stock and due reminders appear here.',
      builder: (items) => ListView.builder(
        itemCount: items.length,
        itemBuilder: (_, i) {
          final n = items[i];
          final read = bOf(n['read'] ?? n['isRead']);
          final type = sOf(n['type']);
          return Card(
            child: ListTile(
              leading: Icon(
                type.contains('stock')
                    ? Icons.warning_amber
                    : type.contains('due')
                    ? Icons.payments_outlined
                    : Icons.notifications_outlined,
                color: read ? Colors.grey : accent,
              ),
              title: Text(
                sOf(n['title'], 'Notification'),
                style: TextStyle(
                  fontWeight: read ? FontWeight.normal : FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '${sOf(n['message'], sOf(n['body']))}\n${dateFmt(n['createdAt'])}',
              ),
              isThreeLine: true,
              trailing: read
                  ? null
                  : TextButton(
                      onPressed: () async {
                        try {
                          await state.api.patch(
                            '/notifications/${idOf(n)}/read',
                            {},
                          );
                          _reload();
                        } catch (e) {
                          if (context.mounted) {
                            snack(context, '$e', error: true);
                          }
                        }
                      },
                      child: const Text('Mark read'),
                    ),
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------- Settings ----------------------------------
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _name = TextEditingController(text: sOf(state.business?['name']));
  late final _invoicePrefix = TextEditingController(
    text: sOf(state.business?['invoicePrefix']),
  );
  late final _taxPct = TextEditingController(
    text: '${dOf(state.business?['taxRateBps']) / 100}',
  );
  String _currency = 'PKR';
  late Future<J> _future;

  @override
  void initState() {
    super.initState();
    _currency = sOf(state.business?['currency'], 'PKR');
    _future = _load();
  }

  Future<J> _load() async {
    final r = await Future.wait([
      state.api.get('/stores'),
      state.api.get('/warehouses'),
    ]);
    return {'stores': asList(unwrap(r[0])), 'warehouses': asList(unwrap(r[1]))};
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _saveBusiness() async {
    try {
      final res = await state.api.patch('/businesses/${state.api.businessId}', {
        'name': _name.text.trim(),
        'currency': _currency,
        'language': state.language,
        'taxRateBps': ((double.tryParse(_taxPct.text) ?? 0) * 100).round(),
        'invoicePrefix': _invoicePrefix.text.trim(),
      });
      final b = asMap(unwrap(res));
      if (b.isNotEmpty) await state.selectBusiness(b, state.role);
      if (mounted) snack(context, 'Settings saved.');
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _editLocation(bool store, [J? loc]) async {
    final name = TextEditingController(text: sOf(loc?['name']));
    final address = TextEditingController(text: sOf(loc?['address']));
    final phone = TextEditingController(text: sOf(loc?['phone']));
    var isDefault = bOf(loc?['isDefault']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          title: Text(
            '${loc == null ? 'Add' : 'Edit'} ${store ? 'Store' : 'Warehouse'}',
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  textField(name, tr('name'), validator: requiredV),
                  textField(address, 'Address', maxLines: 2),
                  if (store) textField(phone, 'Phone'),
                  if (store)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Default store'),
                      value: isDefault,
                      activeThumbColor: accent,
                      onChanged: (v) => setS(() => isDefault = v),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('save')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final body = {
      'name': name.text.trim(),
      'address': address.text.trim(),
      if (store) 'phone': phone.text.trim(),
      if (store) 'isDefault': isDefault,
    };
    final base = store ? '/stores' : '/warehouses';
    try {
      if (loc == null) {
        await state.api.post(base, body);
      } else {
        await state.api.patch('$base/${idOf(loc)}', body);
      }
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _deleteLocation(bool store, J loc) async {
    if (!await confirmDialog(
      context,
      'Delete?',
      'Delete "${sOf(loc['name'])}"?',
    )) {
      return;
    }
    try {
      await state.api.delete(
        '${store ? '/stores' : '/warehouses'}/${idOf(loc)}',
      );
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Widget _locationList(List<J> locs, bool store) {
    if (locs.isEmpty) {
      return EmptyView(message: 'No ${store ? 'stores' : 'warehouses'} yet.');
    }
    return Column(
      children: [
        for (final loc in locs)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              leading: Icon(
                store ? Icons.store_outlined : Icons.warehouse_outlined,
                color: accent,
              ),
              title: Text(
                sOf(loc['name']),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                [
                  if (sOf(loc['address']).isNotEmpty) sOf(loc['address']),
                  if (bOf(loc['isDefault'])) 'Default',
                ].join(' • '),
              ),
              trailing: PopupMenuButton<String>(
                onSelected: (v) => v == 'edit'
                    ? _editLocation(store, loc)
                    : _deleteLocation(store, loc),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(tr('edit'))),
                  PopupMenuItem(value: 'delete', child: Text(tr('delete'))),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Business Profile',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                textField(_name, 'Business name'),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _currency,
                        decoration: const InputDecoration(
                          labelText: 'Currency',
                        ),
                        items:
                            const [
                                  'PKR',
                                  'USD',
                                  'AED',
                                  'SAR',
                                  'INR',
                                  'GBP',
                                  'EUR',
                                ]
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) =>
                            setState(() => _currency = v ?? 'PKR'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: textField(
                        _taxPct,
                        'Default tax %',
                        keyboard: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),
                  ],
                ),
                textField(_invoicePrefix, 'Invoice prefix (e.g. AK-)'),
                FilledButton.icon(
                  onPressed: _saveBusiness,
                  icon: const Icon(Icons.save),
                  label: Text(tr('save')),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('language'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'en', label: Text('English')),
                    ButtonSegment(value: 'ur', label: Text('اردو (RTL)')),
                  ],
                  selected: {state.language},
                  onSelectionChanged: (s) => state.setLanguage(s.first),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${tr('pendingSync')}: ${state.pendingSync}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final n = await state.syncOfflineSales();
                        if (context.mounted) {
                          snack(context, 'Synced $n offline sale(s)');
                        }
                        setState(() {});
                      },
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: Text(tr('syncNow')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'API: ${apiBaseUrl()}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        AsyncView<J>(
          future: _future,
          onRetry: _reload,
          builder: (data) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(
                'Stores',
                action: TextButton.icon(
                  onPressed: () => _editLocation(true),
                  icon: const Icon(Icons.add),
                  label: Text(tr('add')),
                ),
              ),
              _locationList(asList(data['stores']), true),
              SectionTitle(
                'Warehouses',
                action: TextButton.icon(
                  onPressed: () => _editLocation(false),
                  icon: const Icon(Icons.add),
                  label: Text(tr('add')),
                ),
              ),
              _locationList(asList(data['warehouses']), false),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// ------------------------- Sales history / returns -------------------------
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});
  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  late Future<List<J>> _future;
  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<J>> _load() =>
      state.api.get('/sales').then((r) => asList(unwrap(r)));

  void _reload() => setState(() => _future = _load());

  Future<void> _return(J sale) async {
    final items = asList(sale['items']);
    if (items.isEmpty) {
      snack(context, 'No items on this sale.', error: true);
      return;
    }
    final qtys = <String, TextEditingController>{
      for (final it in items)
        sOf(it['productId'] ?? idOf(asMap(it['product']))):
            TextEditingController(),
    };
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Sales Return'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final it in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller:
                          qtys[sOf(
                            it['productId'] ?? idOf(asMap(it['product'])),
                          )],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText:
                            '${sOf(asMap(it['product'])['name'], sOf(it['name'], 'Item'))} — return qty (sold ${qtyFmt(dOf(it['qty']))})',
                      ),
                    ),
                  ),
                textField(reason, 'Reason'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Return'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final ret = [
      for (final e in qtys.entries)
        if ((double.tryParse(e.value.text) ?? 0) > 0)
          {'productId': e.key, 'qty': double.parse(e.value.text)},
    ];
    if (ret.isEmpty) return;
    try {
      await state.api.post('/sales/${idOf(sale)}/return', {
        'items': ret,
        'reason': reason.text.trim(),
      });
      if (mounted) snack(context, 'Return recorded — stock restored.');
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sales History')),
      body: AsyncView<List<J>>(
        future: _future,
        onRetry: _reload,
        isEmpty: (d) => d.isEmpty,
        emptyMessage: 'No sales yet.',
        builder: (sales) => ListView.builder(
          itemCount: sales.length,
          itemBuilder: (_, i) {
            final s = sales[i];
            return Card(
              child: ListTile(
                leading: const Icon(Icons.receipt_long_outlined, color: accent),
                title: Text(
                  sOf(s['invoiceNo'], 'Sale ${dateFmt(s['createdAt'])}'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${dateFmt(s['createdAt'])} • ${sOf(asMap(s['customer'])['name'], 'Walk-in')} • ${asList(s['items']).length} item(s)',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      money(dOf(s['total'])),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (_) => _return(s),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'return',
                          child: Text('Return items'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
