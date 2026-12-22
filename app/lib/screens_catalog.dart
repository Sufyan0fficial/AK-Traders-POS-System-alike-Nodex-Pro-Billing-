// Catalog & stock: products/services (KG weight selling), my stock,
// warehouse, damage, stock adjustment/transfer, tax rates, barcode,
// products ledger, categories/brands/units, warranty.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'core.dart';

bool isWeightProduct(J p) =>
    bOf(p['sellByWeight']) || sOf(p['unitType']) == 'kg';

String productPriceLabel(J p) =>
    '${money(dOf(p['salePrice']))}${isWeightProduct(p) ? ' / kg' : ''}';

/// Choose a product (search + add shortcut).
Future<J?> chooseProduct(
  BuildContext context, {
  String title = 'Add Item',
  String? type,
}) {
  return pickFromApi(
    context,
    title: title,
    path: '/products${type == null ? '' : '?type=$type'}',
    titleOf: (p) => sOf(p['name'], 'Product'),
    subtitleOf: (p) =>
        '${sOf(p['code'], sOf(p['sku']))} • ${productPriceLabel(p)} • Stock ${qtyFmt(dOf(p['stockQuantity']), weight: isWeightProduct(p))}',
    trailingOf: (p) => money(dOf(p['salePrice'])),
    icon: Icons.inventory_2_outlined,
    addLabel: 'Add Product',
    addBuilder: (_) => const ProductForm(),
  );
}

Future<List<(String, String)>> warehouseOptions({bool inHouse = true}) async {
  final rows = await state.api.listOrEmpty('/warehouses');
  return [
    if (inHouse) ('', 'InHouse'),
    for (final w in rows) (idOf(w), sOf(w['name'])),
  ];
}

/// Location options combining stores (InHouse) + warehouses.
/// Value format: `store:ID` or `warehouse:ID`.
Future<List<(String, String)>> locationOptions() async {
  final results = await Future.wait([
    state.api.listOrEmpty('/stores'),
    state.api.listOrEmpty('/warehouses'),
  ]);
  return [
    for (final s in results[0])
      (
        'store:${idOf(s)}',
        bOf(s['isDefault']) ? 'InHouse (${sOf(s['name'])})' : sOf(s['name']),
      ),
    for (final w in results[1]) ('warehouse:${idOf(w)}', sOf(w['name'])),
  ];
}

// -------------------------------- Products ---------------------------------
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, this.ledgerMode = false, this.title});
  final bool ledgerMode;
  final String? title;
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  int _tab = 0;
  int _filter = 0;
  bool _grid = false;
  String _q = '';
  Timer? _debounce;
  late Future<List<J>> _future;

  Future<List<J>> _load() async {
    var rows = asList(
      await state.api.get(
        '/products${queryOf({'type': _tab == 0 ? 'product' : 'service', 'search': _q.isEmpty ? null : _q, 'limit': '300'})}',
      ),
    );
    if (_tab == 0 && _q.isEmpty) {
      final all = asList(await state.api.get('/products?limit=300'));
      final ids = rows.map(idOf).toSet();
      rows = [
        ...rows,
        ...all.where(
          (p) => !ids.contains(idOf(p)) && sOf(p['type']) != 'service',
        ),
      ];
    }
    if (_filter == 1) {
      final soon = DateTime.now().add(const Duration(days: 30));
      rows = rows.where((p) {
        final d = DateTime.tryParse(sOf(p['expireDate']));
        return d != null && d.isBefore(soon);
      }).toList();
    } else if (_filter == 2) {
      rows = rows
          .where(
            (p) =>
                bOf(p['trackStock']) &&
                dOf(p['stockQuantity']) <= dOf(p['lowStockThreshold']),
          )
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

  Future<void> _scan() async {
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;
    setState(() => _q = code);
    _reload();
  }

  Future<void> _openDetail(J p) async {
    if (widget.ledgerMode) {
      await push(context, ProductLedgerScreen(product: p));
      return;
    }
    await detailSheet(
      context,
      title: sOf(p['name'], 'Product'),
      rows: [
        ('Code', sOf(p['code'], sOf(p['sku'], '—'))),
        ('Type', titleCase(sOf(p['type'], 'product'))),
        ('Sale Price', productPriceLabel(p)),
        (
          'Purchase Price',
          money(
            dOf(p['purchasePrice']) != 0
                ? dOf(p['purchasePrice'])
                : dOf(p['costPrice']),
          ),
        ),
        if (dOf(p['dealerPrice']) > 0)
          ('Dealer Price', money(dOf(p['dealerPrice']))),
        if (dOf(p['wholesalePrice']) > 0)
          ('Wholesale Price', money(dOf(p['wholesalePrice']))),
        ('Stock', qtyFmt(dOf(p['stockQuantity']), weight: isWeightProduct(p))),
        if (sOf(p['expireDate']).isNotEmpty)
          ('Expire Date', dateFmt(p['expireDate'])),
        if (sOf(p['rack']).isNotEmpty)
          (
            'Location',
            'Rack ${sOf(p['rack'])} • Row ${sOf(p['row'])} • ${sOf(p['position'])}',
          ),
        if (sOf(p['description']).isNotEmpty)
          ('Description', sOf(p['description'])),
      ],
      actions: [
        FilledButton.icon(
          onPressed: () async {
            Navigator.pop(context);
            final r = await push<bool>(context, ProductForm(existing: p));
            if (r == true) _reload();
          },
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit'),
        ),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.pop(context);
            push(context, ProductLedgerScreen(product: p));
          },
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('Ledger'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            Navigator.pop(context);
            final ok = await confirmDialog(
              context,
              'Delete product?',
              '“${sOf(p['name'])}” will be removed.',
              confirmLabel: 'Delete',
            );
            if (!ok || !mounted) return;
            final done = await runAction(
              context,
              () async => state.api.delete('/products/${idOf(p)}'),
              success: 'Product deleted',
            );
            if (done) _reload();
          },
          icon: const Icon(Icons.delete_outline, color: red),
          label: const Text('Delete', style: TextStyle(color: red)),
        ),
      ],
    );
  }

  Widget _tile(J p) {
    final weight = isWeightProduct(p);
    final low =
        bOf(p['trackStock']) &&
        dOf(p['stockQuantity']) <= dOf(p['lowStockThreshold']);
    return RowCard(
      title: sOf(p['name'], 'Product'),
      subtitle:
          '${sOf(p['code'], sOf(p['sku']))} • ${productPriceLabel(p)}${_tab == 0 ? '\nStock: ${qtyFmt(dOf(p['stockQuantity']), weight: weight)}' : ''}',
      trailing: money(dOf(p['salePrice'])),
      trailingSub: weight ? 'per kg' : null,
      badge: low ? 'Low Stock' : (weight ? 'KG' : null),
      leading: AvatarCircle(
        name: sOf(p['name']),
        icon: _tab == 1
            ? Icons.design_services_outlined
            : Icons.inventory_2_outlined,
      ),
      onTap: () => _openDetail(p),
    );
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title:
        widget.title ??
        (widget.ledgerMode ? 'Products Ledger' : 'Product List'),
    actions: [
      IconButton(
        icon: Icon(_grid ? Icons.view_list_outlined : Icons.grid_view_outlined),
        tooltip: _grid ? 'List view' : 'Grid view',
        onPressed: () => setState(() => _grid = !_grid),
      ),
      PopupMenuButton<String>(
        onSelected: (v) async {
          final page = switch (v) {
            'categories' => const CategoriesScreen(),
            'brands' => const BrandsScreen(),
            'units' => const UnitsScreen(),
            'import' => const ImportProductsScreen(),
            _ => const ExportProductsScreen(),
          };
          await push(context, page);
          _reload();
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'categories', child: Text('Categories')),
          PopupMenuItem(value: 'brands', child: Text('Brands')),
          PopupMenuItem(value: 'units', child: Text('Units')),
          PopupMenuItem(value: 'import', child: Text('Import Products (CSV)')),
          PopupMenuItem(value: 'export', child: Text('Export Products (CSV)')),
        ],
      ),
    ],
    fab: widget.ledgerMode
        ? null
        : FloatingActionButton.extended(
            backgroundColor: primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: Text(_tab == 0 ? 'Add Product' : 'Add Service'),
            onPressed: () async {
              final r = await push<bool>(
                context,
                ProductForm(initialService: _tab == 1),
              );
              if (r == true) _reload();
            },
          ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              ChipTabs(
                labels: const ['Products', 'Services'],
                index: _tab,
                onChanged: (i) {
                  _tab = i;
                  _reload();
                },
              ),
              const SizedBox(height: 10),
              SearchField(
                hint: 'Search product by name or code',
                onChanged: (v) {
                  _q = v;
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 350), _reload);
                },
                suffix: IconButton(
                  icon: const Icon(Icons.qr_code_scanner, color: primary),
                  tooltip: 'Scan barcode',
                  onPressed: _scan,
                ),
              ),
              const SizedBox(height: 10),
              ChipTabs(
                labels: const ['All', 'Expiry', 'Low Stock'],
                index: _filter,
                onChanged: (i) {
                  _filter = i;
                  _reload();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<List<J>>(
            future: _future,
            onRetry: _reload,
            isEmpty: (d) => d.isEmpty,
            emptyMessage: _tab == 0
                ? 'No products found.\nTap Add Product to create one.'
                : 'No services found.\nTap Add Service to create one.',
            emptyIcon: Icons.inventory_2_outlined,
            builder: (rows) => _grid
                ? GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 0.92,
                        ),
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final p = rows[i];
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => _openDetail(p),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AvatarCircle(
                                  name: sOf(p['name']),
                                  size: 48,
                                  icon: Icons.inventory_2_outlined,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  sOf(p['name']),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  productPriceLabel(p),
                                  style: const TextStyle(
                                    color: primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Stock ${qtyFmt(dOf(p['stockQuantity']), weight: isWeightProduct(p))}',
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _tile(rows[i]),
                  ),
          ),
        ),
      ],
    ),
  );
}

