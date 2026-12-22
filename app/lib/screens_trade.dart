// Trade: Add Sale (KG weight entry, split payment, draft/offline),
// Sales List + returns, Purchase + list, Quotations.
import 'dart:async';

import 'package:flutter/material.dart';

import 'core.dart';
import 'screens_catalog.dart';
import 'screens_finance.dart';

class _Line {
  _Line(this.product, this.qty, this.rate);
  J product;
  double qty;
  double rate;
  double discountPercent = 0;
  bool get weight => isWeightProduct(product);
  double get amount => qty * rate * (1 - discountPercent / 100);
}

class _ExtraCharge {
  final title = TextEditingController();
  final amount = TextEditingController();
}

/// Shared invoice builder used by Sale / Purchase / Quotation.
class InvoiceForm extends StatefulWidget {
  const InvoiceForm({
    super.key,
    required this.kind, // sale | purchase | quotation
    this.initialParty,
  });
  final String kind;
  final J? initialParty;
  @override
  State<InvoiceForm> createState() => _InvoiceFormState();
}

class _InvoiceFormState extends State<InvoiceForm> {
  DateTime _date = DateTime.now();
  DateTime? _validUntil;
  J? _party;
  bool _walkIn = true;
  String? _staffId = '';
  List<(String, String)> _staff = [('', 'Me (Owner)')];
  String _priceType = 'sale';
  final _lines = <_Line>[];
  final _discountPercent = TextEditingController();
  final _discountAmount = TextEditingController();
  final _taxPercent = TextEditingController();
  final _note = TextEditingController();
  final _extras = <_ExtraCharge>[];
  bool _saving = false;

  bool get _isSale => widget.kind == 'sale';
  bool get _isPurchase => widget.kind == 'purchase';
  bool get _isQuotation => widget.kind == 'quotation';

  @override
  void initState() {
    super.initState();
    if (widget.initialParty != null) {
      _party = widget.initialParty;
      _walkIn = false;
    }
    if (_isPurchase) _walkIn = false;
    staffOptions(includeMe: true).then((s) {
      if (mounted) setState(() => _staff = s);
    });
  }

  double get _subtotal => _lines.fold(0, (a, l) => a + l.qty * l.rate);
  double get _lineDiscounts =>
      _lines.fold(0, (a, l) => a + l.qty * l.rate * l.discountPercent / 100);
  double get _discount =>
      _lineDiscounts +
      (double.tryParse(_discountAmount.text.trim()) ?? 0) +
      (_subtotal - _lineDiscounts) *
          (double.tryParse(_discountPercent.text.trim()) ?? 0) /
          100;
  double get _extrasTotal => _extras.fold(
    0,
    (a, e) => a + (double.tryParse(e.amount.text.trim()) ?? 0),
  );
  double get _tax =>
      (_subtotal - _discount + _extrasTotal) *
      (double.tryParse(_taxPercent.text.trim()) ?? 0) /
      100;
  double get _total => _subtotal - _discount + _extrasTotal + _tax;

  double _rateFor(J p) {
    if (_isPurchase) {
      return dOf(p['purchasePrice']) != 0
          ? dOf(p['purchasePrice'])
          : dOf(p['costPrice']);
    }
    return switch (_priceType) {
      'dealer' =>
        dOf(p['dealerPrice']) != 0
            ? dOf(p['dealerPrice'])
            : dOf(p['salePrice']),
      'wholesale' =>
        dOf(p['wholesalePrice']) != 0
            ? dOf(p['wholesalePrice'])
            : dOf(p['salePrice']),
      _ => dOf(p['salePrice']),
    };
  }

  Future<void> _chooseParty() async {
    final p = await chooseParty(
      context,
      title: _isPurchase ? 'Choose a Supplier' : 'Choose a Customer',
      type: _isPurchase ? 'supplier' : null,
      walkIn: !_isPurchase,
    );
    if (p == null) return;
    setState(() {
      if (p['_walkIn'] == true) {
        _walkIn = true;
        _party = null;
      } else {
        _walkIn = false;
        _party = p;
      }
    });
  }

  Future<void> _addItem() async {
    final p = await chooseProduct(context, title: 'Add Item');
    if (p == null || !mounted) return;
    await _editLine(p);
  }

