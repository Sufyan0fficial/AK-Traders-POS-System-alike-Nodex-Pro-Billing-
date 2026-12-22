import 'package:flutter/material.dart';

import 'core.dart';

// ------------------------------ Products -----------------------------------
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _search = TextEditingController();
  bool _lowOnly = false;
  late Future<List<J>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<J>> _load() {
    final params = <String>[
      if (_search.text.trim().isNotEmpty)
        'search=${Uri.encodeQueryComponent(_search.text.trim())}',
      if (_lowOnly) 'lowStock=true',
    ];
    return state.api
        .get('/products${params.isEmpty ? '' : '?${params.join('&')}'}')
        .then((r) => asList(unwrap(r)));
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _edit([J? product]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ProductFormScreen(product: product)),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(J p) async {
    if (!await confirmDialog(
      context,
      'Delete product?',
      'Delete "${sOf(p['name'])}"?',
    )) {
      return;
    }
    try {
      await state.api.delete('/products/${idOf(p)}');
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _importCsv() async {
    final ctrl = TextEditingController(
      text: 'name,sku,salePrice,costPrice,sellByWeight,openingStock\n',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Import Products (CSV)'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Paste CSV with header: name,sku,salePrice,costPrice,sellByWeight,openingStock',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLines: 10,
                decoration: const InputDecoration(labelText: 'CSV content'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final lines = ctrl.text.trim().split('\n');
    if (lines.length < 2) {
      if (mounted) snack(context, 'No data rows found.', error: true);
      return;
    }
    final headers = lines.first.split(',').map((h) => h.trim()).toList();
    final rows = <J>[];
    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty) continue;
      final cells = line.split(',');
      final row = <String, dynamic>{};
      for (var i = 0; i < headers.length && i < cells.length; i++) {
        final v = cells[i].trim();
        row[headers[i]] = switch (headers[i]) {
          'salePrice' ||
          'costPrice' ||
          'openingStock' => double.tryParse(v) ?? 0,
          'sellByWeight' => v.toLowerCase() == 'true' || v == '1',
          _ => v,
        };
      }
      if (sOf(row['name']).isNotEmpty) rows.add(row);
    }
    try {
      // Attach default store for opening stock when available.
      try {
        final stores = asList(unwrap(await state.api.get('/stores')));
        final def =
            stores.where((s) => bOf(s['isDefault'])).firstOrNull ??
            (stores.isEmpty ? null : stores.first);
        if (def != null) {
          for (final r in rows) {
            r['storeId'] = idOf(def);
          }
        }
      } catch (_) {}
      await state.api.post('/products/import', {'rows': rows});
      if (mounted) snack(context, 'Imported ${rows.length} product(s)');
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _exportCsv() async {
    try {
      final res = await state.api.get('/products/export');
      final rows = asList(unwrap(res));
      final buf = StringBuffer(
        'name,sku,barcode,salePrice,costPrice,sellByWeight,lowStockThreshold\n',
      );
      for (final p in rows) {
        String esc(dynamic v) => '"${sOf(v).replaceAll('"', '""')}"';
        buf.writeln(
          [
            esc(p['name']),
            esc(p['sku']),
            esc(p['barcode']),
            dOf(p['salePrice']),
            dOf(p['costPrice']),
            bOf(p['sellByWeight']),
            dOf(p['lowStockThreshold']),
          ].join(','),
        );
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Export Products (CSV)'),
          content: SizedBox(
            width: 520,
            child: SelectableText(
              buf.toString(),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: () => copyText(context, buf.toString(), 'CSV'),
              icon: const Icon(Icons.copy),
              label: const Text('Copy CSV'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      hintText: '${tr('search')} products…',
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onChanged: (_) => _reload(),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(tr('lowStock')),
                  selected: _lowOnly,
                  onSelected: (v) {
                    _lowOnly = v;
                    _reload();
                  },
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (v) =>
                      v == 'import' ? _importCsv() : _exportCsv(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'import', child: Text('Import CSV')),
                    PopupMenuItem(value: 'export', child: Text('Export CSV')),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: AsyncView<List<J>>(
              future: _future,
              onRetry: _reload,
              isEmpty: (d) => d.isEmpty,
              emptyMessage: 'No products yet. Tap + to add one.',
              builder: (products) => ListView.builder(
                padding: const EdgeInsets.only(bottom: 90),
                itemCount: products.length,
                itemBuilder: (_, i) {
                  final p = products[i];
                  final w = bOf(p['sellByWeight']);
                  final stock =
                      p['stock'] ?? p['quantity'] ?? p['currentStock'];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: accent.withValues(alpha: 0.12),
                        child: Icon(
                          w ? Icons.scale : Icons.inventory_2_outlined,
                          color: accent,
                        ),
                      ),
                      title: Text(
                        sOf(p['name']),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          if (sOf(p['sku']).isNotEmpty) 'SKU ${sOf(p['sku'])}',
                          if (stock != null)
                            'Stock ${qtyFmt(dOf(stock), weight: w)}',
                          'Cost ${money(dOf(p['costPrice']))}${w ? '/kg' : ''}',
                        ].join(' • '),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            w
                                ? '${money(dOf(p['salePrice']))}/kg'
                                : money(dOf(p['salePrice'])),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) =>
                                v == 'edit' ? _edit(p) : _delete(p),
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
                      onTap: () => _edit(p),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text('${tr('add')} Product'),
      ),
    );
  }
}

class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.product});
  final J? product;
  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: sOf(widget.product?['name']));
  late final _sku = TextEditingController(text: sOf(widget.product?['sku']));
  late final _barcode = TextEditingController(
    text: sOf(widget.product?['barcode']),
  );
  late final _sale = TextEditingController(
    text: widget.product == null ? '' : '${dOf(widget.product!['salePrice'])}',
  );
  late final _cost = TextEditingController(
    text: widget.product == null ? '' : '${dOf(widget.product!['costPrice'])}',
  );
  late final _low = TextEditingController(
    text: '${dOf(widget.product?['lowStockThreshold'])}',
  );
  late final _taxPct = TextEditingController(
    text: '${dOf(widget.product?['taxRateBps']) / 100}',
  );
  late final _batchNo = TextEditingController(
    text: sOf(asMap(widget.product?['batch'])['batchNo']),
  );
  late final _expiry = TextEditingController(
    text: dateFmt(asMap(widget.product?['batch'])['expiryDate']),
  );
  bool _weight = false;
  bool _track = true;
  String? _categoryId;
  String? _brandId;
  String? _unitId;
  List<J> _categories = [];
  List<J> _brands = [];
  List<J> _units = [];
  final List<J> _variants = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _weight = bOf(p?['sellByWeight']);
    _track = p == null ? true : bOf(p['trackStock']);
    _categoryId = _refId(p?['categoryId']);
    _brandId = _refId(p?['brandId']);
    _unitId = _refId(p?['unitId']);
    if (p?['variants'] is List) _variants.addAll(asList(p!['variants']));
    _loadPickers();
  }

  String? _refId(dynamic v) {
    if (v == null) return null;
    if (v is Map) return idOf(asMap(v));
    final s = v.toString();
    return s.isEmpty ? null : s;
  }

  Future<void> _loadPickers() async {
    try {
      final r = await Future.wait([
        state.api.get('/categories'),
        state.api.get('/brands'),
        state.api.get('/units'),
      ]);
      if (mounted) {
        setState(() {
          _categories = asList(unwrap(r[0]));
          _brands = asList(unwrap(r[1]));
          _units = asList(unwrap(r[2]));
        });
      }
    } catch (_) {}
  }

  Future<void> _quickAdd(String kind) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('New $kind'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(labelText: '$kind name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('add')),
          ),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    final path = switch (kind) {
      'Category' => '/categories',
      'Brand' => '/brands',
      _ => '/units',
    };
    try {
      final body = kind == 'Unit'
          ? {'name': ctrl.text.trim(), 'shortName': ctrl.text.trim()}
          : {'name': ctrl.text.trim()};
      final created = asMap(unwrap(await state.api.post(path, body)));
      await _loadPickers();
      setState(() {
        if (kind == 'Category') _categoryId = idOf(created);
        if (kind == 'Brand') _brandId = idOf(created);
        if (kind == 'Unit') _unitId = idOf(created);
      });
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Widget _picker(
    String label,
    List<J> items,
    String? value,
    ValueChanged<String?> onChanged,
  ) {
    final valid = items.any((e) => idOf(e) == value) ? value : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: valid,
              decoration: InputDecoration(labelText: label),
              items: items
                  .map(
                    (e) => DropdownMenuItem(
                      value: idOf(e),
                      child: Text(sOf(e['name'])),
                    ),
                  )
                  .toList(),
              onChanged: onChanged,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline, color: accent),
            tooltip: 'Quick add $label',
            onPressed: () => _quickAdd(label),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'sku': _sku.text.trim(),
      'barcode': _barcode.text.trim(),
      if (_categoryId != null) 'categoryId': _categoryId,
      if (_brandId != null) 'brandId': _brandId,
      if (_unitId != null) 'unitId': _unitId,
      'sellByWeight': _weight,
      'unitType': _weight ? 'kg' : 'unit',
      'salePrice': double.tryParse(_sale.text) ?? 0,
      'costPrice': double.tryParse(_cost.text) ?? 0,
      'taxRateBps': ((double.tryParse(_taxPct.text) ?? 0) * 100).round(),
      'trackStock': _track,
      'lowStockThreshold': double.tryParse(_low.text) ?? 0,
      'variants': _variants,
      if (_batchNo.text.trim().isNotEmpty || _expiry.text.trim().isNotEmpty)
        'batch': {
          'batchNo': _batchNo.text.trim(),
          if (_expiry.text.trim().isNotEmpty) 'expiryDate': _expiry.text.trim(),
        },
    };
    try {
      if (widget.product == null) {
        await state.api.post('/products', body);
      } else {
        await state.api.patch('/products/${idOf(widget.product!)}', body);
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
        title: Text(widget.product == null ? 'Add Product' : 'Edit Product'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            textField(_name, 'Product name', validator: requiredV),
            Row(
              children: [
                Expanded(child: textField(_sku, 'SKU')),
                const SizedBox(width: 10),
                Expanded(child: textField(_barcode, 'Barcode')),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sell by weight (KG)'),
              subtitle: const Text(
                'Price is per KG; POS asks for weight (kg/g) at sale time.',
              ),
              value: _weight,
              activeThumbColor: accent,
              onChanged: (v) => setState(() => _weight = v),
            ),
            Row(
              children: [
                Expanded(
                  child: textField(
                    _sale,
                    _weight ? 'Sale price / KG' : 'Sale price',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: requiredV,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: textField(
                    _cost,
                    _weight ? 'Cost price / KG' : 'Cost price',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: textField(
                    _low,
                    'Low stock threshold',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: textField(
                    _taxPct,
                    'Tax %',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
              ],
            ),
            _picker(
              'Category',
              _categories,
              _categoryId,
              (v) => setState(() => _categoryId = v),
            ),
            _picker(
              'Brand',
              _brands,
              _brandId,
              (v) => setState(() => _brandId = v),
            ),
            _picker(
              'Unit',
              _units,
              _unitId,
              (v) => setState(() => _unitId = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Track stock'),
              value: _track,
              activeThumbColor: accent,
              onChanged: (v) => setState(() => _track = v),
            ),
            const SectionTitle('Batch / Expiry'),
            Row(
              children: [
                Expanded(child: textField(_batchNo, 'Batch no.')),
                const SizedBox(width: 10),
                Expanded(
                  child: textField(
                    _expiry,
                    'Expiry (YYYY-MM-DD)',
                    keyboard: TextInputType.datetime,
                  ),
                ),
              ],
            ),
            SectionTitle(
              'Variants',
              action: TextButton.icon(
                onPressed: () => setState(
                  () => _variants.add({
                    'name': '',
                    'sku': '',
                    'salePrice': 0,
                    'costPrice': 0,
                  }),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add variant'),
              ),
            ),
            for (var i = 0; i < _variants.length; i++)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: sOf(_variants[i]['name']),
                              decoration: const InputDecoration(
                                labelText: 'Variant name',
                              ),
                              onChanged: (v) => _variants[i]['name'] = v,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.redAccent,
                            ),
                            onPressed: () =>
                                setState(() => _variants.removeAt(i)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: sOf(_variants[i]['sku']),
                              decoration: const InputDecoration(
                                labelText: 'SKU',
                              ),
                              onChanged: (v) => _variants[i]['sku'] = v,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              initialValue: '${dOf(_variants[i]['salePrice'])}',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Sale price',
                              ),
                              onChanged: (v) => _variants[i]['salePrice'] =
                                  double.tryParse(v) ?? 0,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              initialValue: '${dOf(_variants[i]['costPrice'])}',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Cost price',
                              ),
                              onChanged: (v) => _variants[i]['costPrice'] =
                                  double.tryParse(v) ?? 0,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving…' : tr('save')),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------ Inventory ----------------------------------
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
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
      state.api.get('/inventory'),
      state.api.get('/inventory/low-stock'),
      state.api.get('/inventory/movements'),
      state.api.get('/stores'),
      state.api.get('/warehouses'),
      state.api.get('/products'),
    ]);
    return {
      'stock': asList(unwrap(r[0])),
      'low': asList(unwrap(r[1])),
      'movements': asList(unwrap(r[2])),
      'stores': asList(unwrap(r[3])),
      'warehouses': asList(unwrap(r[4])),
      'products': asList(unwrap(r[5])),
    };
  }

  void _reload() => setState(() => _future = _load());

  String _locName(J data, String type, String id) {
    final list = asList(data[type == 'warehouse' ? 'warehouses' : 'stores']);
    final m = list.where((e) => idOf(e) == id).firstOrNull;
    return m == null ? type : sOf(m['name']);
  }

  Future<void> _adjust(J data) async {
    final products = asList(data['products']);
    String? productId;
    var locType = 'store';
    String? locId;
    final delta = TextEditingController();
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) {
          final locs = asList(
            data[locType == 'warehouse' ? 'warehouses' : 'stores'],
          );
          return AlertDialog(
            title: const Text('Stock Adjustment'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: productId,
                      decoration: const InputDecoration(labelText: 'Product'),
                      items: products
                          .map(
                            (p) => DropdownMenuItem(
                              value: idOf(p),
                              child: Text(sOf(p['name'])),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setS(() => productId = v),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'store', label: Text('Store')),
                        ButtonSegment(
                          value: 'warehouse',
                          label: Text('Warehouse'),
                        ),
                      ],
                      selected: {locType},
                      onSelectionChanged: (s) => setS(() {
                        locType = s.first;
                        locId = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: locId,
                      decoration: const InputDecoration(labelText: 'Location'),
                      items: locs
                          .map(
                            (l) => DropdownMenuItem(
                              value: idOf(l),
                              child: Text(sOf(l['name'])),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setS(() => locId = v),
                    ),
                    const SizedBox(height: 12),
                    textField(
                      delta,
                      'Quantity change (+ / −, KG decimal ok)',
                      keyboard: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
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
                child: Text(tr('save')),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    if (productId == null || locId == null) {
      if (mounted) snack(context, 'Pick product and location.', error: true);
      return;
    }
    try {
      await state.api.post('/inventory/adjustments', {
        'productId': productId,
        'locationType': locType,
        'locationId': locId,
        'quantityDelta': double.tryParse(delta.text) ?? 0,
        'reason': reason.text.trim(),
      });
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _transfer(J data) async {
    final products = asList(data['products']);
    String? productId;
    var fromType = 'warehouse';
    var toType = 'store';
    String? fromId;
    String? toId;
    final qty = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) {
          List<J> locs(String t) =>
              asList(data[t == 'warehouse' ? 'warehouses' : 'stores']);
          Widget locPicker(
            String label,
            String type,
            String? value,
            void Function(String, String?) onPick,
          ) => Column(
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'store', label: Text('Store')),
                  ButtonSegment(value: 'warehouse', label: Text('Warehouse')),
                ],
                selected: {type},
                onSelectionChanged: (s) => setS(() => onPick(s.first, null)),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: value,
                decoration: InputDecoration(labelText: label),
                items: locs(type)
                    .map(
                      (l) => DropdownMenuItem(
                        value: idOf(l),
                        child: Text(sOf(l['name'])),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setS(() => onPick(type, v)),
              ),
            ],
          );
          return AlertDialog(
            title: const Text('Transfer Stock'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: productId,
                      decoration: const InputDecoration(labelText: 'Product'),
                      items: products
                          .map(
                            (p) => DropdownMenuItem(
                              value: idOf(p),
                              child: Text(sOf(p['name'])),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setS(() => productId = v),
                    ),
                    const SizedBox(height: 14),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'From',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 6),
                    locPicker('From location', fromType, fromId, (t, id) {
                      fromType = t;
                      fromId = id;
                    }),
                    const SizedBox(height: 14),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'To',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 6),
                    locPicker('To location', toType, toId, (t, id) {
                      toType = t;
                      toId = id;
                    }),
                    const SizedBox(height: 12),
                    textField(
                      qty,
                      'Quantity (KG decimal ok)',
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
                child: const Text('Transfer'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    if (productId == null || fromId == null || toId == null) {
      if (mounted) {
        snack(context, 'Pick product and both locations.', error: true);
      }
      return;
    }
    try {
      await state.api.post('/inventory/transfers', {
        'productId': productId,
        'fromType': fromType,
        'fromId': fromId,
        'toType': toType,
        'toId': toId,
        'qty': double.tryParse(qty.text) ?? 0,
      });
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
        final stock = asList(data['stock']);
        final low = asList(data['low']);
        final movements = asList(data['movements']);
        return Scaffold(
          body: Column(
            children: [
              Material(
                color: Colors.white,
                child: TabBar(
                  controller: _tabs,
                  labelColor: accent,
                  tabs: [
                    Tab(text: 'Stock (${stock.length})'),
                    Tab(text: 'Low Stock (${low.length})'),
                    const Tab(text: 'Movements'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    stock.isEmpty
                        ? const EmptyView(message: 'No stock records yet.')
                        : ListView.builder(
                            itemCount: stock.length,
                            itemBuilder: (_, i) {
                              final e = stock[i];
                              final p = asMap(e['product']);
                              final w = bOf(p['sellByWeight']);
                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    e['locationType'] == 'warehouse'
                                        ? Icons.warehouse_outlined
                                        : Icons.store_outlined,
                                    color: accent,
                                  ),
                                  title: Text(
                                    sOf(p['name'], 'Product'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    _locName(
                                      data,
                                      sOf(e['locationType'], 'store'),
                                      sOf(e['locationId']),
                                    ),
                                  ),
                                  trailing: Text(
                                    qtyFmt(dOf(e['quantity']), weight: w),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                    low.isEmpty
                        ? const EmptyView(message: 'No low-stock alerts. 🎉')
                        : ListView.builder(
                            itemCount: low.length,
                            itemBuilder: (_, i) {
                              final e = low[i];
                              final p = asMap(e['product']);
                              return Card(
                                child: ListTile(
                                  leading: const Icon(
                                    Icons.warning_amber,
                                    color: Colors.redAccent,
                                  ),
                                  title: Text(sOf(p['name'], 'Product')),
                                  subtitle: Text(
                                    'Threshold ${qtyFmt(dOf(e['threshold']), weight: bOf(p['sellByWeight']))}',
                                  ),
                                  trailing: Text(
                                    qtyFmt(
                                      dOf(e['quantity']),
                                      weight: bOf(p['sellByWeight']),
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Colors.redAccent,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                    movements.isEmpty
                        ? const EmptyView(message: 'No stock movements yet.')
                        : ListView.builder(
                            itemCount: movements.length,
                            itemBuilder: (_, i) {
                              final m = movements[i];
                              final p = asMap(m['product']);
                              final delta = dOf(
                                m['quantityDelta'] ?? m['qty'] ?? m['quantity'],
                              );
                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    delta >= 0
                                        ? Icons.arrow_circle_up
                                        : Icons.arrow_circle_down,
                                    color: delta >= 0
                                        ? Colors.green.shade700
                                        : Colors.redAccent,
                                  ),
                                  title: Text(
                                    sOf(
                                      p['name'],
                                      sOf(m['productName'], 'Movement'),
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${sOf(m['type'], sOf(m['reason']))} • ${dateFmt(m['createdAt'] ?? m['date'])}',
                                  ),
                                  trailing: Text(
                                    '${delta >= 0 ? '+' : ''}${qtyFmt(delta, weight: bOf(p['sellByWeight']))}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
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
                heroTag: 'transfer',
                onPressed: () => _transfer(data),
                backgroundColor: navy2,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Transfer'),
              ),
              const SizedBox(height: 10),
              FloatingActionButton.extended(
                heroTag: 'adjust',
                onPressed: () => _adjust(data),
                backgroundColor: accent,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.tune),
                label: const Text('Adjust'),
              ),
            ],
          ),
        );
      },
    );
  }
}