// ------------------------------ Product form -------------------------------
class _VariantRow {
  final name = TextEditingController();
  final price = TextEditingController();
}

class _ConversionRow {
  final unit = TextEditingController();
  final factor = TextEditingController();
  final purchase = TextEditingController();
  final sale = TextEditingController();
}

class ProductForm extends StatefulWidget {
  const ProductForm({super.key, this.existing, this.initialService = false});
  final J? existing;
  final bool initialService;
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _purchase = TextEditingController();
  final _sale = TextEditingController();
  final _dealer = TextEditingController();
  final _wholesale = TextEditingController();
  final _onlinePrice = TextEditingController();
  final _qty = TextEditingController();
  final _manufacturer = TextEditingController();
  final _lowStock = TextEditingController(text: '5');
  final _rack = TextEditingController();
  final _row = TextEditingController();
  final _position = TextEditingController();
  final _description = TextEditingController();
  final _duration = TextEditingController();
  final _perHour = TextEditingController();
  final _warranty = TextEditingController();

  bool _service = false;
  bool _sellByWeight = true;
  String _imageUrl = '';
  String? _warehouseId = '';
  String? _unitId;
  String _unitName = 'KG';
  String? _categoryId;
  String? _subcategoryId;
  String? _brandId;
  String? _taxRateId;
  String _taxType = 'exclusive';
  DateTime? _mfgDate;
  DateTime? _expireDate;
  bool _hasVariants = false;
  bool _featured = false;
  bool _trackSerial = false;
  bool _onlineShop = true;
  final _variants = <_VariantRow>[];
  final _conversions = <_ConversionRow>[];

  List<(String, String)> _warehouses = [('', 'InHouse')];
  List<J> _units = [];
  List<J> _categories = [];
  List<J> _brands = [];
  List<J> _taxRates = [];
  bool _saving = false;
  double _existingQty = 0;

  @override
  void initState() {
    super.initState();
    _service = widget.initialService;
    final e = widget.existing;
    if (e != null) {
      _service = sOf(e['type']) == 'service';
      _name.text = sOf(e['name']);
      _code.text = sOf(e['code'], sOf(e['sku']));
      _purchase.text = _num(
        dOf(e['purchasePrice']) != 0
            ? dOf(e['purchasePrice'])
            : dOf(e['costPrice']),
      );
      _sale.text = _num(dOf(e['salePrice']));
      _dealer.text = dOf(e['dealerPrice']) == 0
          ? ''
          : _num(dOf(e['dealerPrice']));
      _wholesale.text = dOf(e['wholesalePrice']) == 0
          ? ''
          : _num(dOf(e['wholesalePrice']));
      _onlinePrice.text = dOf(e['onlinePrice']) == 0
          ? ''
          : _num(dOf(e['onlinePrice']));
      _existingQty = dOf(e['stockQuantity']);
      _qty.text = _num(_existingQty);
      _lowStock.text = _num(dOf(e['lowStockThreshold']));
      _rack.text = sOf(e['rack']);
      _row.text = sOf(e['row']);
      _position.text = sOf(e['position']);
      _description.text = sOf(e['description']);
      _duration.text = dOf(e['durationMinutes']) == 0
          ? ''
          : _num(dOf(e['durationMinutes']));
      _perHour.text = dOf(e['perHourRate']) == 0
          ? ''
          : _num(dOf(e['perHourRate']));
      _warranty.text = dOf(e['warrantyMonths']) == 0
          ? ''
          : _num(dOf(e['warrantyMonths']));
      _sellByWeight = isWeightProduct(e);
      _imageUrl = sOf(e['imageUrl']);
      _warehouseId = sOf(e['warehouseId']);
      _unitId = sOf(e['unitId']).isEmpty ? null : sOf(e['unitId']);
      _categoryId = sOf(e['categoryId']).isEmpty ? null : sOf(e['categoryId']);
      _subcategoryId = sOf(e['subcategoryId']).isEmpty
          ? null
          : sOf(e['subcategoryId']);
      _brandId = sOf(e['brandId']).isEmpty ? null : sOf(e['brandId']);
      _taxRateId = sOf(e['taxRateId']).isEmpty ? null : sOf(e['taxRateId']);
      _taxType = sOf(e['taxType'], 'exclusive');
      _mfgDate = DateTime.tryParse(sOf(e['manufactureDate']));
      _expireDate = DateTime.tryParse(sOf(e['expireDate']));
      _featured = bOf(e['isFeatured']);
      _trackSerial = bOf(e['trackSerial']);
      _onlineShop = e['onlineShop'] != false;
      final vars = asList(e['variants']);
      _hasVariants = vars.isNotEmpty;
      for (final v in vars) {
        _variants.add(
          _VariantRow()
            ..name.text = sOf(v['name'])
            ..price.text = _num(dOf(v['salePrice'])),
        );
      }
    }
    _loadLookups();
  }

  String _num(double v) =>
      v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  Future<void> _loadLookups() async {
    final results = await Future.wait([
      warehouseOptions(),
      state.api.listOrEmpty('/units'),
      state.api.listOrEmpty('/categories'),
      state.api.listOrEmpty('/brands'),
      state.api.listOrEmpty('/tax-rates'),
    ]);
    if (!mounted) return;
    setState(() {
      _warehouses = results[0] as List<(String, String)>;
      _units = results[1] as List<J>;
      _categories = results[2] as List<J>;
      _brands = results[3] as List<J>;
      _taxRates = results[4] as List<J>;
      if (_unitId != null) {
        final u = _units.where((u) => idOf(u) == _unitId).firstOrNull;
        if (u != null) _unitName = sOf(u['name']);
      }
    });
  }

  double get _margin {
    final sale = double.tryParse(_sale.text.trim()) ?? 0;
    final purchase = double.tryParse(_purchase.text.trim()) ?? 0;
    if (sale <= 0) return 0;
    return (sale - purchase) / sale * 100;
  }

