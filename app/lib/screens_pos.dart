import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'core.dart';

// --------------------------------- POS -------------------------------------
class PosScreen extends StatefulWidget {
  const PosScreen({super.key});
  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _search = TextEditingController();
  late Future<List<J>> _products;
  List<J> _stores = [];
  String? _storeId;
  J? _customer;
  double _discount = 0;
  double _taxPct = 0;

  @override
  void initState() {
    super.initState();
    _products = _loadProducts('');
    _loadStores();
    _taxPct = dOf(state.business?['taxRateBps']) / 100;
  }

  Future<List<J>> _loadProducts(String q) async {
    final res = await state.api.get(
      '/products${q.isEmpty ? '' : '?search=${Uri.encodeQueryComponent(q)}'}',
    );
    return asList(unwrap(res));
  }

  Future<void> _loadStores() async {
    try {
      final res = await state.api.get('/stores');
      final stores = asList(unwrap(res));
      if (mounted) {
        setState(() {
          _stores = stores;
          final def = stores.where((s) => bOf(s['isDefault'])).firstOrNull;
          _storeId = idOf(def ?? (stores.isEmpty ? {} : stores.first));
          if (_storeId!.isEmpty) _storeId = null;
        });
      }
    } catch (_) {}
  }

  double get _subtotal => state.cart.fold(0, (a, l) => a + l.amount);
  double get _tax =>
      (_subtotal - _discount).clamp(0, double.infinity) * _taxPct / 100;
  double get _total => (_subtotal - _discount + _tax).clamp(0, double.infinity);

  void _addProduct(J p) {
    if (bOf(p['sellByWeight'])) {
      _weightDialog(p);
    } else {
      setState(() {
        final existing = state.cart
            .where((l) => idOf(l.product) == idOf(p))
            .firstOrNull;
        if (existing != null) {
          existing.qty += 1;
        } else {
          state.cart.add(CartLine(p, 1));
        }
      });
    }
  }

