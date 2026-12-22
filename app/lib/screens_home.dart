import 'package:flutter/material.dart';

import 'core.dart';

// ------------------------------- Auth --------------------------------------
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _signup = false;
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final res = _signup
          ? await state.api.post(
              '/auth/register',
              {
                'name': _name.text.trim(),
                'email': _email.text.trim(),
                'password': _password.text,
              },
              tenant: false,
              auth: false,
            )
          : await state.api.post(
              '/auth/login',
              {'email': _email.text.trim(), 'password': _password.text},
              tenant: false,
              auth: false,
            );
      await state.setAuth(res);
      await state.loadBusinesses();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [navy, navy2, accent],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Form(
                      key: _form,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(child: AkLogo(size: 72)),
                          const SizedBox(height: 16),
                          Text(
                            tr('welcome'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'POS, inventory, dues & online store — all unlocked.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 24),
                          if (_signup)
                            textField(
                              _name,
                              tr('name'),
                              icon: Icons.person_outline,
                              validator: requiredV,
                            ),
                          textField(
                            _email,
                            tr('email'),
                            icon: Icons.email_outlined,
                            keyboard: TextInputType.emailAddress,
                            validator: (v) => (v == null || !v.contains('@'))
                                ? 'Enter a valid email'
                                : null,
                          ),
                          PasswordField(
                            controller: _password,
                            label: tr('password'),
                            autofillHints: const [AutofillHints.password],
                            validator: (v) => (v == null || v.length < 6)
                                ? 'At least 6 characters'
                                : null,
                          ),
                          if (_signup) ...[
                            const SizedBox(height: 12),
                            PasswordField(
                              controller: _confirm,
                              label: tr('confirmPassword'),
                              validator: (v) => v != _password.text
                                  ? 'Passwords do not match'
                                  : null,
                            ),
                          ],
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(_signup ? tr('signup') : tr('login')),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () => setState(() => _signup = !_signup),
                            child: Text(
                              _signup
                                  ? 'Already have an account? ${tr('login')}'
                                  : 'New here? ${tr('signup')}',
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              ChoiceChip(
                                label: const Text('English'),
                                selected: state.language == 'en',
                                onSelected: (_) => state.setLanguage('en'),
                              ),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: const Text('اردو'),
                                selected: state.language == 'ur',
                                onSelected: (_) => state.setLanguage('ur'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// -------------------------- Business picker --------------------------------
class BusinessPickerScreen extends StatefulWidget {
  const BusinessPickerScreen({super.key});
  @override
  State<BusinessPickerScreen> createState() => _BusinessPickerScreenState();
}

class _BusinessPickerScreenState extends State<BusinessPickerScreen> {
  late Future<void> _future;
  @override
  void initState() {
    super.initState();
    _future = state.loadBusinesses();
  }

  Future<void> _create() async {
    final name = TextEditingController();
    var currency = 'PKR';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          title: const Text('Create Business'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              textField(name, 'Business name', validator: requiredV),
              DropdownButtonFormField<String>(
                initialValue: currency,
                decoration: const InputDecoration(labelText: 'Currency'),
                items: const ['PKR', 'USD', 'AED', 'SAR', 'INR', 'GBP', 'EUR']
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setS(() => currency = v ?? 'PKR'),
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
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      final res = await state.api.post('/businesses', {
        'name': name.text.trim(),
        'currency': currency,
        'language': state.language,
      }, tenant: false);
      final b = asMap(unwrap(res));
      await state.loadBusinesses();
      await state.selectBusiness(b, 'admin');
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Business'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: tr('logout'),
            onPressed: () async {
              try {
                await state.api.post('/auth/logout', {
                  'refreshToken': state.api.refreshToken,
                }, tenant: false);
              } catch (_) {}
              await state.clearSession();
            },
          ),
        ],
      ),
      body: AsyncView<void>(
        future: _future,
        onRetry: () => setState(() => _future = state.loadBusinesses()),
        builder: (_) => ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            if (state.businesses.isEmpty) {
              return EmptyView(
                message:
                    'No business yet.\nCreate your first business to get started.',
              );
            }
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final e in state.businesses)
                  Card(
                    child: ListTile(
                      leading: const AkLogo(size: 44),
                      title: Text(
                        sOf(asMap(e['business'])['name'], 'Business'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${sOf(asMap(e['business'])['currency'], 'PKR')} • ${sOf(e['role'])}',
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: () => state.selectBusiness(
                        asMap(e['business']),
                        sOf(e['role']),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        backgroundColor: accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_business),
        label: const Text('New Business'),
      ),
    );
  }
}

// ------------------------------ Dashboard ----------------------------------
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.go});
  final void Function(int index) go;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<J> _future;
  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<J> _load() async {
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final results = await Future.wait([
      state.api.get('/reports/summary?from=$today&to=$today'),
      state.api.get('/reports/summary'),
      state.api.get('/reports/sales-trend?period=daily'),
      state.api.get('/inventory/low-stock'),
    ]);
    return {
      'today': asMap(unwrap(results[0])),
      'all': asMap(unwrap(results[1])),
      'trend': asList(unwrap(results[2])),
      'low': asList(unwrap(results[3])),
    };
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return AsyncView<J>(
      future: _future,
      onRetry: _reload,
      builder: (d) {
        final today = asMap(d['today']);
        final all = asMap(d['all']);
        final trend = asList(d['trend']);
        final low = asList(d['low']);
        final last7 = trend.length > 7
            ? trend.sublist(trend.length - 7)
            : trend;
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              margin: EdgeInsets.zero,
              color: navy,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    const AkLogo(size: 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sOf(state.business?['name'], 'AK Traders'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${sOf(state.user?['name'])} • ${state.role}',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    if (state.pendingSync > 0)
                      ActionChip(
                        avatar: const Icon(Icons.cloud_upload, size: 16),
                        label: Text('${state.pendingSync} pending'),
                        onPressed: () async {
                          final n = await state.syncOfflineSales();
                          if (context.mounted) {
                            snack(context, 'Synced $n offline sale(s)');
                          }
                          _reload();
                        },
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: MediaQuery.sizeOf(context).width > 900 ? 4 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.45,
              children: [
                StatCard(
                  label: tr('todaySales'),
                  value: money(dOf(today['sales'])),
                  icon: Icons.point_of_sale,
                  color: accent,
                  onTap: () => widget.go(1),
                ),
                StatCard(
                  label: tr('receivable'),
                  value: money(dOf(all['duesReceivable'])),
                  icon: Icons.call_received,
                  color: Colors.green.shade700,
                  onTap: () => widget.go(5),
                ),
                StatCard(
                  label: tr('payable'),
                  value: money(dOf(all['duesPayable'])),
                  icon: Icons.call_made,
                  color: Colors.orange.shade800,
                  onTap: () => widget.go(5),
                ),
                StatCard(
                  label: tr('stockValue'),
                  value: money(dOf(all['stockValue'])),
                  icon: Icons.inventory_2,
                  color: navy2,
                  onTap: () => widget.go(3),
                ),
                StatCard(
                  label: tr('lowStock'),
                  value: '${low.length} items',
                  icon: Icons.warning_amber,
                  color: Colors.red.shade600,
                  onTap: () => widget.go(3),
                ),
                StatCard(
                  label: 'Net Profit',
                  value: money(dOf(all['netProfit'])),
                  icon: Icons.trending_up,
                  color: Colors.teal.shade700,
                  onTap: () => widget.go(7),
                ),
              ],
            ),
            SectionTitle(tr('salesTrend')),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: BarChart(
                  labels: last7.map((e) => sOf(e['label'])).toList(),
                  values: last7.map((e) => dOf(e['sales'])).toList(),
                ),
              ),
            ),
            SectionTitle(tr('quickActions')),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _quick(Icons.point_of_sale, 'New Sale', () => widget.go(1)),
                _quick(Icons.add_box, 'Add Product', () => widget.go(2)),
                _quick(Icons.shopping_cart, 'Purchase', () => widget.go(4)),
                _quick(Icons.people, tr('parties'), () => widget.go(5)),
                _quick(Icons.receipt_long, tr('expenses'), () => widget.go(6)),
                _quick(Icons.storefront, tr('onlineStore'), () => widget.go(9)),
              ],
            ),
            if (low.isNotEmpty) ...[
              SectionTitle(
                tr('lowStock'),
                action: TextButton(
                  onPressed: () => widget.go(3),
                  child: const Text('View all'),
                ),
              ),
              for (final e in low.take(5))
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.warning_amber,
                      color: Colors.redAccent,
                    ),
                    title: Text(sOf(asMap(e['product'])['name'], 'Product')),
                    subtitle: Text(
                      'Qty ${qtyFmt(dOf(e['quantity']), weight: bOf(asMap(e['product'])['sellByWeight']))} • threshold ${qtyFmt(dOf(e['threshold']))}',
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Widget _quick(IconData icon, String label, VoidCallback onTap) => ActionChip(
    avatar: Icon(icon, size: 18, color: accent),
    label: Text(label),
    onPressed: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
  );
}