  Future<void> _quickEntry() async {
    final name = TextEditingController();
    final price = TextEditingController();
    final qty = TextEditingController(text: '1');
    var byWeight = true;
    final created = await showModalBottomSheet<J>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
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
                  const Text(
                    'Quick Entry',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Creates the product and adds it to this invoice.',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  akField(name, 'Product Name', required: true),
                  SwitchRow(
                    label: 'Sell by weight (KG)',
                    value: byWeight,
                    onChanged: (v) => setSheet(() => byWeight = v),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: numField(
                          price,
                          byWeight ? 'Price per KG' : 'Price',
                          required: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: numField(
                          qty,
                          byWeight ? 'Qty (KG)' : 'Qty',
                          required: true,
                        ),
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () async {
                      if (name.text.trim().isEmpty) {
                        snack(ctx, 'Product name is required', error: true);
                        return;
                      }
                      final code =
                          'AK${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
                      J? product;
                      final ok = await runAction(ctx, () async {
                        product = asMap(
                          unwrap(
                            await state.api.post('/products', {
                              'name': name.text.trim(),
                              'code': code,
                              'barcode': code,
                              'type': 'product',
                              'salePrice':
                                  double.tryParse(price.text.trim()) ?? 0,
                              'purchasePrice':
                                  double.tryParse(price.text.trim()) ?? 0,
                              'sellByWeight': byWeight,
                              'unitType': byWeight ? 'kg' : 'unit',
                              'trackStock': false,
                            }),
                          ),
                        );
                      });
                      if (ok && product != null && ctx.mounted) {
                        product!['_quickQty'] =
                            double.tryParse(qty.text.trim()) ?? 1;
                        Navigator.pop(ctx, product);
                      }
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Add to Invoice'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (created == null || !mounted) return;
    setState(
      () => _lines.add(
        _Line(
          created,
          dOf(created['_quickQty']) == 0 ? 1 : dOf(created['_quickQty']),
          _rateFor(created),
        ),
      ),
    );
  }

  /// Weight/qty entry sheet for a line (KG + grams for weight products).
  Future<void> _editLine(J product, [_Line? existing]) async {
    final weight = isWeightProduct(product);
    final kg = TextEditingController(
      text: existing == null ? '' : _plain(existing.qty.floorToDouble()),
    );
    final grams = TextEditingController(
      text: existing == null
          ? ''
          : ((existing.qty - existing.qty.floorToDouble()) * 1000)
                .round()
                .toString(),
    );
    final qty = TextEditingController(
      text: existing == null ? '1' : _plain(existing.qty),
    );
    final rate = TextEditingController(
      text: _plain(existing?.rate ?? _rateFor(product)),
    );
    final discount = TextEditingController(
      text: existing == null || existing.discountPercent == 0
          ? ''
          : _plain(existing.discountPercent),
    );
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          double currentQty() => weight
              ? (double.tryParse(kg.text.trim()) ?? 0) +
                    (double.tryParse(grams.text.trim()) ?? 0) / 1000
              : (double.tryParse(qty.text.trim()) ?? 0);
          final amount =
              currentQty() * (double.tryParse(rate.text.trim()) ?? 0);
          return SafeArea(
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
                      sOf(product['name']),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${productPriceLabel(product)} • Stock ${qtyFmt(dOf(product['stockQuantity']), weight: weight)}',
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    if (weight) ...[
                      const FieldLabel('Weight', required: true),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: kg,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) => setSheet(() {}),
                              decoration: const InputDecoration(
                                labelText: 'KG',
                                suffixText: 'kg',
                                prefixIcon: Icon(Icons.scale_outlined),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: grams,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setSheet(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Grams',
                                suffixText: 'g',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final g in [100, 250, 500, 750])
                            ActionChip(
                              label: Text('$g g'),
                              onPressed: () => setSheet(() {
                                kg.text = '0';
                                grams.text = '$g';
                              }),
                            ),
                          for (final k in [1, 2, 5])
                            ActionChip(
                              label: Text('$k kg'),
                              onPressed: () => setSheet(() {
                                kg.text = '$k';
                                grams.text = '0';
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ] else
                      numField(
                        qty,
                        'Quantity',
                        required: true,
                        onChanged: (_) => setSheet(() {}),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: numField(
                            rate,
                            weight ? 'Rate (per KG)' : 'Rate',
                            required: true,
                            onChanged: (_) => setSheet(() {}),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: numField(discount, 'Discount %')),
                      ],
                    ),
                    SummaryRow(
                      'Amount',
                      money(amount),
                      bold: true,
                      color: primary,
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () {
                        if (currentQty() <= 0) {
                          snack(
                            ctx,
                            'Enter a valid quantity / weight',
                            error: true,
                          );
                          return;
                        }
                        Navigator.pop(ctx, true);
                      },
                      icon: const Icon(Icons.check),
                      label: Text(
                        existing == null ? 'Add Item' : 'Update Item',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (result != true) return;
    final finalQty = weight
        ? (double.tryParse(kg.text.trim()) ?? 0) +
              (double.tryParse(grams.text.trim()) ?? 0) / 1000
        : (double.tryParse(qty.text.trim()) ?? 0);
    setState(() {
      if (existing != null) {
        existing.qty = finalQty;
        existing.rate = double.tryParse(rate.text.trim()) ?? existing.rate;
        existing.discountPercent = double.tryParse(discount.text.trim()) ?? 0;
      } else {
        final line = _Line(
          product,
          finalQty,
          double.tryParse(rate.text.trim()) ?? _rateFor(product),
        );
        line.discountPercent = double.tryParse(discount.text.trim()) ?? 0;
        _lines.add(line);
      }
    });
  }

  String _plain(double v) =>
      v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  List<J> get _itemsPayload => [
    for (final l in _lines)
      {
        'productId': idOf(l.product),
        'qty': l.qty,
        'rate': l.rate,
        if (l.discountPercent > 0) 'discountPercent': l.discountPercent,
      },
  ];

  List<J> get _extrasPayload => [
    for (final e in _extras)
      if ((double.tryParse(e.amount.text.trim()) ?? 0) != 0)
        {
          'title': e.title.text.trim().isEmpty
              ? 'Extra Charge'
              : e.title.text.trim(),
          'amount': double.parse(e.amount.text.trim()),
        },
  ];

  bool _validate() {
    if (_lines.isEmpty) {
      snack(context, 'Please add at least one product', error: true);
      return false;
    }
    if (_isPurchase && _party == null) {
      snack(context, 'Choose a supplier first', error: true);
      return false;
    }
    return true;
  }

  Future<void> _saveDraft() async {
    if (!_validate()) return;
    setState(() => _saving = true);
    final payload = {
      'name': 'Draft ${isoDate(DateTime.now())} ${money(_total)}',
      'items': _itemsPayload,
      'total': _total,
      if (_party != null) 'partyId': idOf(_party!),
      'payload': {
        'items': _itemsPayload,
        if (_party != null) 'partyId': idOf(_party!),
        if (_walkIn) 'walkInName': 'Walk-in customer',
        'discountPercent': double.tryParse(_discountPercent.text.trim()) ?? 0,
        'discountAmount': double.tryParse(_discountAmount.text.trim()) ?? 0,
        'extraCharges': _extrasPayload,
        'note': _note.text.trim(),
        'date': isoDate(_date),
      },
    };
    var ok = false;
    try {
      await state.api.post('/sales/drafts', payload);
      ok = true;
      if (mounted) snack(context, 'Sale saved as Draft successfully');
    } on ApiException catch (e) {
      if (e.isNetwork) {
        await state.queueSale({
          ...asMap(payload['payload']),
          'offlineId': 'offline-${DateTime.now().millisecondsSinceEpoch}',
          'payments': [
            {'method': 'cash', 'amount': _total},
          ],
        });
        ok = true;
        if (mounted) {
          snack(
            context,
            'Offline — sale queued and will sync when connection returns.',
          );
        }
      } else if (mounted) {
        snack(context, '$e', error: true);
      }
    }
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _save() async {
    if (!_validate()) return;
    List<J>? payments;
    if (!_isQuotation) {
      payments = await paymentSheet(
        context,
        total: _total,
        allowDue: _party != null,
        title: _isPurchase ? 'Purchase Payment' : 'Sale Payment',
      );
      if (payments == null || !mounted) return;
    }
    setState(() => _saving = true);
    J? saved;
    var offlineQueued = false;
    try {
      if (_isQuotation) {
        saved = asMap(
          unwrap(
            await state.api.post('/quotations', {
              if (_party != null) 'partyId': idOf(_party!),
              if (_walkIn) 'walkInName': 'Walk-in customer',
              'items': _itemsPayload,
              'discountPercent':
                  double.tryParse(_discountPercent.text.trim()) ?? 0,
              'discount': double.tryParse(_discountAmount.text.trim()) ?? 0,
              'extraCharges': _extrasPayload,
              if (_validUntil != null) 'validUntil': isoDate(_validUntil!),
              'note': _note.text.trim(),
              'status': 'sent',
            }),
          ),
        );
      } else if (_isPurchase) {
        saved = asMap(
          unwrap(
            await state.api.post('/purchases', {
              'partyId': idOf(_party!),
              'items': [
                for (final l in _lines)
                  {
                    'productId': idOf(l.product),
                    'qty': l.qty,
                    'costPrice': l.rate,
                  },
              ],
              'discountPercent':
                  double.tryParse(_discountPercent.text.trim()) ?? 0,
              'discount': double.tryParse(_discountAmount.text.trim()) ?? 0,
              'extraCharges': _extrasPayload,
              'taxRateBps':
                  ((double.tryParse(_taxPercent.text.trim()) ?? 0) * 100)
                      .round(),
              if (_staffId != null && _staffId!.isNotEmpty)
                'assignedStaffId': _staffId,
              'date': isoDate(_date),
              'payments': payments,
              'note': _note.text.trim(),
            }),
          ),
        );
      } else {
        saved = asMap(
          unwrap(
            await state.api.post('/sales', {
              if (_party != null) 'partyId': idOf(_party!),
              if (_walkIn) 'walkInName': 'Walk-in customer',
              'items': _itemsPayload,
              'priceType': _priceType,
              'discountPercent':
                  double.tryParse(_discountPercent.text.trim()) ?? 0,
              'discountAmount':
                  double.tryParse(_discountAmount.text.trim()) ?? 0,
              'extraCharges': _extrasPayload,
              'taxRatePercent': double.tryParse(_taxPercent.text.trim()) ?? 0,
              if (_staffId != null && _staffId!.isNotEmpty)
                'assignedStaffId': _staffId,
              'date': isoDate(_date),
              'payments': payments,
              'note': _note.text.trim(),
              'offlineId': 'sale-${DateTime.now().millisecondsSinceEpoch}',
            }),
          ),
        );
      }
    } on ApiException catch (e) {
      if (e.isNetwork && _isSale) {
        await state.queueSale({
          if (_party != null) 'partyId': idOf(_party!),
          if (_walkIn) 'walkInName': 'Walk-in customer',
          'items': _itemsPayload,
          'discountPercent': double.tryParse(_discountPercent.text.trim()) ?? 0,
          'discountAmount': double.tryParse(_discountAmount.text.trim()) ?? 0,
          'extraCharges': _extrasPayload,
          'payments': payments,
          'note': _note.text.trim(),
          'offlineId': 'offline-${DateTime.now().millisecondsSinceEpoch}',
        });
        offlineQueued = true;
      } else {
        if (mounted) snack(context, '$e', error: true);
      }
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
    if (mounted) setState(() => _saving = false);
    if (!mounted) return;
    if (offlineQueued) {
      snack(context, 'Offline — sale queued and will sync automatically.');
      Navigator.pop(context, true);
      return;
    }
    if (saved == null) return;
    await _successDialog(saved);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _successDialog(J saved) async {
    final invoiceNo = sOf(
      saved['invoiceNo'],
      sOf(saved['quotationNo'], 'Saved'),
    );
    String? receiptText;
    if (_isSale) {
      final receipt = await state.api.mapOrEmpty(
        '/sales/${idOf(saved)}/receipt',
      );
      receiptText = sOf(asMap(receipt['receipt'])['text']);
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: green, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _isSale
                    ? 'Sale Successful'
                    : (_isPurchase ? 'Purchase Successful' : 'Quotation Saved'),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SummaryRow('Invoice No', invoiceNo, bold: true),
            SummaryRow(
              'Total',
              money(dOf(saved['total'])),
              bold: true,
              color: primary,
            ),
            if (!_isQuotation)
              SummaryRow('Paid', money(dOf(saved['paid'])), color: green),
            if (!_isQuotation && dOf(saved['due']) > 0)
              SummaryRow(
                'Due',
                money(dOf(saved['due'])),
                color: red,
                bold: true,
              ),
            if (receiptText != null && receiptText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7FAFE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectableText(
                  receiptText,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (receiptText != null && receiptText.isNotEmpty)
            TextButton.icon(
              onPressed: () => copyText(ctx, receiptText!, 'Receipt'),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share / Print'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _isSale
        ? 'Add Sale'
        : (_isPurchase ? 'Add Purchase' : 'Create Quotation');
    return AkScaffold(
      title: title,
      actions: [
        if (_isSale)
          IconButton(
            icon: Badge(
              isLabelVisible: state.pendingSync > 0,
              label: Text('${state.pendingSync}'),
              child: const Icon(Icons.drafts_outlined),
            ),
            tooltip: 'Draft / offline sales',
            onPressed: () => push(context, const DraftsScreen()),
          ),
      ],
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Inv No.',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                            Text(
                              _isQuotation
                                  ? 'QT-Auto'
                                  : '${sOf(state.business?['invoicePrefix'], _isPurchase ? 'PUR' : 'INV')}-Auto',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: DateField(
                          label: 'Date',
                          value: _date,
                          onChanged: (d) => setState(() => _date = d ?? _date),
                        ),
                      ),
                    ],
                  ),
                  DropField<String>(
                    label: _isPurchase
                        ? 'Purchase by (staff)'
                        : 'Sale by (staff)',
                    value: _staffId ?? '',
                    items: dropItems(_staff),
                    onChanged: (v) => setState(() => _staffId = v),
                  ),
                  const FieldLabel('Customer Name'),
                  OutlinedButton.icon(
                    onPressed: _chooseParty,
                    icon: const Icon(Icons.person_outline),
                    label: Text(
                      _walkIn
                          ? 'Walk-in customer'
                          : '${sOf(_party?['name'])} • ${sOf(_party?['phone'])}',
                    ),
                  ),
                  if (_isQuotation) ...[
                    const SizedBox(height: 12),
                    DateField(
                      label: 'Valid Until',
                      value: _validUntil,
                      onChanged: (d) => setState(() => _validUntil = d),
                    ),
                  ],
                  if (_isSale) ...[
                    const SizedBox(height: 12),
                    const FieldLabel('Price Type'),
                    ChipTabs(
                      labels: const [
                        'Sale Price',
                        'Dealer Price',
                        'Wholesale Price',
                      ],
                      index: [
                        'sale',
                        'dealer',
                        'wholesale',
                      ].indexOf(_priceType),
                      onChanged: (i) => setState(() {
                        _priceType = ['sale', 'dealer', 'wholesale'][i];
                        for (final l in _lines) {
                          l.rate = _rateFor(l.product);
                        }
                      }),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SectionTitle('Items'),
          if (_lines.isEmpty)
            const SizedBox(
              height: 150,
              child: EmptyView(
                message: 'Cart is empty.\nSearch or scan a product to add it.',
                icon: Icons.shopping_cart_outlined,
              ),
            ),
          for (var i = 0; i < _lines.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RowCard(
                title: sOf(_lines[i].product['name']),
                subtitle:
                    '${qtyFmt(_lines[i].qty, weight: _lines[i].weight)} × ${money(_lines[i].rate)}${_lines[i].weight ? '/kg' : ''}${_lines[i].discountPercent > 0 ? ' • -${_lines[i].discountPercent}%' : ''}',
                trailing: money(_lines[i].amount),
                leading: AvatarCircle(
                  name: sOf(_lines[i].product['name']),
                  icon: _lines[i].weight
                      ? Icons.scale_outlined
                      : Icons.inventory_2_outlined,
                ),
                badge: _lines[i].weight ? 'KG' : null,
                onTap: () => _editLine(_lines[i].product, _lines[i]),
                onLongPress: () => setState(() => _lines.removeAt(i)),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _addItem,
                  icon: const Icon(Icons.add_shopping_cart_outlined),
                  label: const Text('Add Item'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _quickEntry,
                  icon: const Icon(Icons.bolt_outlined),
                  label: const Text('Quick Entry'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  SummaryRow('Sub Total', money(_subtotal)),
                  Row(
                    children: [
                      Expanded(
                        child: numField(
                          _discountPercent,
                          'Discount %',
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: numField(
                          _discountAmount,
                          'Discount ${state.currency}',
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  for (var i = 0; i < _extras.length; i++)
                    Row(
                      children: [
                        Expanded(
                          child: akField(_extras[i].title, 'Extra Charge'),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: numField(
                            _extras[i].amount,
                            'Amount',
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.remove_circle_outline,
                            color: red,
                          ),
                          onPressed: () => setState(() => _extras.removeAt(i)),
                        ),
                      ],
                    ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        setState(() => _extras.add(_ExtraCharge())),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Extra Charges'),
                  ),
                  const SizedBox(height: 12),
                  numField(
                    _taxPercent,
                    'Tax % (Optional)',
                    onChanged: (_) => setState(() {}),
                  ),
                  SummaryRow('Discount', '- ${money(_discount)}', color: green),
                  if (_extrasTotal != 0)
                    SummaryRow('Extra Charges', money(_extrasTotal)),
                  if (_tax != 0) SummaryRow('Tax', money(_tax)),
                  const Divider(),
                  SummaryRow(
                    'Total',
                    money(_total),
                    bold: true,
                    color: primary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          akField(_note, 'Note (Optional)', maxLines: 2),
        ],
      ),
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              if (_isSale) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _saveDraft,
                    icon: const Icon(Icons.drafts_outlined),
                    label: const Text('Draft'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check),
                  label: Text(_isQuotation ? 'Save Quotation' : 'Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SaleScreen extends StatelessWidget {
  const SaleScreen({super.key});
  @override
  Widget build(BuildContext context) => const InvoiceForm(kind: 'sale');
}

/// Purchase starts by choosing a supplier (verified flow).
class PurchaseScreen extends StatefulWidget {
  const PurchaseScreen({super.key});
  @override
  State<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends State<PurchaseScreen> {
  bool _started = false;

  Future<void> _start() async {
    final supplier = await chooseParty(
      context,
      title: 'Choose a Supplier',
      type: 'supplier',
    );
    if (supplier == null || !mounted) return;
    setState(() => _started = true);
    final r = await push<bool>(
      context,
      InvoiceForm(kind: 'purchase', initialParty: supplier),
    );
    if (r == true && mounted) Navigator.pop(context, true);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Add Purchase',
    body: _started
        ? const LoadingView()
        : EmptyView(
            message: 'Choose a supplier to start the purchase.',
            icon: Icons.local_shipping_outlined,
          ),
    bottomBar: _started
        ? null
        : SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.person_search_outlined),
                label: const Text('Choose a Supplier'),
              ),
            ),
          ),
  );
}

// --------------------------- Sales / Purchase list -------------------------
class InvoiceListScreen extends StatefulWidget {
  const InvoiceListScreen({super.key, required this.kind});
  final String kind; // sale | purchase
  @override
  State<InvoiceListScreen> createState() => _InvoiceListScreenState();
}

class _InvoiceListScreenState extends State<InvoiceListScreen> {
  int _tab = 0;
  PeriodSelection _period = PeriodSelection(Period.monthly);
  String _q = '';
  late Future<(List<J>, Map<String, String>)> _future;

  bool get _isSale => widget.kind == 'sale';

  Future<(List<J>, Map<String, String>)> _load() async {
    final path = _isSale ? '/sales' : '/purchases';
    final rows = asList(
      await state.api.get(
        '$path${queryOf({..._period.params, 'search': _q.isEmpty ? null : _q, 'limit': '300'})}',
      ),
    );
    final parties = await state.api.listOrEmpty('/parties?limit=300');
    final names = {for (final p in parties) idOf(p): sOf(p['name'])};
    return (rows, names);
  }

  Future<List<J>> _loadReturns() async {
    final data = asMap(
      unwrap(
        await state.api.get(
          '/reports/${_isSale ? 'sale-return' : 'purchase-return'}${queryOf(_period.params)}',
        ),
      ),
    );
    return asList(data['rows']);
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  String _partyName(J r, Map<String, String> names) =>
      names[sOf(r['partyId'])] ??
      (sOf(r['walkInName']).isNotEmpty
          ? sOf(r['walkInName'])
          : 'Walk-in customer');

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: _isSale ? 'Sales List' : 'Purchase List',
    actions: [
      IconButton(
        icon: const Icon(Icons.download_outlined),
        tooltip: 'Copy list as CSV',
        onPressed: () async {
          final (rows, names) = await _future;
          final lines = [
            'Invoice,Date,Party,Total,Paid,Due',
            for (final r in rows)
              '${sOf(r['invoiceNo'])},${dateFmt(r['date'])},${_partyName(r, names)},${dOf(r['total'])},${dOf(r['paid'])},${dOf(r['due'])}',
          ];
          if (context.mounted) copyText(context, lines.join('\n'), 'List CSV');
        },
      ),
    ],
    fab: FloatingActionButton.extended(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add),
      label: Text(_isSale ? 'Add Sale' : 'Add Purchase'),
      onPressed: () async {
        final r = await push<bool>(
          context,
          _isSale ? const SaleScreen() : const PurchaseScreen(),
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
                labels: _isSale
                    ? const ['Sales List', 'Sales Return']
                    : const ['Purchase List', 'Purchase Return'],
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: 10),
              PeriodFilter(
                selection: _period,
                onChanged: (p) {
                  _period = p;
                  _reload();
                },
              ),
              const SizedBox(height: 10),
              SearchField(
                hint: 'Search by invoice number',
                onChanged: (v) {
                  _q = v;
                  _reload();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: _tab == 1
              ? AsyncView<List<J>>(
                  future: _loadReturns(),
                  onRetry: () => setState(() {}),
                  isEmpty: (d) => d.isEmpty,
                  emptyMessage: 'No returns in this period.',
                  emptyIcon: Icons.assignment_return_outlined,
                  builder: (rows) => ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      return RowCard(
                        title: '${_isSale ? 'Sale' : 'Purchase'} Return',
                        subtitle:
                            '${dateFmt(r['date'])} • ${sOf(r['reason'], 'No reason')} • ${asList(r['items']).length} item(s)',
                        trailing: money(dOf(r['total'])),
                        trailingColor: amber,
                        leading: const IconBadge(
                          icon: Icons.assignment_return_outlined,
                          color: amber,
                        ),
                      );
                    },
                  ),
                )
              : AsyncView<(List<J>, Map<String, String>)>(
                  future: _future,
                  onRetry: _reload,
                  isEmpty: (d) => d.$1.isEmpty,
                  emptyMessage: _isSale
                      ? 'No Sales Transactions Found.\nDo a sale transaction to see the sales list.'
                      : 'No Purchase Transactions Found.',
                  emptyIcon: Icons.receipt_long_outlined,
                  builder: (data) {
                    final (rows, names) = data;
                    final total = rows.fold<double>(
                      0,
                      (a, r) => a + dOf(r['total']),
                    );
                    final due = rows.fold<double>(
                      0,
                      (a, r) => a + dOf(r['due']),
                    );
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: StatMini(
                                label: _isSale
                                    ? 'Total Sales'
                                    : 'Total Purchase',
                                value: money(total),
                                icon: Icons.receipt_long_outlined,
                                color: green,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: StatMini(
                                label: 'Total Due',
                                value: money(due),
                                icon: Icons.account_balance_wallet_outlined,
                                color: red,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        for (final r in rows)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: RowCard(
                              title: sOf(r['invoiceNo'], 'Invoice'),
                              subtitle:
                                  '${_partyName(r, names)} • ${dateFmt(r['date'])} • ${asList(r['items']).length} item(s)',
                              trailing: money(dOf(r['total'])),
                              trailingSub: dOf(r['due']) > 0
                                  ? 'Due ${money(dOf(r['due']))}'
                                  : 'Paid',
                              trailingColor: dOf(r['due']) > 0 ? red : green,
                              leading: IconBadge(
                                icon: _isSale
                                    ? Icons.point_of_sale_outlined
                                    : Icons.local_shipping_outlined,
                                color: _isSale ? primary : purple,
                              ),
                              onTap: () async {
                                await push(
                                  context,
                                  InvoiceDetailScreen(
                                    invoice: r,
                                    kind: widget.kind,
                                    partyName: _partyName(r, names),
                                  ),
                                );
                                _reload();
                              },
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

class SalesListScreen extends StatelessWidget {
  const SalesListScreen({super.key});
  @override
  Widget build(BuildContext context) => const InvoiceListScreen(kind: 'sale');
}

class PurchaseListScreen extends StatelessWidget {
  const PurchaseListScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const InvoiceListScreen(kind: 'purchase');
}

class InvoiceDetailScreen extends StatelessWidget {
  const InvoiceDetailScreen({
    super.key,
    required this.invoice,
    required this.kind,
    required this.partyName,
  });
  final J invoice;
  final String kind;
  final String partyName;

  bool get _isSale => kind == 'sale';

  Future<void> _return(BuildContext context) async {
    final items = asList(invoice['items']);
    final controllers = {
      for (final i in items) sOf(i['productId']): TextEditingController(),
    };
    final reason = TextEditingController();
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
                  _isSale ? 'Sale Return' : 'Purchase Return',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Enter return quantity per item (KG for weight products).',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
                const SizedBox(height: 14),
                for (final i in items)
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sOf(i['name']),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Sold ${qtyFmt(dOf(i['qty']), weight: sOf(i['unitType']) == 'kg')}',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: numField(
                          controllers[sOf(i['productId'])]!,
                          sOf(i['unitType']) == 'kg'
                              ? 'Return KG'
                              : 'Return Qty',
                        ),
                      ),
                    ],
                  ),
                akField(reason, 'Reason'),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: amber),
                  onPressed: () async {
                    final returnItems = [
                      for (final i in items)
                        if ((double.tryParse(
                                  controllers[sOf(i['productId'])]!.text.trim(),
                                ) ??
                                0) >
                            0)
                          {
                            'productId': sOf(i['productId']),
                            'qty': double.parse(
                              controllers[sOf(i['productId'])]!.text.trim(),
                            ),
                          },
                    ];
                    if (returnItems.isEmpty) {
                      snack(
                        ctx,
                        'Enter at least one return quantity',
                        error: true,
                      );
                      return;
                    }
                    final ok = await runAction(ctx, () async {
                      await state.api.post(
                        '${_isSale ? '/sales' : '/purchases'}/${idOf(invoice)}/return',
                        {'items': returnItems, 'reason': reason.text.trim()},
                      );
                    }, success: 'Return recorded');
                    if (ok && ctx.mounted) Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.assignment_return_outlined),
                  label: const Text('Confirm Return'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (done == true && context.mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final r = invoice;
    final items = asList(r['items']);
    final payments = asList(r['payments']);
    return AkScaffold(
      title: sOf(r['invoiceNo'], 'Invoice Details'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  SummaryRow(
                    _isSale ? 'Customer' : 'Supplier',
                    partyName,
                    bold: true,
                  ),
                  SummaryRow('Date', dateFmt(r['date'])),
                  SummaryRow('Invoice No', sOf(r['invoiceNo'])),
                  if (sOf(r['note']).isNotEmpty)
                    SummaryRow('Note', sOf(r['note'])),
                ],
              ),
            ),
          ),
          const SectionTitle('Items'),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RowCard(
                title: sOf(i['name']),
                subtitle:
                    '${qtyFmt(dOf(i['qty']), weight: sOf(i['unitType']) == 'kg')} × ${money(dOf(i['rate'] != 0 ? i['rate'] : i['costPrice']))}${sOf(i['unitType']) == 'kg' ? '/kg' : ''}',
                trailing: money(dOf(i['amount'])),
                leading: AvatarCircle(
                  name: sOf(i['name']),
                  icon: sOf(i['unitType']) == 'kg'
                      ? Icons.scale_outlined
                      : Icons.inventory_2_outlined,
                ),
                badge: sOf(i['unitType']) == 'kg' ? 'KG' : null,
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  SummaryRow('Sub Total', money(dOf(r['subtotal']))),
                  SummaryRow(
                    'Discount',
                    '- ${money(dOf(r['discount']))}',
                    color: green,
                  ),
                  if (dOf(r['extraChargesTotal']) != 0)
                    SummaryRow(
                      'Extra Charges',
                      money(dOf(r['extraChargesTotal'])),
                    ),
                  if (dOf(r['tax']) != 0)
                    SummaryRow('Tax', money(dOf(r['tax']))),
                  const Divider(),
                  SummaryRow(
                    'Total',
                    money(dOf(r['total'])),
                    bold: true,
                    color: primary,
                  ),
                  SummaryRow('Paid', money(dOf(r['paid'])), color: green),
                  if (dOf(r['due']) > 0)
                    SummaryRow(
                      'Due',
                      money(dOf(r['due'])),
                      color: red,
                      bold: true,
                    ),
                ],
              ),
            ),
          ),
          if (payments.isNotEmpty) ...[
            const SectionTitle('Payments'),
            for (final p in payments)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RowCard(
                  title: titleCase(sOf(p['method'], 'cash')),
                  trailing: money(dOf(p['amount'])),
                  leading: const IconBadge(
                    icon: Icons.payments_outlined,
                    color: green,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (_isSale)
                FilledButton.icon(
                  onPressed: () async {
                    final receipt = await state.api.mapOrEmpty(
                      '/sales/${idOf(r)}/receipt',
                    );
                    final text = sOf(asMap(receipt['receipt'])['text']);
                    if (context.mounted) {
                      if (text.isEmpty) {
                        snack(context, 'Receipt not available', error: true);
                      } else {
                        await infoDialog(
                          context,
                          'Receipt — ${sOf(r['invoiceNo'])}',
                          text,
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.receipt_outlined),
                  label: const Text('Receipt'),
                ),
              if (_isSale)
                OutlinedButton.icon(
                  onPressed: () async {
                    final receipt = await state.api.mapOrEmpty(
                      '/sales/${idOf(r)}/receipt',
                    );
                    final text = sOf(asMap(receipt['receipt'])['text']);
                    if (context.mounted && text.isNotEmpty) {
                      copyText(context, text, 'Receipt');
                    }
                  },
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share / Print'),
                ),
              if (dOf(r['due']) > 0 && sOf(r['partyId']).isNotEmpty)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: green),
                  onPressed: () async {
                    final done = await collectDueSheet(
                      context,
                      partyType: 'party',
                      partyId: sOf(r['partyId']),
                      partyName: partyName,
                      balance: _isSale ? dOf(r['due']) : -dOf(r['due']),
                      receivable: _isSale,
                    );
                    if (done && context.mounted) Navigator.pop(context, true);
                  },
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(_isSale ? 'Collect Due' : 'Pay Due'),
                ),
              OutlinedButton.icon(
                onPressed: () => _return(context),
                icon: const Icon(
                  Icons.assignment_return_outlined,
                  color: amber,
                ),
                label: Text(_isSale ? 'Sale Return' : 'Purchase Return'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// --------------------------------- Drafts ----------------------------------
class DraftsScreen extends StatefulWidget {
  const DraftsScreen({super.key});
  @override
  State<DraftsScreen> createState() => _DraftsScreenState();
}

class _DraftsScreenState extends State<DraftsScreen> {
  late Future<List<J>> _future;
  Future<List<J>> _load() async =>
      asList(await state.api.get('/sales/drafts?limit=100'));
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Draft Sales',
    body: AsyncView<List<J>>(
      future: _future,
      onRetry: _reload,
      builder: (rows) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          if (state.pendingSync > 0)
            Card(
              child: ListTile(
                leading: const IconBadge(
                  icon: Icons.cloud_off_outlined,
                  color: amber,
                ),
                title: Text(
                  '${state.pendingSync} offline sale(s) waiting to sync',
                ),
                subtitle: const Text(
                  'They sync automatically when connection returns.',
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
                  child: const Text('Sync Now'),
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const SizedBox(
              height: 220,
              child: EmptyView(
                message: 'No draft sales found.',
                icon: Icons.drafts_outlined,
              ),
            ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RowCard(
                title: sOf(r['name'], 'Draft Sale'),
                subtitle:
                    '${dateFmt(r['createdAt'])} • ${asList(r['items']).length} item(s)',
                trailing: money(dOf(r['total'])),
                leading: const IconBadge(
                  icon: Icons.drafts_outlined,
                  color: purple,
                ),
                onTap: () => detailSheet(
                  context,
                  title: sOf(r['name'], 'Draft'),
                  rows: [
                    ('Total', money(dOf(r['total']))),
                    ('Items', '${asList(r['items']).length}'),
                    ('Created', dateFmt(r['createdAt'])),
                  ],
                  actions: [
                    FilledButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        final payments = await paymentSheet(
                          context,
                          total: dOf(r['total']),
                          allowDue: sOf(r['partyId']).isNotEmpty,
                          title: 'Finalize Draft — Payment',
                        );
                        if (payments == null || !context.mounted) return;
                        final done = await runAction(context, () async {
                          await state.api.post(
                            '/sales/drafts/${idOf(r)}/finalize',
                            {'payments': payments},
                          );
                        }, success: 'Draft finalized as sale');
                        if (done) _reload();
                      },
                      icon: const Icon(Icons.check),
                      label: const Text('Finalize Sale'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        final ok = await confirmDialog(
                          context,
                          'Delete draft?',
                          'This draft will be removed.',
                          confirmLabel: 'Delete',
                        );
                        if (!ok || !context.mounted) return;
                        final done = await runAction(
                          context,
                          () async =>
                              state.api.delete('/sales/drafts/${idOf(r)}'),
                          success: 'Draft deleted',
                        );
                        if (done) _reload();
                      },
                      icon: const Icon(Icons.delete_outline, color: red),
                      label: const Text('Delete', style: TextStyle(color: red)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

// ------------------------------- Quotations --------------------------------
class QuotationsScreen extends StatelessWidget {
  const QuotationsScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Quotations',
    path: '/quotations',
    icon: Icons.request_quote_outlined,
    searchHint: 'Search by quotation no or customer',
    emptyMessage: 'No quotations yet. Tap Create Quotation.',
    fabLabel: 'Create Quotation',
    tileTitle: (r) => sOf(r['quotationNo'], 'Quotation'),
    tileSubtitle: (r) =>
        '${sOf(r['walkInName'], 'Customer')} • ${dateFmt(r['createdAt'])}${sOf(r['validUntil']).isEmpty ? '' : ' • Valid till ${dateFmt(r['validUntil'])}'} • ${titleCase(sOf(r['status'], 'draft'))}',
    tileTrailing: (r) => money(dOf(r['total'])),
    tileTrailingSub: (r) => titleCase(sOf(r['status'], 'draft')),
    formBuilder: (_) => const InvoiceForm(kind: 'quotation'),
    onTap: (r, reload) async {
      await detailSheet(
        context,
        title: sOf(r['quotationNo'], 'Quotation'),
        rows: [
          ('Customer', sOf(r['walkInName'], 'Customer')),
          ('Sub Total', money(dOf(r['subtotal']))),
          ('Discount', money(dOf(r['discount']))),
          ('Total', money(dOf(r['total']))),
          ('Status', titleCase(sOf(r['status'], 'draft'))),
          if (sOf(r['validUntil']).isNotEmpty)
            ('Valid Until', dateFmt(r['validUntil'])),
          for (final i in asList(r['items']))
            (
              sOf(i['name']),
              '${qtyFmt(dOf(i['qty']), weight: sOf(i['unitType']) == 'kg')} × ${money(dOf(i['rate']))} = ${money(dOf(i['amount']))}',
            ),
        ],
        actions: [
          if (sOf(r['status']) != 'converted')
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(context);
                final payments = await paymentSheet(
                  context,
                  total: dOf(r['total']),
                  allowDue: sOf(r['partyId']).isNotEmpty,
                  title: 'Convert to Sale — Payment',
                );
                if (payments == null || !context.mounted) return;
                final done = await runAction(context, () async {
                  await state.api.post('/quotations/${idOf(r)}/convert', {
                    'payments': payments,
                  });
                }, success: 'Quotation converted to sale');
                if (done) reload();
              },
              icon: const Icon(Icons.point_of_sale_outlined),
              label: const Text('Convert to Sale'),
            ),
          OutlinedButton.icon(
            onPressed: () async {
              Navigator.pop(context);
              final lines = [
                '${state.businessName} — Quotation ${sOf(r['quotationNo'])}',
                for (final i in asList(r['items']))
                  '${sOf(i['name'])}: ${qtyFmt(dOf(i['qty']), weight: sOf(i['unitType']) == 'kg')} × ${money(dOf(i['rate']))} = ${money(dOf(i['amount']))}',
                'Total: ${money(dOf(r['total']))}',
              ];
              copyText(context, lines.join('\n'), 'Quotation');
            },
            icon: const Icon(Icons.share_outlined),
            label: const Text('Share'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              Navigator.pop(context);
              final ok = await confirmDialog(
                context,
                'Delete quotation?',
                'This quotation will be removed.',
                confirmLabel: 'Delete',
              );
              if (!ok || !context.mounted) return;
              final done = await runAction(
                context,
                () async => state.api.delete('/quotations/${idOf(r)}'),
                success: 'Quotation deleted',
              );
              if (done) reload();
            },
            icon: const Icon(Icons.delete_outline, color: red),
            label: const Text('Delete', style: TextStyle(color: red)),
          ),
        ],
      );
    },
  );
}