  Future<void> _weightDialog(J p) async {
    final rate = dOf(p['salePrice']);
    var gramsMode = false;
    final ctrl = TextEditingController(text: '1');
    double kg() {
      final v = double.tryParse(ctrl.text) ?? 0;
      return gramsMode ? v / 1000 : v;
    }

    final result = await showDialog<double>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          title: Text(sOf(p['name'])),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${money(rate)} / kg',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: accent,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('KG')),
                  ButtonSegment(value: true, label: Text('Grams')),
                ],
                selected: {gramsMode},
                onSelectionChanged: (sel) => setS(() {
                  final currentKg = kg();
                  gramsMode = sel.first;
                  ctrl.text = gramsMode
                      ? (currentKg * 1000).toStringAsFixed(0)
                      : currentKg.toString();
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                autofocus: true,
                decoration: InputDecoration(
                  labelText: gramsMode ? 'Weight (g)' : 'Weight (kg)',
                ),
                onChanged: (_) => setS(() {}),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in [100, 250, 500, 1000, 2000, 5000])
                    ChoiceChip(
                      label: Text(g < 1000 ? '${g}g' : '${g ~/ 1000}kg'),
                      selected: (kg() * 1000).round() == g,
                      onSelected: (_) => setS(() {
                        ctrl.text = gramsMode ? '$g' : '${g / 1000}';
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Amount: ${money(rate * kg())}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, kg() > 0 ? kg() : null),
              child: const Text('Add to Cart'),
            ),
          ],
        ),
      ),
    );
    if (result != null && result > 0) {
      setState(() {
        final existing = state.cart
            .where((l) => idOf(l.product) == idOf(p))
            .firstOrNull;
        if (existing != null) {
          existing.qty += result;
        } else {
          state.cart.add(CartLine(p, result));
        }
      });
    }
  }

  Future<void> _scanOrEnterBarcode() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScreen()),
    );
    if (code == null || code.isEmpty) return;
    try {
      final all = await _loadProducts(code);
      final match = all
          .where((p) => sOf(p['barcode']) == code || sOf(p['sku']) == code)
          .firstOrNull;
      if (match != null) {
        _addProduct(match);
      } else if (all.isNotEmpty) {
        setState(() => _products = Future.value(all));
        _search.text = code;
      } else if (mounted) {
        snack(context, 'No product found for barcode $code', error: true);
      }
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _pickCustomer() async {
    final picked = await showDialog<J?>(
      context: context,
      builder: (_) => const _CustomerPicker(),
    );
    if (picked != null) {
      setState(() => _customer = idOf(picked).isEmpty ? null : picked);
    }
  }

  Future<void> _checkout() async {
    if (state.cart.isEmpty) return;
    if (_storeId == null) {
      snack(context, 'Create a store first (Settings → Stores).', error: true);
      return;
    }
    final payments = await showDialog<List<J>>(
      context: context,
      builder: (_) =>
          _PaymentDialog(total: _total, hasCustomer: _customer != null),
    );
    if (payments == null) return;
    final payload = <String, dynamic>{
      'storeId': _storeId,
      if (_customer != null) 'customerId': idOf(_customer!),
      'items': state.cart
          .map((l) => {'productId': idOf(l.product), 'qty': l.qty})
          .toList(),
      if (_discount > 0) 'discount': _discount,
      'taxRateBps': (_taxPct * 100).round(),
      'payments': payments,
      'offlineId':
          'off-${DateTime.now().millisecondsSinceEpoch}-${state.cart.length}',
    };
    // Snapshot for a local receipt if we end up offline.
    final lines = state.cart
        .map(
          (l) => {
            'name': sOf(l.product['name']),
            'qty': l.qty,
            'unitType': l.weight ? 'kg' : 'unit',
            'rate': l.rate,
            'amount': l.amount,
            'weightLabel': l.weight ? qtyFmt(l.qty, weight: true) : '',
          },
        )
        .toList();
    final totals = {
      'subtotal': _subtotal,
      'discount': _discount,
      'tax': _tax,
      'total': _total,
      'paid': payments
          .where((p) => p['method'] != 'due')
          .fold<double>(0, (a, p) => a + dOf(p['amount'])),
    };
    try {
      final res = await state.api.post('/sales', payload);
      final sale = asMap(unwrap(res));
      setState(() {
        state.cart.clear();
        _discount = 0;
      });
      J receipt = {
        'invoiceNo': sOf(sale['invoiceNo'], 'Sale'),
        'date': sOf(sale['createdAt'], DateTime.now().toIso8601String()),
        'items': lines,
        ...totals,
        'due': dOf(totals['total']) - dOf(totals['paid']),
      };
      try {
        final r = await state.api.get('/sales/${idOf(sale)}/receipt');
        final fetched = asMap(asMap(unwrap(r))['receipt'] ?? unwrap(r));
        if (fetched.isNotEmpty) receipt = fetched;
      } catch (_) {}
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ReceiptScreen(receipt: receipt)),
        );
      }
    } on ApiException catch (e) {
      if (e.isNetwork) {
        await state.queueSale(payload);
        setState(() {
          state.cart.clear();
          _discount = 0;
        });
        if (mounted) {
          snack(
            context,
            'Offline — sale saved locally and will auto-sync when connection returns.',
          );
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ReceiptScreen(
                receipt: {
                  'invoiceNo': 'OFFLINE (pending sync)',
                  'date': DateTime.now().toIso8601String(),
                  'items': lines,
                  ...totals,
                  'due': dOf(totals['total']) - dOf(totals['paid']),
                },
              ),
            ),
          );
        }
      } else if (mounted) {
        snack(context, e.message, error: true);
      }
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 900;
    final catalog = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: '${tr('search')} products / barcode…',
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (q) =>
                      setState(() => _products = _loadProducts(q.trim())),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _scanOrEnterBarcode,
                icon: const Icon(Icons.qr_code_scanner),
                tooltip: 'Scan / enter barcode',
              ),
              if (state.pendingSync > 0) ...[
                const SizedBox(width: 8),
                Badge(
                  label: Text('${state.pendingSync}'),
                  child: IconButton(
                    onPressed: () async {
                      final n = await state.syncOfflineSales();
                      if (context.mounted) {
                        snack(
                          context,
                          n > 0 ? 'Synced $n sale(s)' : 'Nothing synced yet',
                        );
                      }
                      setState(() {});
                    },
                    icon: const Icon(Icons.cloud_upload_outlined),
                    tooltip: tr('syncNow'),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: AsyncView<List<J>>(
            future: _products,
            onRetry: () =>
                setState(() => _products = _loadProducts(_search.text.trim())),
            isEmpty: (d) => d.isEmpty,
            emptyMessage: 'No products. Add products first.',
            builder: (products) => GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: wide ? 4 : 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.15,
              ),
              itemCount: products.length,
              itemBuilder: (_, i) {
                final p = products[i];
                final w = bOf(p['sellByWeight']);
                return Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _addProduct(p),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                w ? Icons.scale : Icons.inventory_2_outlined,
                                color: accent,
                                size: 20,
                              ),
                              const Spacer(),
                              if (w)
                                const Chip(
                                  label: Text(
                                    'KG',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            sOf(p['name']),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            w
                                ? '${money(dOf(p['salePrice']))}/kg'
                                : money(dOf(p['salePrice'])),
                            style: const TextStyle(
                              color: accent,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (sOf(p['sku']).isNotEmpty)
                            Text(
                              sOf(p['sku']),
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 11,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );

    final cartPanel = _cartPanel();
    if (wide) {
      return Row(
        children: [
          Expanded(flex: 3, child: catalog),
          SizedBox(width: 380, child: cartPanel),
        ],
      );
    }
    return Stack(
      children: [
        catalog,
        if (state.cart.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: FilledButton.icon(
              onPressed: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.85,
                  child: StatefulBuilder(
                    builder: (c, setS) => _cartPanel(
                      onChanged: () {
                        setS(() {});
                        setState(() {});
                      },
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.shopping_cart),
              label: Text(
                '${tr('cart')} • ${state.cart.length} • ${money(_total)}',
              ),
            ),
          ),
      ],
    );
  }

  Widget _cartPanel({VoidCallback? onChanged}) {
    void refresh() {
      setState(() {});
      onChanged?.call();
    }

    return Card(
      margin: const EdgeInsets.all(12),
      child: Column(
        children: [
          ListTile(
            title: Text(
              tr('cart'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              _customer == null ? tr('walkIn') : sOf(_customer!['name']),
            ),
            trailing: TextButton.icon(
              onPressed: () async {
                await _pickCustomer();
                refresh();
              },
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Customer'),
            ),
          ),
          if (_stores.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: DropdownButtonFormField<String>(
                initialValue: _storeId,
                decoration: const InputDecoration(labelText: 'Store'),
                items: _stores
                    .map(
                      (s) => DropdownMenuItem(
                        value: idOf(s),
                        child: Text(sOf(s['name'])),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _storeId = v),
              ),
            ),
          const Divider(),
          Expanded(
            child: state.cart.isEmpty
                ? const EmptyView(
                    message: 'Cart is empty.\nTap a product to add.',
                  )
                : ListView.builder(
                    itemCount: state.cart.length,
                    itemBuilder: (_, i) {
                      final l = state.cart[i];
                      return ListTile(
                        title: Text(
                          sOf(l.product['name']),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          l.weight
                              ? '${qtyFmt(l.qty, weight: true)} × ${money(l.rate)}/kg'
                              : '${qtyFmt(l.qty)} × ${money(l.rate)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              money(l.amount),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () async {
                                if (l.weight) {
                                  final before = l.qty;
                                  l.qty = 0;
                                  await _weightDialog(l.product);
                                  // _weightDialog adds/merges; restore if cancelled
                                  final merged = state.cart
                                      .where(
                                        (e) =>
                                            idOf(e.product) == idOf(l.product),
                                      )
                                      .firstOrNull;
                                  if (merged != null && merged.qty == 0) {
                                    merged.qty = before;
                                  }
                                } else {
                                  final c = TextEditingController(
                                    text: qtyFmt(l.qty),
                                  );
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (_) => AlertDialog(
                                      title: Text(sOf(l.product['name'])),
                                      content: TextField(
                                        controller: c,
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        decoration: const InputDecoration(
                                          labelText: 'Quantity',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: Text(tr('cancel')),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: Text(tr('save')),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    l.qty = double.tryParse(c.text) ?? l.qty;
                                  }
                                }
                                refresh();
                              },
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              onPressed: () {
                                state.cart.removeAt(i);
                                refresh();
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: _discount == 0 ? '' : '$_discount',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(labelText: tr('discount')),
                        onChanged: (v) {
                          _discount = double.tryParse(v) ?? 0;
                          refresh();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        initialValue: _taxPct == 0 ? '' : '$_taxPct',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: '${tr('tax')} %',
                        ),
                        onChanged: (v) {
                          _taxPct = double.tryParse(v) ?? 0;
                          refresh();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _row('Subtotal', money(_subtotal)),
                if (_discount > 0) _row(tr('discount'), '-${money(_discount)}'),
                if (_tax > 0) _row(tr('tax'), money(_tax)),
                _row(tr('total'), money(_total), bold: true),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: state.cart.isEmpty
                        ? null
                        : () async {
                            if (!kIsWeb &&
                                MediaQuery.sizeOf(context).width <= 900) {
                              Navigator.pop(context);
                            }
                            await _checkout();
                            refresh();
                          },
                    icon: const Icon(Icons.payments),
                    label: Text('${tr('checkout')} • ${money(_total)}'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String a, String b, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            a,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.normal,
              fontSize: bold ? 17 : 14,
            ),
          ),
        ),
        Text(
          b,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            fontSize: bold ? 17 : 14,
            color: bold ? accent : ink,
          ),
        ),
      ],
    ),
  );
}

class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker();
  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  late Future<List<J>> _future;
  @override
  void initState() {
    super.initState();
    _future = state.api.get('/customers').then((r) => asList(unwrap(r)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Select Customer'),
    content: SizedBox(
      width: 380,
      height: 420,
      child: AsyncView<List<J>>(
        future: _future,
        builder: (customers) => ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(tr('walkIn')),
              onTap: () => Navigator.pop(context, <String, dynamic>{}),
            ),
            for (final c in customers)
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(sOf(c['name'])),
                subtitle: Text(sOf(c['phone'])),
                onTap: () => Navigator.pop(context, c),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('cancel')),
      ),
    ],
  );
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.total, required this.hasCustomer});
  final double total;
  final bool hasCustomer;
  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final Map<String, TextEditingController> _ctrls = {
    for (final m in ['cash', 'card', 'bank', 'wallet', 'due'])
      m: TextEditingController(),
  };
  @override
  void initState() {
    super.initState();
    _ctrls['cash']!.text = widget.total.toStringAsFixed(0);
  }

  double get _entered =>
      _ctrls.values.fold(0, (a, c) => a + (double.tryParse(c.text) ?? 0));
  double get _remaining => widget.total - _entered;

  @override
  Widget build(BuildContext context) {
    final labels = {
      'cash': 'Cash',
      'card': 'Card',
      'bank': 'Bank Transfer',
      'wallet': 'Wallet',
      'due': 'Due (Baki)',
    };
    return AlertDialog(
      title: Text('Payment — ${money(widget.total)}'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Split payment across methods if needed.',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 12),
              for (final m in labels.keys)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: _ctrls[m],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: labels[m],
                      helperText: m == 'due' && !widget.hasCustomer
                          ? 'Select a customer to keep due'
                          : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              Row(
                children: [
                  Expanded(child: Text('Entered: ${money(_entered)}')),
                  Text(
                    _remaining.abs() < 0.01
                        ? 'Fully covered'
                        : _remaining > 0
                        ? 'Remaining: ${money(_remaining)}'
                        : 'Change: ${money(-_remaining)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _remaining > 0.01
                          ? Colors.orange.shade800
                          : Colors.green.shade700,
                    ),
                  ),
                ],
              ),
              if (_remaining > 0.01)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => setState(() {
                      final key = widget.hasCustomer ? 'due' : 'cash';
                      final cur = double.tryParse(_ctrls[key]!.text) ?? 0;
                      _ctrls[key]!.text = (cur + _remaining).toStringAsFixed(2);
                    }),
                    child: Text(
                      widget.hasCustomer
                          ? 'Put remaining on Due'
                          : 'Add remaining to Cash',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('cancel')),
        ),
        FilledButton(
          onPressed: () {
            final due = double.tryParse(_ctrls['due']!.text) ?? 0;
            if (due > 0 && !widget.hasCustomer) {
              snack(
                context,
                'Select a customer for due (baki) payment.',
                error: true,
              );
              return;
            }
            final payments = <J>[
              for (final e in _ctrls.entries)
                if ((double.tryParse(e.value.text) ?? 0) > 0)
                  {'method': e.key, 'amount': double.parse(e.value.text)},
            ];
            if (payments.isEmpty) {
              snack(context, 'Enter at least one payment.', error: true);
              return;
            }
            Navigator.pop(context, payments);
          },
          child: const Text('Complete Sale'),
        ),
      ],
    );
  }
}

// ------------------------------ Barcode ------------------------------------
class BarcodeScreen extends StatefulWidget {
  const BarcodeScreen({super.key});
  @override
  State<BarcodeScreen> createState() => _BarcodeScreenState();
}

class _BarcodeScreenState extends State<BarcodeScreen> {
  final _manual = TextEditingController();
  bool _done = false;

  void _finish(String code) {
    if (_done || code.trim().isEmpty) return;
    _done = true;
    Navigator.pop(context, code.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Barcode')),
      body: Column(
        children: [
          Expanded(
            child: kIsWeb
                ? const EmptyView(
                    message:
                        'Camera scanning is available in the mobile app.\nEnter the barcode manually below.',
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
                          'Camera unavailable (${error.errorCode.name}).\nEnter the barcode manually below.',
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
                      labelText: 'Barcode / SKU (manual entry)',
                      prefixIcon: Icon(Icons.keyboard),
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
}

// ------------------------------ Receipt ------------------------------------
class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({super.key, required this.receipt});
  final J receipt;

  String _text() {
    if (sOf(receipt['text']).isNotEmpty) return sOf(receipt['text']);
    final b = StringBuffer()
      ..writeln(sOf(state.business?['name'], 'AK Traders'))
      ..writeln('Invoice: ${sOf(receipt['invoiceNo'])}')
      ..writeln('Date: ${dateFmt(receipt['date'])}')
      ..writeln('--------------------------------');
    for (final item in asList(receipt['items'])) {
      final w = sOf(item['unitType']) == 'kg';
      b.writeln(sOf(item['name']));
      b.writeln(
        '  ${w ? qtyFmt(dOf(item['qty']), weight: true) : qtyFmt(dOf(item['qty']))} x ${money(dOf(item['rate']))}${w ? '/kg' : ''} = ${money(dOf(item['amount']))}',
      );
    }
    b
      ..writeln('--------------------------------')
      ..writeln('Subtotal: ${money(dOf(receipt['subtotal']))}');
    if (dOf(receipt['discount']) > 0) {
      b.writeln('Discount: -${money(dOf(receipt['discount']))}');
    }
    if (dOf(receipt['tax']) > 0) {
      b.writeln('Tax: ${money(dOf(receipt['tax']))}');
    }
    b
      ..writeln('TOTAL: ${money(dOf(receipt['total']))}')
      ..writeln('Paid: ${money(dOf(receipt['paid']))}')
      ..writeln('Due: ${money(dOf(receipt['due']))}')
      ..writeln('Thank you!');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final items = asList(receipt['items']);
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(child: AkLogo(size: 56)),
          const SizedBox(height: 10),
          Text(
            sOf(state.business?['name'], 'AK Traders'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          Text(
            'Invoice ${sOf(receipt['invoiceNo'])} • ${dateFmt(receipt['date'])}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (final item in items)
                  ListTile(
                    title: Text(
                      sOf(item['name']),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      sOf(item['unitType']) == 'kg'
                          ? '${sOf(item['weightLabel'], qtyFmt(dOf(item['qty']), weight: true))} × ${money(dOf(item['rate']))}/kg'
                          : '${qtyFmt(dOf(item['qty']))} × ${money(dOf(item['rate']))}',
                    ),
                    trailing: Text(
                      money(dOf(item['amount'])),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                const Divider(),
                _line('Subtotal', money(dOf(receipt['subtotal']))),
                if (dOf(receipt['discount']) > 0)
                  _line('Discount', '-${money(dOf(receipt['discount']))}'),
                if (dOf(receipt['tax']) > 0)
                  _line('Tax', money(dOf(receipt['tax']))),
                _line('Total', money(dOf(receipt['total'])), bold: true),
                _line('Paid', money(dOf(receipt['paid']))),
                _line('Due', money(dOf(receipt['due']))),
                const SizedBox(height: 8),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () => copyText(context, _text(), 'Receipt'),
                icon: const Icon(Icons.copy),
                label: const Text('Copy Receipt'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  final link =
                      'https://wa.me/?text=${Uri.encodeComponent(_text())}';
                  copyText(context, link, 'WhatsApp share link');
                },
                icon: const Icon(Icons.chat),
                label: const Text('WhatsApp Link'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.point_of_sale),
                label: const Text('New Sale'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                _text(),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
              ),
            ),
          ),
          // Keep json import referenced for offline payload debugging builds.
          if (kDebugMode)
            Text(
              jsonEncode({'invoice': receipt['invoiceNo']}),
              style: const TextStyle(color: Colors.transparent, fontSize: 1),
            ),
        ],
      ),
    );
  }

  Widget _line(String a, String b, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            a,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.normal,
            ),
          ),
        ),
        Text(
          b,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: bold ? accent : ink,
          ),
        ),
      ],
    ),
  );
}
