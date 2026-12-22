import 'package:flutter/material.dart';

import 'core.dart';

// ------------------------------ Purchases ----------------------------------
class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});
  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);
  late Future<J> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<J> _load() async {
    final r = await Future.wait([
      state.api.get('/purchases'),
      state.api.get('/purchase-orders'),
    ]);
    return {'purchases': asList(unwrap(r[0])), 'orders': asList(unwrap(r[1]))};
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _createPurchase() async {
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PurchaseFormScreen()),
    );
    if (done == true) _reload();
  }

  Future<void> _createOrder() async {
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const PurchaseFormScreen(isOrder: true),
      ),
    );
    if (done == true) _reload();
  }

  Future<void> _receive(J po) async {
    try {
      final stores = asList(unwrap(await state.api.get('/stores')));
      if (stores.isEmpty) {
        if (mounted) snack(context, 'Create a store first.', error: true);
        return;
      }
      String? storeId = idOf(
        stores.where((s) => bOf(s['isDefault'])).firstOrNull ?? stores.first,
      );
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => StatefulBuilder(
          builder: (context, setS) => AlertDialog(
            title: const Text('Receive Purchase Order'),
            content: DropdownButtonFormField<String>(
              initialValue: storeId,
              decoration: const InputDecoration(
                labelText: 'Receive into store',
              ),
              items: stores
                  .map(
                    (s) => DropdownMenuItem(
                      value: idOf(s),
                      child: Text(sOf(s['name'])),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setS(() => storeId = v),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Receive'),
              ),
            ],
          ),
        ),
      );
      if (ok != true) return;
      await state.api.post('/purchase-orders/${idOf(po)}/receive', {
        'storeId': storeId,
      });
      if (mounted) snack(context, 'Order received — stock updated.');
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _purchaseReturn(J purchase) async {
    final items = asList(purchase['items']);
    if (items.isEmpty) {
      snack(context, 'No items on this purchase.', error: true);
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
        title: const Text('Purchase Return'),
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
                            '${sOf(asMap(it['product'])['name'], sOf(it['name'], 'Item'))} — return qty (bought ${qtyFmt(dOf(it['qty']))})',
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
    final retItems = [
      for (final e in qtys.entries)
        if ((double.tryParse(e.value.text) ?? 0) > 0)
          {'productId': e.key, 'qty': double.parse(e.value.text)},
    ];
    if (retItems.isEmpty) return;
    try {
      await state.api.post('/purchases/${idOf(purchase)}/return', {
        'items': retItems,
        'reason': reason.text.trim(),
      });
      if (mounted) snack(context, 'Return recorded.');
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<J>(
      future: _future,
      onRetry: _reload,
      builder: (data) {
        final purchases = asList(data['purchases']);
        final orders = asList(data['orders']);
        return Scaffold(
          body: Column(
            children: [
              Material(
                color: Colors.white,
                child: TabBar(
                  controller: _tabs,
                  labelColor: accent,
                  tabs: [
                    Tab(text: 'Purchases (${purchases.length})'),
                    Tab(text: 'Purchase Orders (${orders.length})'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    purchases.isEmpty
                        ? const EmptyView(message: 'No purchases yet.')
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 90),
                            itemCount: purchases.length,
                            itemBuilder: (_, i) {
                              final p = purchases[i];
                              return Card(
                                child: ListTile(
                                  leading: const Icon(
                                    Icons.shopping_cart_outlined,
                                    color: accent,
                                  ),
                                  title: Text(
                                    sOf(
                                      asMap(p['supplier'])['name'],
                                      sOf(p['supplierName'], 'Purchase'),
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${dateFmt(p['createdAt'] ?? p['date'])} • ${asList(p['items']).length} item(s)',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        money(dOf(p['total'])),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: accent,
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        onSelected: (_) => _purchaseReturn(p),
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
                    orders.isEmpty
                        ? const EmptyView(message: 'No purchase orders yet.')
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 90),
                            itemCount: orders.length,
                            itemBuilder: (_, i) {
                              final po = orders[i];
                              final status = sOf(po['status'], 'draft');
                              return Card(
                                child: ListTile(
                                  leading: const Icon(
                                    Icons.assignment_outlined,
                                    color: accent,
                                  ),
                                  title: Text(
                                    sOf(
                                      asMap(po['supplier'])['name'],
                                      'Purchase Order',
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Expected ${dateFmt(po['expectedDate'])} • ${asList(po['items']).length} item(s)',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Chip(
                                        label: Text(status),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      if (status != 'received' &&
                                          status != 'cancelled')
                                        IconButton(
                                          icon: const Icon(
                                            Icons.download_done,
                                            color: accent,
                                          ),
                                          tooltip: 'Receive',
                                          onPressed: () => _receive(po),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ],
                ),
              ),
            ],
          ),
          floatingActionButton: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FloatingActionButton.extended(
                heroTag: 'po',
                onPressed: _createOrder,
                backgroundColor: navy2,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.assignment_add),
                label: const Text('New PO'),
              ),
              const SizedBox(height: 10),
              FloatingActionButton.extended(
                heroTag: 'purchase',
                onPressed: _createPurchase,
                backgroundColor: accent,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_shopping_cart),
                label: const Text('New Purchase'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PurchaseLine {
  String? productId;
  final qty = TextEditingController();
  final cost = TextEditingController();
}

class PurchaseFormScreen extends StatefulWidget {
  const PurchaseFormScreen({super.key, this.isOrder = false});
  final bool isOrder;
  @override
  State<PurchaseFormScreen> createState() => _PurchaseFormScreenState();
}

class _PurchaseFormScreenState extends State<PurchaseFormScreen> {
  late Future<J> _future;
  String? _supplierId;
  String? _storeId;
  String? _warehouseId;
  bool _intoWarehouse = false;
  String _status = 'draft';
  final _expected = TextEditingController();
  final _paid = TextEditingController();
  final _note = TextEditingController();
  final List<_PurchaseLine> _lines = [_PurchaseLine()];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<J> _load() async {
    final r = await Future.wait([
      state.api.get('/suppliers'),
      state.api.get('/products'),
      state.api.get('/stores'),
      state.api.get('/warehouses'),
    ]);
    return {
      'suppliers': asList(unwrap(r[0])),
      'products': asList(unwrap(r[1])),
      'stores': asList(unwrap(r[2])),
      'warehouses': asList(unwrap(r[3])),
    };
  }

  double get _total => _lines.fold(
    0,
    (a, l) =>
        a +
        (double.tryParse(l.qty.text) ?? 0) *
            (double.tryParse(l.cost.text) ?? 0),
  );

  Future<void> _save(J data) async {
    final items = [
      for (final l in _lines)
        if (l.productId != null && (double.tryParse(l.qty.text) ?? 0) > 0)
          {
            'productId': l.productId,
            'qty': double.parse(l.qty.text),
            'costPrice': double.tryParse(l.cost.text) ?? 0,
          },
    ];
    if (_supplierId == null || items.isEmpty) {
      snack(context, 'Pick a supplier and at least one item.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (widget.isOrder) {
        await state.api.post('/purchase-orders', {
          'supplierId': _supplierId,
          'items': items,
          'status': _status,
          if (_expected.text.trim().isNotEmpty)
            'expectedDate': _expected.text.trim(),
        });
      } else {
        final paid = double.tryParse(_paid.text) ?? 0;
        await state.api.post('/purchases', {
          'supplierId': _supplierId,
          if (_intoWarehouse && _warehouseId != null)
            'warehouseId': _warehouseId
          else if (_storeId != null)
            'storeId': _storeId,
          'items': items,
          'payments': paid > 0
              ? [
                  {'method': 'cash', 'amount': paid},
                ]
              : <J>[],
          'note': _note.text.trim(),
        });
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isOrder ? 'New Purchase Order' : 'New Purchase'),
      ),
      body: AsyncView<J>(
        future: _future,
        onRetry: () => setState(() => _future = _load()),
        builder: (data) {
          final suppliers = asList(data['suppliers']);
          final products = asList(data['products']);
          final stores = asList(data['stores']);
          final warehouses = asList(data['warehouses']);
          _storeId ??= stores.isEmpty
              ? null
              : idOf(
                  stores.where((s) => bOf(s['isDefault'])).firstOrNull ??
                      stores.first,
                );
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DropdownButtonFormField<String>(
                initialValue: _supplierId,
                decoration: const InputDecoration(labelText: 'Supplier'),
                items: suppliers
                    .map(
                      (s) => DropdownMenuItem(
                        value: idOf(s),
                        child: Text(sOf(s['name'])),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _supplierId = v),
              ),
              const SizedBox(height: 12),
              if (!widget.isOrder) ...[
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Into Store')),
                    ButtonSegment(value: true, label: Text('Into Warehouse')),
                  ],
                  selected: {_intoWarehouse},
                  onSelectionChanged: (s) =>
                      setState(() => _intoWarehouse = s.first),
                ),
                const SizedBox(height: 12),
                if (_intoWarehouse)
                  DropdownButtonFormField<String>(
                    initialValue: _warehouseId,
                    decoration: const InputDecoration(labelText: 'Warehouse'),
                    items: warehouses
                        .map(
                          (w) => DropdownMenuItem(
                            value: idOf(w),
                            child: Text(sOf(w['name'])),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _warehouseId = v),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: _storeId,
                    decoration: const InputDecoration(labelText: 'Store'),
                    items: stores
                        .map(
                          (s) => DropdownMenuItem(
                            value: idOf(s),
                            child: Text(sOf(s['name'])),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _storeId = v),
                  ),
                const SizedBox(height: 12),
              ] else ...[
                DropdownButtonFormField<String>(
                  initialValue: _status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const ['draft', 'sent', 'cancelled']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setState(() => _status = v ?? 'draft'),
                ),
                const SizedBox(height: 12),
                textField(_expected, 'Expected date (YYYY-MM-DD)'),
              ],
              SectionTitle(
                'Items (KG decimal qty for weight products)',
                action: TextButton.icon(
                  onPressed: () => setState(() => _lines.add(_PurchaseLine())),
                  icon: const Icon(Icons.add),
                  label: const Text('Add item'),
                ),
              ),
              for (var i = 0; i < _lines.length; i++)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _lines[i].productId,
                                decoration: const InputDecoration(
                                  labelText: 'Product',
                                ),
                                items: products
                                    .map(
                                      (p) => DropdownMenuItem(
                                        value: idOf(p),
                                        child: Text(
                                          '${sOf(p['name'])}${bOf(p['sellByWeight']) ? ' (KG)' : ''}',
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) => setState(() {
                                  _lines[i].productId = v;
                                  final p = products
                                      .where((e) => idOf(e) == v)
                                      .firstOrNull;
                                  if (p != null &&
                                      _lines[i].cost.text.isEmpty) {
                                    _lines[i].cost.text =
                                        '${dOf(p['costPrice'])}';
                                  }
                                }),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.redAccent,
                              ),
                              onPressed: _lines.length == 1
                                  ? null
                                  : () => setState(() => _lines.removeAt(i)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _lines[i].qty,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Qty (kg / units)',
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _lines[i].cost,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Cost price (per kg/unit)',
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              if (!widget.isOrder) ...[
                textField(
                  _paid,
                  'Paid now (cash) — rest stays payable',
                  keyboard: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
                textField(_note, 'Note'),
              ],
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    money(_total),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : () => _save(data),
                child: Text(_busy ? 'Saving…' : tr('save')),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ------------------------------- Parties -----------------------------------
class PartiesScreen extends StatefulWidget {
  const PartiesScreen({super.key});
  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this);
  late Future<J> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<J> _load() async {
    final r = await Future.wait([
      state.api.get('/customers'),
      state.api.get('/suppliers'),
      state.api.get('/dues'),
    ]);
    return {
      'customers': asList(unwrap(r[0])),
      'suppliers': asList(unwrap(r[1])),
      'dues': asMap(unwrap(r[2])),
    };
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _editParty(bool customer, [J? party]) async {
    final name = TextEditingController(text: sOf(party?['name']));
    final phone = TextEditingController(text: sOf(party?['phone']));
    final email = TextEditingController(text: sOf(party?['email']));
    final address = TextEditingController(text: sOf(party?['address']));
    final opening = TextEditingController(
      text: party == null ? '' : '${dOf(party['openingBalance'])}',
    );
    final credit = TextEditingController(
      text: party == null ? '' : '${dOf(party['creditLimit'])}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          '${party == null ? 'Add' : 'Edit'} ${customer ? 'Customer' : 'Supplier'}',
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                textField(name, tr('name'), validator: requiredV),
                textField(
                  phone,
                  'Phone (WhatsApp)',
                  keyboard: TextInputType.phone,
                ),
                textField(
                  email,
                  tr('email'),
                  keyboard: TextInputType.emailAddress,
                ),
                textField(address, 'Address', maxLines: 2),
                textField(
                  opening,
                  'Opening balance',
                  keyboard: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
                if (customer)
                  textField(
                    credit,
                    'Credit limit',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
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
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final body = {
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'email': email.text.trim(),
      'address': address.text.trim(),
      'openingBalance': double.tryParse(opening.text) ?? 0,
      if (customer) 'creditLimit': double.tryParse(credit.text) ?? 0,
    };
    final base = customer ? '/customers' : '/suppliers';
    try {
      if (party == null) {
        await state.api.post(base, body);
      } else {
        await state.api.patch('$base/${idOf(party)}', body);
      }
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _deleteParty(bool customer, J party) async {
    if (!await confirmDialog(
      context,
      'Delete?',
      'Delete "${sOf(party['name'])}"?',
    )) {
      return;
    }
    try {
      await state.api.delete(
        '${customer ? '/customers' : '/suppliers'}/${idOf(party)}',
      );
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Widget _partyList(List<J> parties, bool customer) {
    if (parties.isEmpty) {
      return EmptyView(
        message: 'No ${customer ? 'customers' : 'suppliers'} yet.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: parties.length,
      itemBuilder: (_, i) {
        final p = parties[i];
        final balance = dOf(p['balance'] ?? p['openingBalance']);
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: accent.withValues(alpha: 0.12),
              child: Icon(
                customer ? Icons.person : Icons.local_shipping,
                color: accent,
              ),
            ),
            title: Text(
              sOf(p['name']),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              [
                if (sOf(p['phone']).isNotEmpty) sOf(p['phone']),
                if (balance != 0) 'Balance ${money(balance)}',
              ].join(' • '),
            ),
            trailing: PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'ledger') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          LedgerScreen(party: p, customer: customer),
                    ),
                  );
                } else if (v == 'edit') {
                  _editParty(customer, p);
                } else {
                  _deleteParty(customer, p);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'ledger', child: Text('Ledger')),
                PopupMenuItem(value: 'edit', child: Text(tr('edit'))),
                PopupMenuItem(value: 'delete', child: Text(tr('delete'))),
              ],
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => LedgerScreen(party: p, customer: customer),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<J>(
      future: _future,
      onRetry: _reload,
      builder: (data) {
        final dues = asMap(data['dues']);
        final receivables = asList(dues['receivables']);
        final payables = asList(dues['payables']);
        final totals = asMap(dues['totals']);
        return Scaffold(
          body: Column(
            children: [
              Material(
                color: Colors.white,
                child: TabBar(
                  controller: _tabs,
                  labelColor: accent,
                  tabs: [
                    Tab(text: tr('customers')),
                    Tab(text: tr('suppliers')),
                    const Tab(text: 'Dues'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _partyList(asList(data['customers']), true),
                    _partyList(asList(data['suppliers']), false),
                    ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: StatCard(
                                label: tr('receivable'),
                                value: money(
                                  dOf(
                                    totals['receivables'] ??
                                        totals['receivable'],
                                  ),
                                ),
                                icon: Icons.call_received,
                                color: Colors.green.shade700,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: StatCard(
                                label: tr('payable'),
                                value: money(
                                  dOf(totals['payables'] ?? totals['payable']),
                                ),
                                icon: Icons.call_made,
                                color: Colors.orange.shade800,
                              ),
                            ),
                          ],
                        ),
                        const SectionTitle('Receivables (customers owe you)'),
                        if (receivables.isEmpty)
                          const EmptyView(message: 'No receivables.'),
                        for (final e in receivables)
                          Card(
                            child: ListTile(
                              title: Text(
                                sOf(
                                  asMap(e['customer'])['name'],
                                  sOf(e['name'], 'Customer'),
                                ),
                              ),
                              trailing: Text(
                                money(dOf(e['balance'])),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: Colors.green,
                                ),
                              ),
                              onTap: () {
                                final c = asMap(e['customer']);
                                if (c.isNotEmpty) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => LedgerScreen(
                                        party: c,
                                        customer: true,
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        const SectionTitle('Payables (you owe suppliers)'),
                        if (payables.isEmpty)
                          const EmptyView(message: 'No payables.'),
                        for (final e in payables)
                          Card(
                            child: ListTile(
                              title: Text(
                                sOf(
                                  asMap(e['supplier'])['name'],
                                  sOf(e['name'], 'Supplier'),
                                ),
                              ),
                              trailing: Text(
                                money(dOf(e['balance'])),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: Colors.orange,
                                ),
                              ),
                              onTap: () {
                                final s = asMap(e['supplier']);
                                if (s.isNotEmpty) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => LedgerScreen(
                                        party: s,
                                        customer: false,
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _editParty(_tabs.index != 1),
            backgroundColor: accent,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.person_add),
            label: Text(tr('add')),
          ),
        );
      },
    );
  }
}

class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key, required this.party, required this.customer});
  final J party;
  final bool customer;
  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  late Future<J> _future;
  String get _base => widget.customer ? '/customers' : '/suppliers';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<J> _load() => state.api
      .get('$_base/${idOf(widget.party)}/ledger')
      .then((r) => asMap(unwrap(r)));

  void _reload() => setState(() => _future = _load());

  Future<void> _recordPayment() async {
    final amount = TextEditingController();
    final note = TextEditingController();
    var method = 'cash';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          title: Text(
            widget.customer
                ? 'Record Due Payment (Baki Collection)'
                : 'Pay Supplier',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              textField(
                amount,
                'Amount',
                keyboard: const TextInputType.numberWithOptions(decimal: true),
              ),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Method'),
                items: const ['cash', 'card', 'bank', 'wallet']
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) => setS(() => method = v ?? 'cash'),
              ),
              const SizedBox(height: 12),
              textField(note, 'Note'),
            ],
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
      await state.api.post('$_base/${idOf(widget.party)}/payments', {
        'amount': double.tryParse(amount.text) ?? 0,
        'method': method,
        'note': note.text.trim(),
      });
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _remind() async {
    try {
      final res = await state.api.post(
        '/customers/${idOf(widget.party)}/remind',
        {},
      );
      final reminder = asMap(asMap(unwrap(res))['reminder'] ?? unwrap(res));
      final link = sOf(reminder['waLink']);
      final message = sOf(reminder['message']);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('WhatsApp Reminder'),
          content: SelectableText(
            [
              if (message.isNotEmpty) message,
              if (link.isNotEmpty) link,
            ].join('\n\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: () =>
                  copyText(context, link.isEmpty ? message : link, 'Reminder'),
              icon: const Icon(Icons.copy),
              label: const Text('Copy Link'),
            ),
          ],
        ),
      );
    } catch (e) {
      // Fallback: build a wa.me link from the phone on file.
      final phone = sOf(widget.party['phone']).replaceAll(RegExp(r'\D'), '');
      if (phone.isNotEmpty && mounted) {
        final msg =
            'Assalam-o-Alaikum ${sOf(widget.party['name'])}, this is a friendly reminder about your pending balance with ${sOf(state.business?['name'], 'AK Traders')}. Please clear it at your convenience. Thank you!';
        await copyText(
          context,
          'https://wa.me/$phone?text=${Uri.encodeComponent(msg)}',
          'WhatsApp reminder link',
        );
      } else if (mounted) {
        snack(context, '$e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(sOf(widget.party['name']))),
      body: AsyncView<J>(
        future: _future,
        onRetry: _reload,
        builder: (ledger) {
          final entries = asList(ledger['entries']);
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                margin: EdgeInsets.zero,
                color: navy,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Current Balance',
                        style: TextStyle(color: Colors.white70),
                      ),
                      Text(
                        money(dOf(ledger['balance'])),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (sOf(widget.party['phone']).isNotEmpty)
                        Text(
                          sOf(widget.party['phone']),
                          style: const TextStyle(color: Colors.white70),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: _recordPayment,
                    icon: const Icon(Icons.payments),
                    label: Text(
                      widget.customer ? 'Collect Due' : 'Pay Supplier',
                    ),
                  ),
                  if (widget.customer)
                    OutlinedButton.icon(
                      onPressed: _remind,
                      icon: const Icon(Icons.chat),
                      label: const Text('WhatsApp Reminder'),
                    ),
                ],
              ),
              const SectionTitle('Ledger'),
              if (entries.isEmpty)
                const EmptyView(message: 'No ledger entries yet.'),
              for (final e in entries)
                Card(
                  child: ListTile(
                    title: Text(sOf(e['description'], sOf(e['type'], 'Entry'))),
                    subtitle: Text(dateFmt(e['date'] ?? e['createdAt'])),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          dOf(e['debit']) > 0
                              ? 'Dr ${money(dOf(e['debit']))}'
                              : 'Cr ${money(dOf(e['credit']))}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: dOf(e['debit']) > 0
                                ? Colors.orange.shade800
                                : Colors.green.shade700,
                          ),
                        ),
                        Text(
                          'Bal ${money(dOf(e['balance']))}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ------------------------------- Expenses ----------------------------------
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  late Future<List<J>> _future;
  String? _categoryFilter;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<J>> _load() =>
      state.api.get('/expenses').then((r) => asList(unwrap(r)));

  void _reload() => setState(() => _future = _load());

  Future<void> _edit([J? expense]) async {
    final title = TextEditingController(text: sOf(expense?['title']));
    final category = TextEditingController(text: sOf(expense?['category']));
    final amount = TextEditingController(
      text: expense == null ? '' : '${dOf(expense['amount'])}',
    );
    final date = TextEditingController(
      text: expense == null
          ? dateFmt(DateTime.now().toIso8601String())
          : dateFmt(expense['date']),
    );
    final note = TextEditingController(text: sOf(expense?['note']));
    var method = sOf(expense?['method'], 'cash');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          title: Text(expense == null ? 'Add Expense' : 'Edit Expense'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  textField(title, 'Title', validator: requiredV),
                  textField(
                    category,
                    'Category (e.g. Rent, Utilities, Transport)',
                  ),
                  textField(
                    amount,
                    'Amount',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  textField(date, 'Date (YYYY-MM-DD)'),
                  DropdownButtonFormField<String>(
                    initialValue: method,
                    decoration: const InputDecoration(labelText: 'Method'),
                    items: const ['cash', 'card', 'bank', 'wallet']
                        .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                        .toList(),
                    onChanged: (v) => setS(() => method = v ?? 'cash'),
                  ),
                  const SizedBox(height: 12),
                  textField(note, 'Note'),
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
    if (ok != true || title.text.trim().isEmpty) return;
    final body = {
      'title': title.text.trim(),
      'category': category.text.trim(),
      'amount': double.tryParse(amount.text) ?? 0,
      'date': date.text.trim(),
      'method': method,
      'note': note.text.trim(),
    };
    try {
      if (expense == null) {
        await state.api.post('/expenses', body);
      } else {
        await state.api.patch('/expenses/${idOf(expense)}', body);
      }
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _delete(J e) async {
    if (!await confirmDialog(
      context,
      'Delete expense?',
      'Delete "${sOf(e['title'])}"?',
    )) {
      return;
    }
    try {
      await state.api.delete('/expenses/${idOf(e)}');
      _reload();
    } catch (err) {
      if (mounted) snack(context, '$err', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AsyncView<List<J>>(
        future: _future,
        onRetry: _reload,
        isEmpty: (d) => d.isEmpty,
        emptyMessage: 'No expenses yet.',
        builder: (expenses) {
          final categories =
              expenses
                  .map((e) => sOf(e['category']))
                  .where((c) => c.isNotEmpty)
                  .toSet()
                  .toList()
                ..sort();
          final filtered = _categoryFilter == null
              ? expenses
              : expenses
                    .where((e) => sOf(e['category']) == _categoryFilter)
                    .toList();
          final total = filtered.fold<double>(
            0,
            (a, e) => a + dOf(e['amount']),
          );
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              StatCard(
                label:
                    'Total Expenses${_categoryFilter == null ? '' : ' • $_categoryFilter'}',
                value: money(total),
                icon: Icons.receipt_long,
                color: Colors.red.shade600,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _categoryFilter == null,
                    onSelected: (_) => setState(() => _categoryFilter = null),
                  ),
                  for (final c in categories)
                    ChoiceChip(
                      label: Text(c),
                      selected: _categoryFilter == c,
                      onSelected: (_) => setState(() => _categoryFilter = c),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (final e in filtered)
                Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    leading: const Icon(Icons.receipt_outlined, color: accent),
                    title: Text(
                      sOf(e['title']),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${sOf(e['category'])} • ${dateFmt(e['date'])} • ${sOf(e['method'])}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          money(dOf(e['amount'])),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Colors.redAccent,
                          ),
                        ),
                        PopupMenuButton<String>(
                          onSelected: (v) =>
                              v == 'edit' ? _edit(e) : _delete(e),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(tr('edit')),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(tr('delete')),
                            ),
                          ],
                        ),
                      ],
                    ),
                    onTap: () => _edit(e),
                  ),
                ),
              const SizedBox(height: 80),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
      ),
    );
  }
}