  Future<String?> _quickAdd(String path, String label) async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Add $label'),
        content: TextField(
          controller: c,
          decoration: InputDecoration(labelText: '$label Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return null;
    try {
      final res = await state.api.post(path, {'name': name});
      await _loadLookups();
      return idOf(asMap(unwrap(res)));
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
      return null;
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      var brandId = _brandId;
      if (brandId == null && _manufacturer.text.trim().isNotEmpty) {
        final existing = _brands
            .where(
              (b) =>
                  sOf(b['name']).toLowerCase() ==
                  _manufacturer.text.trim().toLowerCase(),
            )
            .firstOrNull;
        if (existing != null) {
          brandId = idOf(existing);
        } else {
          final res = await state.api.post('/brands', {
            'name': _manufacturer.text.trim(),
          });
          brandId = idOf(asMap(unwrap(res)));
        }
      }
      final taxRate = _taxRates.where((t) => idOf(t) == _taxRateId).firstOrNull;
      final payload = <String, dynamic>{
        'name': _name.text.trim(),
        'code': _code.text.trim(),
        'barcode': _code.text.trim(),
        'type': _service ? 'service' : 'product',
        'purchasePrice': double.tryParse(_purchase.text.trim()) ?? 0,
        'costPrice': double.tryParse(_purchase.text.trim()) ?? 0,
        'salePrice': double.tryParse(_sale.text.trim()) ?? 0,
        'dealerPrice': double.tryParse(_dealer.text.trim()) ?? 0,
        'wholesalePrice': double.tryParse(_wholesale.text.trim()) ?? 0,
        'onlinePrice': double.tryParse(_onlinePrice.text.trim()) ?? 0,
        'sellByWeight': !_service && _sellByWeight,
        'unitType': _service ? 'unit' : (_sellByWeight ? 'kg' : 'unit'),
        if (_unitId != null) 'unitId': _unitId,
        if (_categoryId != null) 'categoryId': _categoryId,
        if (_subcategoryId != null) 'subcategoryId': _subcategoryId,
        if (brandId != null && brandId.isNotEmpty) 'brandId': brandId,
        if (_taxRateId != null) 'taxRateId': _taxRateId,
        'taxRateBps': taxRate == null
            ? 0
            : (dOf(taxRate['ratePercent']) * 100).round(),
        'taxType': _taxType,
        'trackStock': !_service,
        'lowStockThreshold': double.tryParse(_lowStock.text.trim()) ?? 5,
        'imageUrl': _imageUrl,
        'isFeatured': _featured,
        'trackSerial': _trackSerial,
        'onlineShop': _onlineShop,
        'rack': _rack.text.trim(),
        'row': _row.text.trim(),
        'position': _position.text.trim(),
        if (_mfgDate != null) 'manufactureDate': isoDate(_mfgDate!),
        if (_expireDate != null) 'expireDate': isoDate(_expireDate!),
        'description': _description.text.trim(),
        'warrantyMonths': double.tryParse(_warranty.text.trim()) ?? 0,
        if (_service)
          'durationMinutes': double.tryParse(_duration.text.trim()) ?? 0,
        if (_service) 'perHourRate': double.tryParse(_perHour.text.trim()) ?? 0,
        if (_warehouseId != null && _warehouseId!.isNotEmpty)
          'warehouseId': _warehouseId,
        'variants': _hasVariants
            ? [
                for (final v in _variants)
                  if (v.name.text.trim().isNotEmpty)
                    {
                      'name': v.name.text.trim(),
                      'salePrice': double.tryParse(v.price.text.trim()) ?? 0,
                    },
              ]
            : [],
      };
      J saved;
      if (widget.existing != null) {
        saved = asMap(
          unwrap(
            await state.api.patch(
              '/products/${idOf(widget.existing!)}',
              payload,
            ),
          ),
        );
      } else {
        saved = asMap(unwrap(await state.api.post('/products', payload)));
      }
      // Opening / adjusted quantity (decimal KG supported).
      if (!_service) {
        final qty = double.tryParse(_qty.text.trim()) ?? 0;
        final delta = widget.existing == null ? qty : qty - _existingQty;
        if (delta != 0) {
          await state.api.post('/stock/adjustments', {
            'productId': idOf(saved),
            'quantity': delta.abs(),
            'direction': delta >= 0 ? 'in' : 'out',
            if (_warehouseId != null && _warehouseId!.isNotEmpty)
              'warehouseId': _warehouseId,
            'reason': widget.existing == null
                ? 'Opening stock'
                : 'Quantity edited on product form',
          });
        }
      }
      // Unit conversions are stored on the selected unit.
      final conversions = [
        for (final c in _conversions)
          if (c.unit.text.trim().isNotEmpty)
            {
              'unitName': c.unit.text.trim(),
              'factor': double.tryParse(c.factor.text.trim()) ?? 1,
              'purchasePrice': double.tryParse(c.purchase.text.trim()) ?? 0,
              'salePrice': double.tryParse(c.sale.text.trim()) ?? 0,
            },
      ];
      if (conversions.isNotEmpty && _unitId != null) {
        await state.api.patch('/units/$_unitId', {'conversions': conversions});
      }
    }, success: _service ? 'Service saved' : 'Product saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  Widget _lookupField({
    required String label,
    required String? value,
    required List<J> rows,
    required ValueChanged<String?> onChanged,
    String? addPath,
    String? addLabel,
    String Function(J)? labelOf,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: DropField<String>(
          label: label,
          value: value,
          hint: 'Select $label',
          items: dropItems([
            for (final r in rows) (idOf(r), labelOf?.call(r) ?? sOf(r['name'])),
          ]),
          onChanged: onChanged,
        ),
      ),
      if (addPath != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 14, left: 8),
          child: IconButton.filledTonal(
            tooltip: 'Quick add $label',
            icon: const Icon(Icons.add),
            onPressed: () async {
              final id = await _quickAdd(addPath, addLabel ?? label);
              if (id != null) onChanged(id);
            },
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final subcategories = _categories
        .where((c) => sOf(c['parentId']) == (_categoryId ?? ''))
        .toList();
    final topCategories = _categories
        .where((c) => sOf(c['parentId']).isEmpty)
        .toList();
    return FormScaffold(
      title: widget.existing != null
          ? 'Update ${_service ? 'Service' : 'Product'}'
          : 'Add ${_service ? 'Service' : 'Product'}',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              label: Text('Products'),
              icon: Icon(Icons.inventory_2_outlined),
            ),
            ButtonSegment(
              value: true,
              label: Text('Service'),
              icon: Icon(Icons.design_services_outlined),
            ),
          ],
          selected: {_service},
          onSelectionChanged: (s) => setState(() => _service = s.first),
        ),
        const SizedBox(height: 16),
        PhotoPlaceholder(
          label: 'Add Photo',
          url: _imageUrl,
          onChanged: (v) => setState(() => _imageUrl = v),
        ),
        akField(
          _name,
          _service ? 'Service Name' : 'Product Name',
          required: true,
        ),
        if (!_service)
          DropField<String>(
            label: 'Warehouse',
            value: _warehouseId ?? '',
            items: dropItems(_warehouses),
            onChanged: (v) => setState(() => _warehouseId = v),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: akField(
                _code,
                'Code',
                required: true,
                hint: 'Enter code or scan',
                icon: Icons.qr_code_2,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 14, left: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Scan barcode',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: () async {
                      final code = await scanBarcode(context);
                      if (code != null) setState(() => _code.text = code);
                    },
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Generate code',
                    icon: const Icon(Icons.autorenew),
                    onPressed: () => setState(
                      () => _code.text =
                          'AK${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}${math.Random().nextInt(90) + 10}',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (!_service)
          SwitchRow(
            label: 'Sell by weight (KG)',
            subtitle: 'Price per KG, decimal quantity like 0.25 kg / 250 g',
            value: _sellByWeight,
            onChanged: (v) => setState(() {
              _sellByWeight = v;
              _unitName = v ? 'KG' : 'PIECES';
            }),
          ),
        if (_service) ...[
          numField(_duration, 'Duration (minutes)', required: true),
          numField(_perHour, 'Per Hour Charge'),
        ],
        Row(
          children: [
            Expanded(
              child: numField(
                _purchase,
                _service ? 'Service Cost' : 'Purchase Price',
                required: true,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: numField(
                _sale,
                'Sale Price',
                required: true,
                hint: _sellByWeight && !_service ? 'per KG' : '0',
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(child: numField(_dealer, 'Dealer Price')),
            const SizedBox(width: 12),
            Expanded(child: numField(_wholesale, 'WholeSale Price')),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.percent, color: primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Margin: ${_margin.toStringAsFixed(1)}%',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  _taxType == 'exclusive'
                      ? 'Exc. Tax'
                      : (_taxType == 'inclusive' ? 'Inc. Tax' : 'No Tax'),
                  style: const TextStyle(
                    color: muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (!_service)
          Row(
            children: [
              Expanded(
                child: numField(
                  _qty,
                  _sellByWeight ? 'Qty (KG)' : 'Qty',
                  required: true,
                  hint: _sellByWeight ? 'e.g. 12.5' : '0',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _lookupField(
                  label: 'Select Unit',
                  value: _unitId,
                  rows: _units,
                  addPath: '/units',
                  addLabel: 'Unit',
                  labelOf: (u) =>
                      '${sOf(u['name'])}${sOf(u['shortName']).isEmpty ? '' : ' (${sOf(u['shortName'])})'}',
                  onChanged: (v) => setState(() {
                    _unitId = v;
                    final u = _units.where((u) => idOf(u) == v).firstOrNull;
                    if (u != null) {
                      _unitName = sOf(u['name']);
                      if (bOf(u['isWeight']) ||
                          _unitName.toLowerCase().contains('kg')) {
                        _sellByWeight = true;
                      }
                    }
                  }),
                ),
              ),
            ],
          ),
        if (!_service)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Unit: $_unitName${_sellByWeight ? ' — weight selling on' : ''}',
              style: const TextStyle(color: muted, fontSize: 12.5),
            ),
          ),
        _lookupField(
          label: 'Category',
          value: _categoryId,
          rows: topCategories.isEmpty ? _categories : topCategories,
          addPath: '/categories',
          addLabel: 'Category',
          onChanged: (v) => setState(() {
            _categoryId = v;
            _subcategoryId = null;
          }),
        ),
        if (!_service)
          _lookupField(
            label: 'Sub-category',
            value: _subcategoryId,
            rows: subcategories,
            onChanged: (v) => setState(() => _subcategoryId = v),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: _lookupField(
                label: 'Select Tax',
                value: _taxRateId,
                rows: _taxRates,
                labelOf: (t) => '${sOf(t['name'])} (${dOf(t['ratePercent'])}%)',
                onChanged: (v) => setState(() => _taxRateId = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropField<String>(
                label: 'Tax Type',
                value: _taxType,
                items: dropItems(const [
                  ('exclusive', 'Exclusive'),
                  ('inclusive', 'Inclusive'),
                  ('none', 'No Tax'),
                ]),
                onChanged: (v) => setState(() => _taxType = v ?? 'exclusive'),
              ),
            ),
          ],
        ),
        if (!_service) ...[
          akField(_manufacturer, 'Manufacturer'),
          _lookupField(
            label: 'Brand',
            value: _brandId,
            rows: _brands,
            addPath: '/brands',
            addLabel: 'Brand',
            onChanged: (v) => setState(() => _brandId = v),
          ),
          Row(
            children: [
              Expanded(
                child: DateField(
                  label: 'Manufacture Date',
                  value: _mfgDate,
                  onChanged: (d) => setState(() => _mfgDate = d),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DateField(
                  label: 'Expire Date',
                  value: _expireDate,
                  onChanged: (d) => setState(() => _expireDate = d),
                ),
              ),
            ],
          ),
          SwitchRow(
            label: 'Has Variants?',
            value: _hasVariants,
            onChanged: (v) => setState(() {
              _hasVariants = v;
              if (v && _variants.isEmpty) _variants.add(_VariantRow());
            }),
          ),
          if (_hasVariants) ...[
            for (var i = 0; i < _variants.length; i++)
              Row(
                children: [
                  Expanded(
                    child: akField(_variants[i].name, 'Variant ${i + 1} Name'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: numField(_variants[i].price, 'Variant Price'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, color: red),
                    onPressed: () => setState(() => _variants.removeAt(i)),
                  ),
                ],
              ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _variants.add(_VariantRow())),
              icon: const Icon(Icons.add),
              label: const Text('Add Variant'),
            ),
            const SizedBox(height: 12),
          ],
          SwitchRow(
            label: 'Mark as Featured Product',
            value: _featured,
            onChanged: (v) => setState(() => _featured = v),
          ),
          SwitchRow(
            label: 'Enable Serial Number',
            value: _trackSerial,
            onChanged: (v) => setState(() => _trackSerial = v),
          ),
          numField(_lowStock, 'Low Stock Alert'),
        ],
        SwitchRow(
          label: 'Show in Online Shop',
          value: _onlineShop,
          onChanged: (v) => setState(() => _onlineShop = v),
        ),
        if (_onlineShop) numField(_onlinePrice, 'Online Price (Optional)'),
        if (!_service) ...[
          Row(
            children: [
              Expanded(child: akField(_rack, 'Rack')),
              const SizedBox(width: 10),
              Expanded(child: akField(_row, 'Row')),
              const SizedBox(width: 10),
              Expanded(child: akField(_position, 'Position')),
            ],
          ),
          const SectionTitle('Unit Conversions'),
          for (var i = 0; i < _conversions.length; i++) ...[
            Row(
              children: [
                Expanded(
                  child: akField(_conversions[i].unit, 'Unit (e.g. Gram)'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: numField(_conversions[i].factor, 'Factor (of KG)'),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline, color: red),
                  onPressed: () => setState(() => _conversions.removeAt(i)),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: numField(_conversions[i].purchase, 'Purchase / unit'),
                ),
                const SizedBox(width: 10),
                Expanded(child: numField(_conversions[i].sale, 'Sale / unit')),
              ],
            ),
          ],
          OutlinedButton.icon(
            onPressed: () => setState(() => _conversions.add(_ConversionRow())),
            icon: const Icon(Icons.add),
            label: const Text('Add Unit Conversion'),
          ),
          const SizedBox(height: 6),
          const Text(
            'Conversions save on the selected unit (e.g. Gram = 0.001 of KG).',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          numField(_warranty, 'Warranty (months, Optional)'),
        ],
        akField(
          _description,
          _service ? 'Work Description' : 'Product Description',
          maxLines: 3,
        ),
      ],
    );
  }
}

// --------------------------------- My Stock --------------------------------
class MyStockScreen extends StatefulWidget {
  const MyStockScreen({super.key});
  @override
  State<MyStockScreen> createState() => _MyStockScreenState();
}

class _MyStockScreenState extends State<MyStockScreen> {
  String? _warehouseId; // null = all, '' = InHouse
  String _q = '';
  late Future<(List<J>, List<J>)> _future;

  Future<(List<J>, List<J>)> _load() async {
    final results = await Future.wait([
      state.api.get('/stock').then(asList),
      state.api.listOrEmpty('/warehouses'),
    ]);
    return (results[0], results[1]);
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'My Stock',
    body: AsyncView<(List<J>, List<J>)>(
      future: _future,
      onRetry: _reload,
      builder: (data) {
        final (rows, warehouses) = data;
        double qtyOf(J r) {
          if (_warehouseId == null) return dOf(r['quantity']);
          final levels = asList(r['levels']);
          if (_warehouseId!.isEmpty) {
            return levels
                .where((l) => sOf(l['locationType']) == 'store')
                .fold<double>(0, (a, l) => a + dOf(l['quantity']));
          }
          return levels
              .where((l) => sOf(l['locationId']) == _warehouseId)
              .fold<double>(0, (a, l) => a + dOf(l['quantity']));
        }

        final filtered = rows.where((r) {
          final p = asMap(r['product']);
          return _q.isEmpty ||
              '${sOf(p['name'])} ${sOf(p['code'])}'.toLowerCase().contains(_q);
        }).toList();
        final totalQty = filtered.fold<double>(0, (a, r) => a + qtyOf(r));
        double value(String field) => filtered.fold<double>(
          0,
          (a, r) => a + qtyOf(r) * dOf(asMap(r['product'])[field]),
        );
        final cards = <(String, String, IconData, Color)>[
          (
            'Total Products',
            '${filtered.length}',
            Icons.inventory_2_outlined,
            primary,
          ),
          ('Total Quantity', qtyFmt(totalQty), Icons.scale_outlined, purple),
          (
            'Purchase Value',
            money(value('costPrice')),
            Icons.shopping_cart_outlined,
            amber,
          ),
          ('Sale Value', money(value('salePrice')), Icons.sell_outlined, green),
          (
            'Wholesale Value',
            money(value('wholesalePrice')),
            Icons.storefront_outlined,
            const Color(0xFF0EA5A4),
          ),
          (
            'Dealer Value',
            money(value('dealerPrice')),
            Icons.handshake_outlined,
            const Color(0xFFEC4899),
          ),
        ];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.55,
              ),
              itemCount: cards.length,
              itemBuilder: (_, i) => StatMini(
                label: cards[i].$1,
                value: cards[i].$2,
                icon: cards[i].$3,
                color: cards[i].$4,
              ),
            ),
            const SizedBox(height: 14),
            ChipTabs(
              labels: [
                'All Warehouses',
                'InHouse',
                for (final w in warehouses) sOf(w['name']),
              ],
              index: _warehouseId == null
                  ? 0
                  : _warehouseId!.isEmpty
                  ? 1
                  : 2 + warehouses.indexWhere((w) => idOf(w) == _warehouseId),
              onChanged: (i) => setState(() {
                _warehouseId = i == 0
                    ? null
                    : (i == 1 ? '' : idOf(warehouses[i - 2]));
              }),
            ),
            const SizedBox(height: 10),
            SearchField(
              hint: 'Search stock by name or code',
              onChanged: (v) => setState(() => _q = v.toLowerCase()),
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              const SizedBox(
                height: 220,
                child: EmptyView(
                  message: 'No stock yet. Add products with quantity.',
                  icon: Icons.inventory_2_outlined,
                ),
              ),
            for (final r in filtered)
              Builder(
                builder: (context) {
                  final p = asMap(r['product']);
                  final qty = qtyOf(r);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: RowCard(
                      title: sOf(p['name'], 'Product'),
                      subtitle:
                          '${sOf(p['code'])} • ${productPriceLabel(p)} • Value ${money(qty * dOf(p['costPrice']))}',
                      trailing: qtyFmt(qty, weight: isWeightProduct(p)),
                      trailingSub: 'In stock',
                      badge: bOf(r['lowStock']) ? 'Low Stock' : null,
                      leading: AvatarCircle(
                        name: sOf(p['name']),
                        icon: Icons.inventory_2_outlined,
                      ),
                      onTap: () =>
                          push(context, ProductLedgerScreen(product: p)),
                    ),
                  );
                },
              ),
          ],
        );
      },
    ),
  );
}

// ------------------------------- Warehouse ---------------------------------
class WarehouseScreen extends StatefulWidget {
  const WarehouseScreen({super.key});
  @override
  State<WarehouseScreen> createState() => _WarehouseScreenState();
}

class _WarehouseScreenState extends State<WarehouseScreen> {
  late Future<(List<J>, List<J>)> _future;
  Future<(List<J>, List<J>)> _load() async {
    final results = await Future.wait([
      state.api.listOrEmpty('/stores'),
      state.api.listOrEmpty('/warehouses'),
    ]);
    return (results[0], results[1]);
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _addSheet([J? existing]) async {
    final name = TextEditingController(text: sOf(existing?['name']));
    final address = TextEditingController(text: sOf(existing?['address']));
    final phone = TextEditingController(text: sOf(existing?['phone']));
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  existing == null ? 'Add Warehouse' : 'Edit Warehouse',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                akField(name, 'Warehouse Name', required: true),
                akField(address, 'Address', maxLines: 2),
                akField(phone, 'Phone', keyboard: TextInputType.phone),
                FilledButton.icon(
                  onPressed: () async {
                    if (name.text.trim().isEmpty) {
                      snack(ctx, 'Warehouse name is required', error: true);
                      return;
                    }
                    final payload = {
                      'name': name.text.trim(),
                      'address': address.text.trim(),
                      'phone': phone.text.trim(),
                    };
                    final ok = await runAction(ctx, () async {
                      if (existing != null) {
                        await state.api.patch(
                          '/warehouses/${idOf(existing)}',
                          payload,
                        );
                      } else {
                        await state.api.post('/warehouses', payload);
                      }
                    }, success: 'Warehouse saved');
                    if (ok && ctx.mounted) Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.check),
                  label: const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (done == true) _reload();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Warehouse List',
    fab: FloatingActionButton(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      onPressed: () => _addSheet(),
      child: const Icon(Icons.add),
    ),
    body: AsyncView<(List<J>, List<J>)>(
      future: _future,
      onRetry: _reload,
      builder: (data) {
        final (stores, warehouses) = data;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
          children: [
            for (final s in stores)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RowCard(
                  title: bOf(s['isDefault']) ? 'InHouse' : sOf(s['name']),
                  subtitle:
                      '${sOf(s['name'])}${sOf(s['address']).isEmpty ? '' : ' • ${sOf(s['address'])}'}',
                  badge: 'Default',
                  leading: const IconBadge(
                    icon: Icons.storefront_outlined,
                    color: primary,
                  ),
                ),
              ),
            if (warehouses.isEmpty)
              const SizedBox(
                height: 200,
                child: EmptyView(
                  message:
                      'No extra warehouses yet.\nTap + to add a warehouse.',
                  icon: Icons.warehouse_outlined,
                ),
              ),
            for (final w in warehouses)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RowCard(
                  title: sOf(w['name'], 'Warehouse'),
                  subtitle:
                      '${sOf(w['address'])}${sOf(w['phone']).isEmpty ? '' : ' • ${sOf(w['phone'])}'}',
                  leading: const IconBadge(
                    icon: Icons.warehouse_outlined,
                    color: purple,
                  ),
                  onTap: () => _addSheet(w),
                  onLongPress: () async {
                    final ok = await confirmDialog(
                      context,
                      'Delete warehouse?',
                      'Stock in this warehouse must be moved first.',
                      confirmLabel: 'Delete',
                    );
                    if (!ok || !context.mounted) return;
                    final done = await runAction(
                      context,
                      () async => state.api.delete('/warehouses/${idOf(w)}'),
                      success: 'Warehouse deleted',
                    );
                    if (done) _reload();
                  },
                ),
              ),
            const Text(
              'Tap to edit • Long-press to delete',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 11.5),
            ),
          ],
        );
      },
    ),
  );
}

// --------------------------------- Damage ----------------------------------
class DamageScreen extends StatefulWidget {
  const DamageScreen({super.key});
  @override
  State<DamageScreen> createState() => _DamageScreenState();
}

class _DamageScreenState extends State<DamageScreen> {
  int _tab = 0;
  PeriodSelection _period = PeriodSelection(Period.all);
  late Future<List<J>> _future;
  static const _statuses = ['pending', 'approved', 'rejected'];

  Future<List<J>> _load() async => asList(
    await state.api.get(
      '/damage${queryOf({'status': _statuses[_tab], ..._period.params, 'limit': '300'})}',
    ),
  );
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _setStatus(J row, String status) async {
    final done = await runAction(
      context,
      () async =>
          state.api.patch('/damage/${idOf(row)}/status', {'status': status}),
      success: 'Damage ${titleCase(status)}',
    );
    if (done) _reload();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Damage List',
    fab: FloatingActionButton.extended(
      backgroundColor: red,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add),
      label: const Text('Create Damage Report'),
      onPressed: () async {
        final r = await push<bool>(context, const DamageForm());
        if (r == true) _reload();
      },
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              ChipTabs(
                labels: const ['Pending', 'Approved', 'Rejected'],
                index: _tab,
                onChanged: (i) {
                  _tab = i;
                  _reload();
                },
              ),
              const SizedBox(height: 10),
              PeriodFilter(
                selection: _period,
                onChanged: (p) {
                  _period = p;
                  _reload();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<List<J>>(
            future: _future,
            onRetry: _reload,
            builder: (rows) {
              final totalValue = rows.fold<double>(
                0,
                (a, r) => a + dOf(r['value']),
              );
              final reasons = <String, int>{};
              for (final r in rows) {
                final reason = sOf(r['reason'], 'Other');
                reasons[reason] = (reasons[reason] ?? 0) + 1;
              }
              final mostCommon = reasons.entries.isEmpty
                  ? '—'
                  : (reasons.entries.toList()
                          ..sort((a, b) => b.value.compareTo(a.value)))
                        .first
                        .key;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                children: [
                  const SectionTitle('Dashboard Summary'),
                  Row(
                    children: [
                      Expanded(
                        child: StatMini(
                          label: '${titleCase(_statuses[_tab])} Reports',
                          value: '${rows.length}',
                          icon: Icons.report_problem_outlined,
                          color: red,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatMini(
                          label: 'Damage Value',
                          value: money(totalValue),
                          icon: Icons.money_off_outlined,
                          color: amber,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  StatMini(
                    label: 'Most Common Reason',
                    value: mostCommon,
                    icon: Icons.info_outline,
                    color: purple,
                  ),
                  const SizedBox(height: 14),
                  if (rows.isEmpty)
                    const SizedBox(
                      height: 220,
                      child: EmptyView(
                        message: 'No damage reports here.',
                        icon: Icons.report_problem_outlined,
                      ),
                    ),
                  for (final r in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RowCard(
                        title: sOf(r['productName'], 'Product'),
                        subtitle:
                            'Qty ${qtyFmt(dOf(r['qty']))} • ${sOf(r['reason'])} • ${dateFmt(r['date'])}${sOf(r['note']).isEmpty ? '' : '\n${sOf(r['note'])}'}',
                        trailing: money(dOf(r['value'])),
                        trailingSub: titleCase(sOf(r['status'], 'pending')),
                        trailingColor: red,
                        leading: const IconBadge(
                          icon: Icons.broken_image_outlined,
                          color: red,
                        ),
                        onTap: () => detailSheet(
                          context,
                          title: sOf(r['productName'], 'Damage'),
                          rows: [
                            ('Quantity', qtyFmt(dOf(r['qty']))),
                            ('Value', money(dOf(r['value']))),
                            ('Reason', sOf(r['reason'], '—')),
                            ('Status', titleCase(sOf(r['status'], 'pending'))),
                            ('Date', dateFmt(r['date'])),
                            if (sOf(r['note']).isNotEmpty)
                              ('Note', sOf(r['note'])),
                          ],
                          actions: [
                            if (sOf(r['status']) != 'approved')
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: green,
                                ),
                                onPressed: () {
                                  Navigator.pop(context);
                                  _setStatus(r, 'approved');
                                },
                                icon: const Icon(Icons.check),
                                label: const Text('Approve (deduct stock)'),
                              ),
                            if (sOf(r['status']) != 'rejected')
                              OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.pop(context);
                                  _setStatus(r, 'rejected');
                                },
                                icon: const Icon(Icons.close, color: red),
                                label: const Text(
                                  'Reject',
                                  style: TextStyle(color: red),
                                ),
                              ),
                            if (sOf(r['status']) != 'pending')
                              OutlinedButton(
                                onPressed: () {
                                  Navigator.pop(context);
                                  _setStatus(r, 'pending');
                                },
                                child: const Text('Back to Pending'),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

class DamageForm extends StatefulWidget {
  const DamageForm({super.key});
  @override
  State<DamageForm> createState() => _DamageFormState();
}

class _DamageFormState extends State<DamageForm> {
  final _formKey = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  final _note = TextEditingController();
  J? _product;
  String? _warehouseId = '';
  List<(String, String)> _warehouses = [('', 'InHouse')];
  String _photoUrl = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    warehouseOptions().then((w) {
      if (mounted) setState(() => _warehouses = w);
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_product == null) {
      snack(context, 'Select a product', error: true);
      return;
    }
    final qty = double.tryParse(_qty.text.trim()) ?? 0;
    if (qty <= 0) {
      snack(context, 'Enter a valid quantity', error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      await state.api.post('/damage', {
        'productId': idOf(_product!),
        'qty': qty,
        if (_warehouseId != null && _warehouseId!.isNotEmpty)
          'warehouseId': _warehouseId,
        'reason': _reason.text.trim(),
        'note': _note.text.trim(),
        'photoUrl': _photoUrl,
      });
    }, success: 'Damage report created (pending approval)');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Create Damage Report',
    formKey: _formKey,
    saving: _saving,
    onSave: _save,
    children: [
      const FieldLabel('Select Product', required: true),
      OutlinedButton.icon(
        onPressed: () async {
          final p = await chooseProduct(context, title: 'Select Product');
          if (p != null) setState(() => _product = p);
        },
        icon: const Icon(Icons.inventory_2_outlined),
        label: Text(
          _product == null
              ? 'Select Product'
              : '${sOf(_product!['name'])} • Stock ${qtyFmt(dOf(_product!['stockQuantity']), weight: isWeightProduct(_product!))}',
        ),
      ),
      const SizedBox(height: 14),
      numField(
        _qty,
        _product != null && isWeightProduct(_product!) ? 'Qty (KG)' : 'Qty',
        required: true,
        hint: 'e.g. 0.5',
      ),
      DropField<String>(
        label: 'Warehouse',
        value: _warehouseId ?? '',
        items: dropItems(_warehouses),
        onChanged: (v) => setState(() => _warehouseId = v),
      ),
      akField(
        _reason,
        'Reason',
        required: true,
        hint: 'e.g. Water damage, Broken',
      ),
      PhotoPlaceholder(
        label: 'Damage Photo (Optional)',
        url: _photoUrl,
        height: 90,
        onChanged: (v) => setState(() => _photoUrl = v),
      ),
      akField(_note, 'Note (Optional)', maxLines: 2),
    ],
  );
}

// --------------------------- Stock adjustment ------------------------------
class StockAdjustmentScreen extends StatefulWidget {
  const StockAdjustmentScreen({super.key});
  @override
  State<StockAdjustmentScreen> createState() => _StockAdjustmentScreenState();
}

class _StockAdjustmentScreenState extends State<StockAdjustmentScreen> {
  int _filter = 0; // all, in, out
  late Future<List<J>> _future;
  Future<List<J>> _load() async =>
      asList(await state.api.get('/stock/adjustments?limit=300'));
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Stock Adjustment',
    actions: [
      IconButton(
        icon: const Icon(Icons.print_outlined),
        tooltip: 'Copy adjustment summary',
        onPressed: () async {
          final rows = await _future;
          final lines = [
            'Date,Product,Type,Qty,Reason',
            for (final r in rows)
              '${dateFmt(r['date'])},${sOf(r['productName'])},${sOf(r['direction'])},${dOf(r['quantity'])},${sOf(r['reason'])}',
          ];
          if (context.mounted) {
            copyText(context, lines.join('\n'), 'Adjustment summary CSV');
          }
        },
      ),
    ],
    fab: FloatingActionButton.extended(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add),
      label: const Text('New Adjustment'),
      onPressed: () async {
        final r = await push<bool>(context, const StockAdjustmentForm());
        if (r == true) _reload();
      },
    ),
    body: AsyncView<List<J>>(
      future: _future,
      onRetry: _reload,
      builder: (rows) {
        final inQty = rows
            .where((r) => sOf(r['direction']) == 'in')
            .fold<double>(0, (a, r) => a + dOf(r['quantity']));
        final outQty = rows
            .where((r) => sOf(r['direction']) == 'out')
            .fold<double>(0, (a, r) => a + dOf(r['quantity']));
        final filtered = switch (_filter) {
          1 => rows.where((r) => sOf(r['direction']) == 'in').toList(),
          2 => rows.where((r) => sOf(r['direction']) == 'out').toList(),
          _ => rows,
        };
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
          children: [
            Row(
              children: [
                Expanded(
                  child: StatMini(
                    label: 'Stock IN',
                    value: qtyFmt(inQty),
                    icon: Icons.south_west,
                    color: green,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatMini(
                    label: 'Stock Out',
                    value: qtyFmt(outQty),
                    icon: Icons.north_east,
                    color: red,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatMini(
                    label: 'Net Change',
                    value: qtyFmt(inQty - outQty),
                    icon: Icons.swap_vert,
                    color: purple,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ChipTabs(
              labels: const ['All Type', 'Stock In', 'Stock Out'],
              index: _filter,
              onChanged: (i) => setState(() => _filter = i),
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              const SizedBox(
                height: 220,
                child: EmptyView(
                  message: 'No stock adjustments yet.',
                  icon: Icons.tune_outlined,
                ),
              ),
            for (final r in filtered)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RowCard(
                  title: sOf(r['productName'], 'Product'),
                  subtitle:
                      '${dateFmt(r['date'])} • ${sOf(r['reason'])}${sOf(r['note']).isEmpty ? '' : ' • ${sOf(r['note'])}'}',
                  trailing:
                      '${sOf(r['direction']) == 'in' ? '+' : '-'} ${qtyFmt(dOf(r['quantity']))}',
                  trailingSub: sOf(r['direction']) == 'in'
                      ? 'Stock In'
                      : 'Stock Out',
                  trailingColor: sOf(r['direction']) == 'in' ? green : red,
                  leading: IconBadge(
                    icon: sOf(r['direction']) == 'in'
                        ? Icons.south_west
                        : Icons.north_east,
                    color: sOf(r['direction']) == 'in' ? green : red,
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class StockAdjustmentForm extends StatefulWidget {
  const StockAdjustmentForm({super.key});
  @override
  State<StockAdjustmentForm> createState() => _StockAdjustmentFormState();
}

class _StockAdjustmentFormState extends State<StockAdjustmentForm> {
  final _formKey = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  final _note = TextEditingController();
  J? _product;
  String _direction = 'in';
  String? _warehouseId = '';
  List<(String, String)> _warehouses = [('', 'InHouse')];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    warehouseOptions().then((w) {
      if (mounted) setState(() => _warehouses = w);
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_product == null) {
      snack(context, 'Select a product', error: true);
      return;
    }
    final qty = double.tryParse(_qty.text.trim()) ?? 0;
    if (qty <= 0) {
      snack(context, 'Enter a valid quantity', error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      await state.api.post('/stock/adjustments', {
        'productId': idOf(_product!),
        'quantity': qty,
        'direction': _direction,
        if (_warehouseId != null && _warehouseId!.isNotEmpty)
          'warehouseId': _warehouseId,
        'reason': _reason.text.trim(),
        'note': _note.text.trim(),
      });
    }, success: 'Stock adjusted');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'New Adjustment',
    formKey: _formKey,
    saving: _saving,
    onSave: _save,
    children: [
      const FieldLabel('Select Product', required: true),
      OutlinedButton.icon(
        onPressed: () async {
          final p = await chooseProduct(context, title: 'Select Product');
          if (p != null) setState(() => _product = p);
        },
        icon: const Icon(Icons.inventory_2_outlined),
        label: Text(
          _product == null
              ? 'Select Product'
              : '${sOf(_product!['name'])} • Stock ${qtyFmt(dOf(_product!['stockQuantity']), weight: isWeightProduct(_product!))}',
        ),
      ),
      const SizedBox(height: 14),
      const FieldLabel('Adjustment Type', required: true),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(
            value: 'in',
            label: Text('Stock In'),
            icon: Icon(Icons.south_west),
          ),
          ButtonSegment(
            value: 'out',
            label: Text('Stock Out'),
            icon: Icon(Icons.north_east),
          ),
        ],
        selected: {_direction},
        onSelectionChanged: (s) => setState(() => _direction = s.first),
      ),
      const SizedBox(height: 16),
      numField(
        _qty,
        _product != null && isWeightProduct(_product!) ? 'Qty (KG)' : 'Qty',
        required: true,
        hint: 'e.g. 2.5',
      ),
      DropField<String>(
        label: 'Warehouse',
        value: _warehouseId ?? '',
        items: dropItems(_warehouses),
        onChanged: (v) => setState(() => _warehouseId = v),
      ),
      akField(
        _reason,
        'Reason',
        required: true,
        hint: 'e.g. Opening stock, Correction',
      ),
      akField(_note, 'Note (Optional)', maxLines: 2),
    ],
  );
}

// ----------------------------- Stock transfer ------------------------------
class StockTransferScreen extends StatelessWidget {
  const StockTransferScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Stock Transfer',
    path: '/stock/transfers',
    icon: Icons.swap_horiz_outlined,
    searchHint: 'Search transfers',
    emptyMessage: 'No stock transfers yet.',
    fabLabel: 'Create Transfer',
    canDelete: false,
    tileTitle: (r) => sOf(r['productName'], 'Product'),
    tileSubtitle: (r) =>
        '${dateFmt(r['date'])} • ${titleCase(sOf(r['fromType']))} → ${titleCase(sOf(r['toType']))}${sOf(r['note']).isEmpty ? '' : ' • ${sOf(r['note'])}'}',
    tileTrailing: (r) => qtyFmt(dOf(r['qty'])),
    tileTrailingSub: (r) => 'Transferred',
    formBuilder: (_) => const StockTransferForm(),
    onTap: (r, _) => detailSheet(
      context,
      title: sOf(r['productName'], 'Transfer'),
      rows: [
        ('Quantity', qtyFmt(dOf(r['qty']))),
        ('From', titleCase(sOf(r['fromType']))),
        ('To', titleCase(sOf(r['toType']))),
        ('Date', dateFmt(r['date'])),
        if (sOf(r['note']).isNotEmpty) ('Note', sOf(r['note'])),
      ],
    ),
  );
}

class _TransferLine {
  J? product;
  final qty = TextEditingController();
}

class StockTransferForm extends StatefulWidget {
  const StockTransferForm({super.key});
  @override
  State<StockTransferForm> createState() => _StockTransferFormState();
}

class _StockTransferFormState extends State<StockTransferForm> {
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  bool _otherBusiness = false;
  List<(String, String)> _locations = [];
  String? _from;
  String? _to;
  final _lines = <_TransferLine>[_TransferLine()];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    locationOptions().then((l) {
      if (mounted) {
        setState(() {
          _locations = l;
          if (l.isNotEmpty) _from = l.first.$1;
          if (l.length > 1) _to = l[1].$1;
        });
      }
    });
  }

  (String, String) _split(String v) {
    final parts = v.split(':');
    return (parts[0], parts.length > 1 ? parts[1] : '');
  }

  Future<void> _save() async {
    if (_from == null || _to == null) {
      snack(context, 'Select from and to warehouse', error: true);
      return;
    }
    if (_from == _to) {
      snack(context, 'Source and destination are the same', error: true);
      return;
    }
    final valid = _lines
        .where(
          (l) =>
              l.product != null &&
              (double.tryParse(l.qty.text.trim()) ?? 0) > 0,
        )
        .toList();
    if (valid.isEmpty) {
      snack(context, 'Add at least one product with quantity', error: true);
      return;
    }
    setState(() => _saving = true);
    final (fromType, fromId) = _split(_from!);
    final (toType, toId) = _split(_to!);
    final ok = await runAction(context, () async {
      for (final l in valid) {
        await state.api.post('/stock/transfers', {
          'productId': idOf(l.product!),
          'fromType': fromType,
          'fromId': fromId,
          'toType': toType,
          'toId': toId,
          'qty': double.parse(l.qty.text.trim()),
          'note': _note.text.trim(),
          'date': isoDate(_date),
        });
      }
    }, success: 'Stock transferred');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Create Stock Transfer',
    saving: _saving,
    saveLabel: 'Confirm Transfer',
    onSave: _save,
    children: [
      DateField(
        label: 'Date',
        value: _date,
        onChanged: (d) => setState(() => _date = d ?? _date),
      ),
      SwitchRow(
        label: 'Transfer to another business',
        subtitle:
            'Inter-business transfer is not available yet — transfers stay inside this business.',
        value: _otherBusiness,
        onChanged: (v) {
          if (v) {
            snack(
              context,
              'Transfer to another business is not available yet.',
            );
          }
          setState(() => _otherBusiness = false);
        },
      ),
      DropField<String>(
        label: 'From Warehouse',
        required: true,
        value: _from,
        hint: 'Select source',
        items: dropItems(_locations),
        onChanged: (v) => setState(() => _from = v),
      ),
      DropField<String>(
        label: 'To Warehouse',
        required: true,
        value: _to,
        hint: 'Select destination',
        items: dropItems(_locations),
        onChanged: (v) => setState(() => _to = v),
      ),
      const SectionTitle('Add Products from Source'),
      for (var i = 0; i < _lines.length; i++) ...[
        Row(
          children: [
            Expanded(
              flex: 3,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final p = await chooseProduct(
                    context,
                    title: 'Select Product',
                  );
                  if (p != null) setState(() => _lines[i].product = p);
                },
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(
                  _lines[i].product == null
                      ? 'Select Product'
                      : sOf(_lines[i].product!['name']),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: numField(
                _lines[i].qty,
                _lines[i].product != null && isWeightProduct(_lines[i].product!)
                    ? 'Qty (KG)'
                    : 'Qty',
                required: true,
              ),
            ),
            if (_lines.length > 1)
              IconButton(
                icon: const Icon(Icons.remove_circle_outline, color: red),
                onPressed: () => setState(() => _lines.removeAt(i)),
              ),
          ],
        ),
      ],
      OutlinedButton.icon(
        onPressed: () => setState(() => _lines.add(_TransferLine())),
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
      ),
      const SizedBox(height: 14),
      akField(_note, 'Note (Optional)', maxLines: 2),
    ],
  );
}

// ------------------------------- Tax rates ---------------------------------
class TaxRatesScreen extends StatefulWidget {
  const TaxRatesScreen({super.key});
  @override
  State<TaxRatesScreen> createState() => _TaxRatesScreenState();
}

class _TaxRatesScreenState extends State<TaxRatesScreen> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Tax Rates',
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: ChipTabs(
            labels: const ['Tax Rates', 'Tax Groups'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ),
        Expanded(
          child: _tab == 0
              ? CrudList(
                  embedded: true,
                  title: 'Tax Rates',
                  path: '/tax-rates',
                  icon: Icons.percent_outlined,
                  searchHint: 'Search tax rates',
                  emptyMessage:
                      'No tax rates available. Please add tax rates first.',
                  fabLabel: 'Add Tax Rate',
                  tileTitle: (r) => sOf(r['name'], 'Tax'),
                  tileSubtitle: (r) => 'Tax Rate ${dOf(r['ratePercent'])}%',
                  tileTrailing: (r) => '${dOf(r['ratePercent'])}%',
                  formBuilder: (existing) => GenericForm(
                    title: existing != null ? 'Edit Tax Rate' : 'Add Tax Rate',
                    path: '/tax-rates',
                    existing: existing,
                    specs: const [
                      FSpec(
                        'name',
                        'Tax Rate Name',
                        required: true,
                        hint: 'e.g. GST, Sales Tax',
                      ),
                      FSpec(
                        'ratePercent',
                        'Tax Rate %',
                        type: 'num',
                        required: true,
                        hint: 'e.g. 18',
                      ),
                    ],
                  ),
                )
              : CrudList(
                  embedded: true,
                  title: 'Tax Groups',
                  path: '/tax-groups',
                  icon: Icons.group_work_outlined,
                  searchHint: 'Search tax groups',
                  emptyMessage:
                      'No tax groups yet. Add a group to combine tax rates.',
                  fabLabel: 'Add Tax Group',
                  tileTitle: (r) => sOf(r['name'], 'Group'),
                  tileSubtitle: (r) =>
                      'Total Tax Rate ${dOf(r['totalRatePercent'])}%',
                  tileTrailing: (r) => '${dOf(r['totalRatePercent'])}%',
                  formBuilder: (existing) => TaxGroupForm(existing: existing),
                ),
        ),
      ],
    ),
  );
}

class TaxGroupForm extends StatefulWidget {
  const TaxGroupForm({super.key, this.existing});
  final J? existing;
  @override
  State<TaxGroupForm> createState() => _TaxGroupFormState();
}

class _TaxGroupFormState extends State<TaxGroupForm> {
  final _name = TextEditingController();
  List<J> _rates = [];
  final _selected = <String>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name.text = sOf(widget.existing?['name']);
    final ids = widget.existing?['taxRateIds'];
    if (ids is List) _selected.addAll(ids.map((e) => '$e'));
    state.api.listOrEmpty('/tax-rates').then((r) {
      if (mounted) setState(() => _rates = r);
    });
  }

  double get _total => _rates
      .where((r) => _selected.contains(idOf(r)))
      .fold<double>(0, (a, r) => a + dOf(r['ratePercent']));

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      snack(context, 'Tax group name is required', error: true);
      return;
    }
    if (_selected.isEmpty) {
      snack(context, 'Please select at least one tax rate', error: true);
      return;
    }
    setState(() => _saving = true);
    final payload = {
      'name': _name.text.trim(),
      'taxRateIds': _selected.toList(),
    };
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        await state.api.patch('/tax-groups/${idOf(widget.existing!)}', payload);
      } else {
        await state.api.post('/tax-groups', payload);
      }
    }, success: 'Tax group saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: widget.existing != null ? 'Edit Tax Group' : 'Add Tax Group',
    saving: _saving,
    onSave: _save,
    children: [
      akField(
        _name,
        'Tax Group Name',
        required: true,
        hint: 'e.g. Combined Tax',
      ),
      const FieldLabel('Select Tax Rates', required: true),
      if (_rates.isEmpty)
        const EmptyView(
          message: 'No tax rates available. Please add tax rates first.',
        ),
      for (final r in _rates)
        Card(
          child: CheckboxListTile(
            title: Text(sOf(r['name'])),
            subtitle: Text('${dOf(r['ratePercent'])}%'),
            value: _selected.contains(idOf(r)),
            activeColor: primary,
            onChanged: (v) => setState(() {
              if (v == true) {
                _selected.add(idOf(r));
              } else {
                _selected.remove(idOf(r));
              }
            }),
          ),
        ),
      const SizedBox(height: 12),
      SummaryRow(
        'Total Tax Rate',
        '${_total.toStringAsFixed(2)}%',
        bold: true,
        color: primary,
      ),
    ],
  );
}

// --------------------------------- Barcode ---------------------------------
class BarcodeScreen extends StatefulWidget {
  const BarcodeScreen({super.key});
  @override
  State<BarcodeScreen> createState() => _BarcodeScreenState();
}

class _BarcodeScreenState extends State<BarcodeScreen> {
  String _q = '';
  Timer? _debounce;
  late Future<List<J>> _future;
  final _selected = <String>{};
  String _preset = 'Standard';
  bool _showBusiness = true;
  bool _showName = true;
  bool _showPrice = true;
  bool _showCode = true;
  int _copies = 1;

  Future<List<J>> _load() async => asList(
    await state.api.get(
      '/barcode/labels${queryOf({'search': _q.isEmpty ? null : _q})}',
    ),
  );
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  void _applyPreset(String preset) {
    setState(() {
      _preset = preset;
      switch (preset) {
        case 'Minimal':
          _showBusiness = false;
          _showName = false;
          _showPrice = false;
          _showCode = true;
        case 'Complete':
          _showBusiness = true;
          _showName = true;
          _showPrice = true;
          _showCode = true;
        default:
          _showBusiness = true;
          _showName = true;
          _showPrice = true;
          _showCode = true;
      }
    });
  }

  Widget _label(J r) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_showBusiness)
            Text(
              sOf(r['businessName'], state.businessName),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          if (_showName)
            Text(
              sOf(r['name']),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          const SizedBox(height: 6),
          BarcodeView(code: sOf(r['barcode'], sOf(r['code'])), height: 44),
          if (_showPrice)
            Text(
              '${money(dOf(r['price']))}${bOf(r['sellByWeight']) ? ' / kg' : ''}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: primary,
              ),
            ),
          if (_showCode && sOf(r['code']) != sOf(r['barcode']))
            Text(
              sOf(r['code']),
              style: const TextStyle(color: muted, fontSize: 11),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Generate Barcode',
    body: AsyncView<List<J>>(
      future: _future,
      onRetry: _reload,
      builder: (rows) {
        final chosen = rows
            .where((r) => _selected.contains(sOf(r['productId'])))
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            SearchField(
              hint: 'Search Product',
              onChanged: (v) {
                _q = v;
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), _reload);
              },
              suffix: IconButton(
                icon: const Icon(Icons.qr_code_scanner, color: primary),
                onPressed: () async {
                  final code = await scanBarcode(context);
                  if (code != null) {
                    setState(() => _q = code);
                    _reload();
                  }
                },
              ),
            ),
            const SectionTitle('Barcode Options'),
            const FieldLabel('Presets'),
            ChipTabs(
              labels: const ['Minimal', 'Standard', 'Complete'],
              index: ['Minimal', 'Standard', 'Complete'].indexOf(_preset),
              onChanged: (i) =>
                  _applyPreset(['Minimal', 'Standard', 'Complete'][i]),
            ),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  CheckboxListTile(
                    title: const Text('Business / Site Name'),
                    value: _showBusiness,
                    activeColor: primary,
                    onChanged: (v) =>
                        setState(() => _showBusiness = v ?? false),
                  ),
                  CheckboxListTile(
                    title: const Text('Product Name'),
                    value: _showName,
                    activeColor: primary,
                    onChanged: (v) => setState(() => _showName = v ?? false),
                  ),
                  CheckboxListTile(
                    title: const Text('Price'),
                    value: _showPrice,
                    activeColor: primary,
                    onChanged: (v) => setState(() => _showPrice = v ?? false),
                  ),
                  CheckboxListTile(
                    title: const Text('Code'),
                    value: _showCode,
                    activeColor: primary,
                    onChanged: (v) => setState(() => _showCode = v ?? false),
                  ),
                  ListTile(
                    title: const Text('Copies per label'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => setState(
                            () => _copies = (_copies - 1).clamp(1, 100),
                          ),
                        ),
                        Text(
                          '$_copies',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () => setState(
                            () => _copies = (_copies + 1).clamp(1, 100),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionTitle('Select Products'),
            if (rows.isEmpty)
              const SizedBox(
                height: 180,
                child: EmptyView(
                  message: 'No products found.',
                  icon: Icons.qr_code_2,
                ),
              ),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: CheckboxListTile(
                    title: Text(
                      sOf(r['name']),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${sOf(r['code'])} • ${money(dOf(r['price']))}${bOf(r['sellByWeight']) ? ' / kg' : ''}',
                    ),
                    value: _selected.contains(sOf(r['productId'])),
                    activeColor: primary,
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selected.add(sOf(r['productId']));
                      } else {
                        _selected.remove(sOf(r['productId']));
                      }
                    }),
                  ),
                ),
              ),
            if (chosen.isNotEmpty) ...[
              const SectionTitle('Label Preview'),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.25,
                ),
                itemCount: chosen.length,
                itemBuilder: (_, i) => _label(chosen[i]),
              ),
              const SizedBox(height: 8),
              Text(
                '${chosen.length} product(s) × $_copies copies = ${chosen.length * _copies} labels',
                style: const TextStyle(color: muted),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _selected.clear();
                      _copies = 1;
                      _applyPreset('Standard');
                    }),
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: chosen.isEmpty
                        ? null
                        : () async {
                            // Ensure codes exist server-side, then share label sheet.
                            for (final r in chosen) {
                              if (sOf(r['barcode']).isEmpty) {
                                await state.api.post('/barcode/generate', {
                                  'productId': sOf(r['productId']),
                                });
                              }
                            }
                            final lines = <String>[
                              'AK Traders — Barcode Labels ($_preset, $_copies copies each)',
                              for (final r in chosen) ...[
                                if (_showBusiness)
                                  sOf(r['businessName'], state.businessName),
                                if (_showName) sOf(r['name']),
                                'Code: ${sOf(r['barcode'], sOf(r['code']))}',
                                if (_showPrice)
                                  'Price: ${money(dOf(r['price']))}${bOf(r['sellByWeight']) ? ' / kg' : ''}',
                                '---',
                              ],
                            ];
                            if (context.mounted) {
                              await copyText(
                                context,
                                lines.join('\n'),
                                'Label sheet',
                              );
                              if (!context.mounted) return;
                              await infoDialog(
                                context,
                                'Download PDF',
                                'PDF label printing needs a connected printer setup. '
                                    'The label sheet text has been copied — paste it anywhere to share or print. '
                                    'Label preview above shows exactly what will print.',
                              );
                            }
                          },
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Download PDF'),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

// ----------------------------- Product ledger ------------------------------
class ProductLedgerScreen extends StatefulWidget {
  const ProductLedgerScreen({super.key, required this.product});
  final J product;
  @override
  State<ProductLedgerScreen> createState() => _ProductLedgerScreenState();
}

class _ProductLedgerScreenState extends State<ProductLedgerScreen> {
  PeriodSelection _period = PeriodSelection(Period.all);
  late Future<J> _future;
  Future<J> _load() async => asMap(
    unwrap(
      await state.api.get(
        '/products/${idOf(widget.product)}/ledger${queryOf(_period.params)}',
      ),
    ),
  );
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final weight = isWeightProduct(p);
    return AkScaffold(
      title: sOf(p['name'], 'Product Ledger'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: PeriodFilter(
              selection: _period,
              onChanged: (sel) {
                _period = sel;
                _reload();
              },
            ),
          ),
          Expanded(
            child: AsyncView<J>(
              future: _future,
              onRetry: _reload,
              builder: (data) {
                final entries = asList(data['entries']);
                var running = 0.0;
                final withBalance = <(J, double)>[];
                for (final e in entries) {
                  running += dOf(e['quantityDelta']);
                  withBalance.add((e, running));
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: StatMini(
                            label: 'Current Stock',
                            value: qtyFmt(
                              dOf(data['quantity']),
                              weight: weight,
                            ),
                            icon: Icons.inventory_2_outlined,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: StatMini(
                            label: 'Total In',
                            value: qtyFmt(dOf(data['totalIn']), weight: weight),
                            icon: Icons.south_west,
                            color: green,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: StatMini(
                            label: 'Total Out',
                            value: qtyFmt(
                              dOf(data['totalOut']),
                              weight: weight,
                            ),
                            icon: Icons.north_east,
                            color: red,
                          ),
                        ),
                      ],
                    ),
                    const SectionTitle('Stock History'),
                    if (withBalance.isEmpty)
                      const SizedBox(
                        height: 200,
                        child: EmptyView(
                          message: 'No stock movements yet.',
                          icon: Icons.receipt_long_outlined,
                        ),
                      ),
                    for (final (e, bal) in withBalance.reversed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: RowCard(
                          title: titleCase(sOf(e['type'], 'Movement')),
                          subtitle:
                              '${dateFmt(e['createdAt'])}${sOf(e['reason']).isEmpty ? '' : ' • ${sOf(e['reason'])}'} • Balance ${qtyFmt(bal, weight: weight)}',
                          trailing:
                              '${dOf(e['quantityDelta']) >= 0 ? '+' : '-'} ${qtyFmt(dOf(e['quantityDelta']).abs(), weight: weight)}',
                          trailingColor: dOf(e['quantityDelta']) >= 0
                              ? green
                              : red,
                          leading: IconBadge(
                            icon: dOf(e['quantityDelta']) >= 0
                                ? Icons.south_west
                                : Icons.north_east,
                            color: dOf(e['quantityDelta']) >= 0 ? green : red,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// --------------------- Categories / Brands / Units -------------------------
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Categories',
    path: '/categories',
    icon: Icons.category_outlined,
    searchHint: 'Search categories',
    emptyMessage:
        'No Categories Found.\nClick the button below to add a category.',
    fabLabel: 'Add Category',
    tileTitle: (r) => sOf(r['name'], 'Category'),
    tileSubtitle: (r) =>
        sOf(r['parentId']).isEmpty ? 'Main category' : 'Sub-category',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Category' : 'Add Category',
      path: '/categories',
      existing: existing,
      specs: [
        const FSpec('name', 'Category Name', required: true),
        FSpec(
          'parentId',
          'Parent Category (for sub-category)',
          type: 'dropdown',
          hint: 'None — main category',
          optionsLoader: () async {
            final rows = await state.api.listOrEmpty('/categories');
            return [for (final r in rows) (idOf(r), sOf(r['name']))];
          },
        ),
        const FSpec('description', 'Description', type: 'textarea'),
      ],
    ),
  );
}

class BrandsScreen extends StatelessWidget {
  const BrandsScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Brands',
    path: '/brands',
    icon: Icons.branding_watermark_outlined,
    searchHint: 'Search brands',
    emptyMessage:
        'No Brands Found.\nClick the add button to create your first brand.',
    fabLabel: 'Add Brand',
    tileTitle: (r) => sOf(r['name'], 'Brand'),
    tileSubtitle: (r) => sOf(r['description']),
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Brand' : 'Add Brand',
      path: '/brands',
      existing: existing,
      specs: const [
        FSpec('name', 'Brand Name', required: true),
        FSpec('description', 'Description', type: 'textarea'),
      ],
    ),
  );
}

class UnitsScreen extends StatelessWidget {
  const UnitsScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Units',
    path: '/units',
    icon: Icons.straighten_outlined,
    searchHint: 'Search units',
    emptyMessage: 'No units found. Add KG, Gram, Pieces etc.',
    fabLabel: 'Add Unit',
    tileTitle: (r) => sOf(r['name'], 'Unit'),
    tileSubtitle: (r) =>
        '${sOf(r['shortName'])}${bOf(r['isWeight']) ? ' • Weight unit' : ''}${dOf(r['conversionFactor']) > 0 ? ' • Factor ${dOf(r['conversionFactor'])}' : ''}',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Unit' : 'Add Unit',
      path: '/units',
      existing: existing,
      specs: const [
        FSpec(
          'name',
          'Unit Name',
          required: true,
          hint: 'e.g. Kilogram, Gram, Box',
        ),
        FSpec('shortName', 'Short Name', hint: 'e.g. kg, g, pcs'),
        FSpec('isWeight', 'Weight unit (KG based)', type: 'switch'),
        FSpec(
          'conversionFactor',
          'Conversion Factor (of base unit, e.g. Gram = 0.001 of KG)',
          type: 'num',
        ),
      ],
    ),
  );
}

// --------------------------- Import / Export -------------------------------
class ImportProductsScreen extends StatefulWidget {
  const ImportProductsScreen({super.key});
  @override
  State<ImportProductsScreen> createState() => _ImportProductsScreenState();
}

class _ImportProductsScreenState extends State<ImportProductsScreen> {
  final _csv = TextEditingController();
  bool _busy = false;
  String _result = '';

  Future<void> _import() async {
    final lines = _csv.text
        .trim()
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) {
      snack(
        context,
        'Paste CSV with a header row and at least one product row.',
        error: true,
      );
      return;
    }
    final headers = lines.first.split(',').map((h) => h.trim()).toList();
    final rows = <J>[];
    for (final line in lines.skip(1)) {
      final cells = line.split(',');
      final row = <String, dynamic>{};
      for (var i = 0; i < headers.length && i < cells.length; i++) {
        final key = headers[i];
        final val = cells[i].trim();
        row[key] =
            double.tryParse(val) ??
            (val == 'true' ? true : (val == 'false' ? false : val));
      }
      rows.add(row);
    }
    setState(() => _busy = true);
    await runAction(context, () async {
      final res = asMap(
        unwrap(await state.api.post('/products/import', {'rows': rows})),
      );
      final errors = asList(res['errors']);
      setState(
        () => _result =
            'Imported ${res['created']} product(s).${errors.isEmpty ? '' : '\nErrors: ${errors.map((e) => 'Row ${e['row']}: ${e['message']}').join('; ')}'}',
      );
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Import Products',
    saving: _busy,
    saveLabel: 'Preview & Import',
    onSave: _import,
    children: [
      const Text(
        'Step 1: Download Blank Template',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: () => copyText(
          context,
          'name,sku,salePrice,costPrice,sellByWeight,openingStock\nRice Basmati,RICE-01,400,320,true,50\nSugar,SUG-01,180,150,true,25',
          'CSV template',
        ),
        icon: const Icon(Icons.download_outlined),
        label: const Text('Copy CSV Template'),
      ),
      const SizedBox(height: 16),
      const Text(
        'Step 2: Paste CSV Data',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
      const SizedBox(height: 6),
      const Text(
        'Fill the template (Excel / Sheets), then paste the CSV rows here. '
        'sellByWeight=true means price per KG and openingStock in KG.',
        style: TextStyle(color: muted, fontSize: 13),
      ),
      const SizedBox(height: 10),
      akField(
        _csv,
        'CSV Data',
        maxLines: 8,
        hint: 'name,sku,salePrice,costPrice,sellByWeight,openingStock',
      ),
      const Text(
        'Step 3: Preview & Import — tap the button below.',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
      if (_result.isNotEmpty) ...[
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              _result,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    ],
  );
}

class ExportProductsScreen extends StatefulWidget {
  const ExportProductsScreen({super.key});
  @override
  State<ExportProductsScreen> createState() => _ExportProductsScreenState();
}

class _ExportProductsScreenState extends State<ExportProductsScreen> {
  late Future<List<J>> _future;
  @override
  void initState() {
    super.initState();
    _future = state.api.get('/products/export').then(asList);
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Export Products',
    body: AsyncView<List<J>>(
      future: _future,
      isEmpty: (d) => d.isEmpty,
      emptyMessage: 'No products found to export.',
      builder: (rows) {
        final csv = [
          'name,code,type,salePrice,purchasePrice,dealerPrice,wholesalePrice,sellByWeight',
          for (final p in rows)
            '${sOf(p['name'])},${sOf(p['code'])},${sOf(p['type'], 'product')},${dOf(p['salePrice'])},${dOf(p['costPrice'])},${dOf(p['dealerPrice'])},${dOf(p['wholesalePrice'])},${bOf(p['sellByWeight'])}',
        ].join('\n');
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Text(
              '${rows.length} product(s) ready to export as CSV.',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => copyText(context, csv, 'Products CSV'),
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copy CSV (paste into Excel / Sheets)'),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  csv,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

// -------------------------------- Warranty ---------------------------------
class WarrantyScreen extends StatelessWidget {
  const WarrantyScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Warranty',
    path: '/warranties',
    icon: Icons.verified_user_outlined,
    searchHint: 'Search by warranty / serial number',
    emptyMessage: 'No warranties yet.',
    fabLabel: 'Add Warranty',
    tileTitle: (r) => sOf(r['warrantyNumber'], 'Warranty'),
    tileSubtitle: (r) =>
        'Serial ${sOf(r['serialNumber'])} • ${dOf(r['months']).toStringAsFixed(0)} months • Ends ${dateFmt(r['endDate'])} • ${titleCase(sOf(r['status'], 'active'))}',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Warranty' : 'Add Warranty',
      path: '/warranties',
      existing: existing,
      specs: [
        FSpec(
          'productId',
          'Product',
          type: 'dropdown',
          optionsLoader: () async {
            final rows = await state.api.listOrEmpty('/products?limit=200');
            return [for (final r in rows) (idOf(r), sOf(r['name']))];
          },
        ),
        const FSpec('warrantyNumber', 'Warranty Number'),
        const FSpec('serialNumber', 'Serial Number'),
        const FSpec('months', 'Warranty Months', type: 'num'),
        const FSpec('startDate', 'Start Date', type: 'date'),
        const FSpec('note', 'Note (Optional)', type: 'textarea'),
      ],
    ),
  );
}
