// Manage: production, reports, staff + permissions, staff ledger, HRM,
// assets, printer settings, online shop, settings, help.
import 'dart:async';

import 'package:flutter/material.dart';

import 'core.dart';
import 'screens_catalog.dart';
import 'screens_finance.dart';

// ------------------------------- Production --------------------------------
class ProductionScreen extends StatefulWidget {
  const ProductionScreen({super.key});
  @override
  State<ProductionScreen> createState() => _ProductionScreenState();
}

class _ProductionScreenState extends State<ProductionScreen> {
  bool _started = false;
  Future<void> _start() async {
    final worker = await chooseParty(
      context,
      title: 'Choose a Worker',
      type: 'worker',
    );
    if (worker == null || !mounted) return;
    setState(() => _started = true);
    final r = await push<bool>(context, ProductionForm(worker: worker));
    if (r == true && mounted) Navigator.pop(context, true);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Production',
    body: _started
        ? const LoadingView()
        : const EmptyView(
            message: 'Choose a worker to start production.',
            icon: Icons.precision_manufacturing_outlined,
          ),
    bottomBar: _started
        ? null
        : SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.person_search_outlined),
                label: const Text('Choose a Worker'),
              ),
            ),
          ),
  );
}

class _InputRow {
  J? product;
  final qty = TextEditingController();
  final cost = TextEditingController();
}

class ProductionForm extends StatefulWidget {
  const ProductionForm({super.key, required this.worker, this.existing});
  final J worker;
  final J? existing;
  @override
  State<ProductionForm> createState() => _ProductionFormState();
}

class _ProductionFormState extends State<ProductionForm> {
  final _formKey = GlobalKey<FormState>();
  final _outputQty = TextEditingController();
  final _charge = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();
  J? _product;
  String _status = 'processing';
  String _chargeType = 'per_piece';
  String? _warehouseId = '';
  List<(String, String)> _warehouses = [('', 'InHouse')];
  final _inputs = <_InputRow>[];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    warehouseOptions().then((w) {
      if (mounted) setState(() => _warehouses = w);
    });
  }

  double get _inputCost => _inputs.fold(
    0,
    (a, r) =>
        a +
        (double.tryParse(r.qty.text.trim()) ?? 0) *
            (double.tryParse(r.cost.text.trim()) ?? 0),
  );

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_product == null) {
      snack(context, 'Select output product', error: true);
      return;
    }
    setState(() => _saving = true);
    final payload = {
      'workerId': idOf(widget.worker),
      'workerName': sOf(widget.worker['name']),
      'productId': idOf(_product!),
      'outputQty': double.tryParse(_outputQty.text.trim()) ?? 0,
      'inputItems': [
        for (final r in _inputs)
          if (r.product != null)
            {
              'productId': idOf(r.product!),
              'name': sOf(r.product!['name']),
              'qty': double.tryParse(r.qty.text.trim()) ?? 0,
              'costPrice': double.tryParse(r.cost.text.trim()) ?? 0,
              'amount':
                  (double.tryParse(r.qty.text.trim()) ?? 0) *
                  (double.tryParse(r.cost.text.trim()) ?? 0),
            },
      ],
      if (_warehouseId != null && _warehouseId!.isNotEmpty)
        'warehouseId': _warehouseId,
      'status': _status,
      'charge': double.tryParse(_charge.text.trim()) ?? 0,
      'chargeType': _chargeType,
      'reference': _reference.text.trim(),
      'note': _note.text.trim(),
    };
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        await state.api.patch('/production/${idOf(widget.existing!)}', payload);
      } else {
        await state.api.post('/production', payload);
      }
    }, success: 'Production saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Add Production',
    formKey: _formKey,
    saving: _saving,
    onSave: _save,
    children: [
      Card(
        child: ListTile(
          leading: AvatarCircle(name: sOf(widget.worker['name'])),
          title: Text(
            sOf(widget.worker['name']),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text('Worker • ${sOf(widget.worker['phone'])}'),
        ),
      ),
      const SizedBox(height: 14),
      const FieldLabel('Output Product', required: true),
      OutlinedButton.icon(
        onPressed: () async {
          final p = await chooseProduct(
            context,
            title: 'Select Output Product',
          );
          if (p != null) setState(() => _product = p);
        },
        icon: const Icon(Icons.inventory_2_outlined),
        label: Text(
          _product == null ? 'Select Product' : sOf(_product!['name']),
        ),
      ),
      const SizedBox(height: 14),
      numField(
        _outputQty,
        _product != null && isWeightProduct(_product!)
            ? 'Output Qty (KG)'
            : 'Output Qty',
        required: true,
      ),
      DropField<String>(
        label: 'Warehouse',
        value: _warehouseId ?? '',
        items: dropItems(_warehouses),
        onChanged: (v) => setState(() => _warehouseId = v),
      ),
      const SectionTitle('Input Items (Raw Material)'),
      for (var i = 0; i < _inputs.length; i++) ...[
        Row(
          children: [
            Expanded(
              flex: 3,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final p = await chooseProduct(
                    context,
                    title: 'Select Input Product',
                  );
                  if (p != null) {
                    setState(() {
                      _inputs[i].product = p;
                      _inputs[i].cost.text = dOf(
                        p['costPrice'],
                      ).toStringAsFixed(0);
                    });
                  }
                },
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(
                  _inputs[i].product == null
                      ? 'Select Product'
                      : sOf(_inputs[i].product!['name']),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.remove_circle_outline, color: red),
              onPressed: () => setState(() => _inputs.removeAt(i)),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: numField(
                _inputs[i].qty,
                'Qty (KG)',
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: numField(
                _inputs[i].cost,
                'Cost / unit',
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
      ],
      OutlinedButton.icon(
        onPressed: () => setState(() => _inputs.add(_InputRow())),
        icon: const Icon(Icons.add),
        label: const Text('Add Input Item'),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: numField(
              _charge,
              'Worker Charge',
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropField<String>(
              label: 'Charge Type',
              value: _chargeType,
              items: dropItems(const [
                ('per_piece', 'Per Piece'),
                ('per_kg', 'Per KG'),
                ('per_day', 'Per Day'),
                ('fixed', 'Fixed'),
              ]),
              onChanged: (v) => setState(() => _chargeType = v ?? 'per_piece'),
            ),
          ),
        ],
      ),
      DropField<String>(
        label: 'Status',
        value: _status,
        items: dropItems(const [
          ('processing', 'Processing'),
          ('received', 'Received (add to stock)'),
          ('transferred', 'Transferred'),
          ('cancelled', 'Cancelled'),
        ]),
        onChanged: (v) => setState(() => _status = v ?? 'processing'),
      ),
      akField(_reference, 'Reference Number'),
      akField(_note, 'Note (Optional)', maxLines: 2),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              SummaryRow('Input Cost', money(_inputCost)),
              SummaryRow(
                'Worker Charge',
                money(double.tryParse(_charge.text.trim()) ?? 0),
              ),
              const Divider(),
              SummaryRow(
                'Total Production Cost',
                money(_inputCost + (double.tryParse(_charge.text.trim()) ?? 0)),
                bold: true,
                color: primary,
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class ProductionListScreen extends StatefulWidget {
  const ProductionListScreen({super.key});
  @override
  State<ProductionListScreen> createState() => _ProductionListScreenState();
}

class _ProductionListScreenState extends State<ProductionListScreen> {
  int _tab = 0;
  String _q = '';
  late Future<List<J>> _future;
  static const _statuses = [
    null,
    'processing',
    'received',
    'transferred',
    'cancelled',
  ];

  Future<List<J>> _load() async => asList(
    await state.api.get(
      '/production${queryOf({'status': _statuses[_tab], 'search': _q.isEmpty ? null : _q, 'limit': '300'})}',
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
      () async => state.api.patch('/production/${idOf(row)}/status', {
        'status': status,
      }),
      success: 'Production ${titleCase(status)}',
    );
    if (done) _reload();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Production List',
    fab: FloatingActionButton(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      onPressed: () async {
        final r = await push<bool>(context, const ProductionScreen());
        if (r == true) _reload();
      },
      child: const Icon(Icons.add),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              ChipTabs(
                labels: const [
                  'All',
                  'Processing',
                  'Received',
                  'Transferred',
                  'Cancelled',
                ],
                index: _tab,
                onChanged: (i) {
                  _tab = i;
                  _reload();
                },
              ),
              const SizedBox(height: 10),
              SearchField(
                hint: 'Search by invoice, name or phone',
                onChanged: (v) {
                  _q = v;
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
            emptyMessage: 'No production records here.',
            emptyIcon: Icons.precision_manufacturing_outlined,
            builder: (rows) => ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final r = rows[i];
                return RowCard(
                  title: sOf(r['productName'], 'Production'),
                  subtitle:
                      'Worker: ${sOf(r['workerName'])} • Output ${qtyFmt(dOf(r['outputQty']))} • ${dateFmt(r['date'])}',
                  trailing: money(dOf(r['totalCost'])),
                  trailingSub: titleCase(sOf(r['status'], 'processing')),
                  leading: const IconBadge(
                    icon: Icons.precision_manufacturing_outlined,
                    color: purple,
                  ),
                  onTap: () => detailSheet(
                    context,
                    title: sOf(r['productName'], 'Production'),
                    rows: [
                      ('Worker', sOf(r['workerName'])),
                      ('Output Qty', qtyFmt(dOf(r['outputQty']))),
                      ('Charge', money(dOf(r['charge']))),
                      ('Total Cost', money(dOf(r['totalCost']))),
                      ('Status', titleCase(sOf(r['status'], 'processing'))),
                      ('Date', dateFmt(r['date'])),
                      if (sOf(r['reference']).isNotEmpty)
                        ('Reference', sOf(r['reference'])),
                      for (final inp in asList(r['inputItems']))
                        (
                          'Input: ${sOf(inp['name'])}',
                          '${qtyFmt(dOf(inp['qty']))} • ${money(dOf(inp['amount']))}',
                        ),
                    ],
                    actions: [
                      for (final s in [
                        'processing',
                        'received',
                        'transferred',
                        'cancelled',
                      ])
                        if (sOf(r['status']) != s)
                          OutlinedButton(
                            onPressed: () {
                              Navigator.pop(context);
                              _setStatus(r, s);
                            },
                            child: Text(titleCase(s)),
                          ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
}

// --------------------------------- Reports ---------------------------------
const reportCatalog = <(String, String, IconData)>[
  ('sale', 'Sale Report', Icons.point_of_sale_outlined),
  ('item-wise', 'Item Wise Sales', Icons.list_alt_outlined),
  ('purchase', 'Purchase Report', Icons.local_shipping_outlined),
  ('loss-profit', 'Loss / Profit', Icons.trending_up),
  ('stock', 'My Stock', Icons.inventory_2_outlined),
  ('low-stock', 'Low Stock', Icons.warning_amber_outlined),
  ('due', 'Due Report', Icons.account_balance_wallet_outlined),
  ('due-collection', 'Due Collection', Icons.payments_outlined),
  ('supplier-due', 'Supplier Due', Icons.handshake_outlined),
  ('transaction', 'Transaction Report', Icons.receipt_long_outlined),
  ('income', 'Income Report', Icons.south_west),
  ('expense', 'Expense Report', Icons.north_east),
  ('products', 'Products Report', Icons.inventory_outlined),
  ('sale-return', 'Sale Return', Icons.assignment_return_outlined),
  ('purchase-return', 'Purchase Return', Icons.assignment_returned_outlined),
  ('ledger', 'Ledger Report', Icons.menu_book_outlined),
  ('parties-ledger', 'Parties Ledger', Icons.people_outline),
  ('staff-ledger', 'Staff Ledger', Icons.badge_outlined),
  ('damage', 'Damage Report', Icons.report_problem_outlined),
  ('adjustment', 'Stock Adjustment', Icons.tune_outlined),
  ('transfer', 'Stock Transfer', Icons.swap_horiz_outlined),
  ('warehouse', 'Warehouse Report', Icons.warehouse_outlined),
  ('loan', 'Loan Report', Icons.handshake_outlined),
  ('invest', 'Invest Report', Icons.savings_outlined),
  ('asset', 'Asset Management', Icons.domain_outlined),
  ('tax', 'Tax Rates', Icons.percent_outlined),
  ('hrm', 'HRM Report', Icons.groups_outlined),
  ('production', 'Production Report', Icons.precision_manufacturing_outlined),
  ('online-orders', 'Online Orders', Icons.storefront_outlined),
];

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Reports',
    body: GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.88,
      ),
      itemCount: reportCatalog.length,
      itemBuilder: (_, i) {
        final (name, label, icon) = reportCatalog[i];
        final color = tileColors[i % tileColors.length];
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => name == 'loss-profit'
                ? push(context, const LossProfitScreen())
                : push(
                    context,
                    ReportDetailScreen(reportName: name, title: label),
                  ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconBadge(icon: icon, color: color, size: 48),
                  const SizedBox(height: 9),
                  Text(
                    label,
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
  );
}

class ReportDetailScreen extends StatefulWidget {
  const ReportDetailScreen({
    super.key,
    required this.reportName,
    required this.title,
  });
  final String reportName;
  final String title;
  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  PeriodSelection _period = PeriodSelection(Period.monthly);
  String _q = '';
  late Future<J> _future;

  Future<J> _load() async => asMap(
    unwrap(
      await state.api.get(
        '/reports/${widget.reportName}${queryOf(_period.params)}',
      ),
    ),
  );
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  String _rowTitle(J r) {
    for (final k in [
      'invoiceNo',
      'name',
      'productName',
      'title',
      'quotationNo',
      'workerName',
      'label',
    ]) {
      if (sOf(r[k]).isNotEmpty) return sOf(r[k]);
    }
    final party = asMap(
      r['party'] ?? r['customer'] ?? r['supplier'] ?? r['product'],
    );
    if (sOf(party['name']).isNotEmpty) return sOf(party['name']);
    return titleCase(widget.reportName);
  }

  double? _rowAmount(J r) {
    for (final k in [
      'total',
      'amount',
      'balance',
      'stockValue',
      'value',
      'netProfit',
      'currentValue',
    ]) {
      if (r[k] is num) return dOf(r[k]);
    }
    return null;
  }

  String _rowSubtitle(J r) {
    final parts = <String>[];
    if (sOf(r['date']).isNotEmpty) parts.add(dateFmt(r['date']));
    if (sOf(r['createdAt']).isNotEmpty && sOf(r['date']).isEmpty) {
      parts.add(dateFmt(r['createdAt']));
    }
    if (r['qty'] is num) parts.add('Qty ${qtyFmt(dOf(r['qty']))}');
    if (r['quantity'] is num) parts.add('Qty ${qtyFmt(dOf(r['quantity']))}');
    if (sOf(r['status']).isNotEmpty) parts.add(titleCase(sOf(r['status'])));
    if (sOf(r['type']).isNotEmpty) parts.add(titleCase(sOf(r['type'])));
    if (sOf(r['reason']).isNotEmpty) parts.add(sOf(r['reason']));
    if (sOf(r['note']).isNotEmpty) parts.add(sOf(r['note']));
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: widget.title,
    actions: [
      IconButton(
        icon: const Icon(Icons.download_outlined),
        tooltip: 'Copy report as CSV',
        onPressed: () async {
          final data = await _future;
          final rows = asList(data['rows']);
          final lines = [
            'Title,Detail,Amount',
            for (final r in rows)
              '${_rowTitle(r)},${_rowSubtitle(r)},${_rowAmount(r) ?? ''}',
          ];
          if (context.mounted) {
            copyText(context, lines.join('\n'), '${widget.title} CSV');
          }
        },
      ),
    ],
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              PeriodFilter(
                selection: _period,
                onChanged: (p) {
                  _period = p;
                  _reload();
                },
              ),
              const SizedBox(height: 10),
              SearchField(
                hint: 'Search in report',
                onChanged: (v) => setState(() => _q = v.toLowerCase()),
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<J>(
            future: _future,
            onRetry: _reload,
            builder: (data) {
              var rows = asList(data['rows']);
              if (_q.isNotEmpty) {
                rows = rows
                    .where(
                      (r) => '${_rowTitle(r)} ${_rowSubtitle(r)}'
                          .toLowerCase()
                          .contains(_q),
                    )
                    .toList();
              }
              final totals = asMap(data['totals']);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  if (totals.isNotEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            for (final e in totals.entries)
                              if (e.value is num)
                                SummaryRow(
                                  titleCase(e.key),
                                  e.key.toLowerCase().contains('count') ||
                                          e.key.toLowerCase().contains('qty')
                                      ? qtyFmt(dOf(e.value))
                                      : money(dOf(e.value)),
                                  bold:
                                      e.key == 'total' || e.key == 'netProfit',
                                ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (rows.isEmpty)
                    const SizedBox(
                      height: 220,
                      child: EmptyView(
                        message: 'No data in this period.',
                        icon: Icons.assessment_outlined,
                      ),
                    ),
                  for (final r in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RowCard(
                        title: _rowTitle(r),
                        subtitle: _rowSubtitle(r),
                        trailing: _rowAmount(r) == null
                            ? null
                            : money(_rowAmount(r)!),
                        leading: AvatarCircle(
                          name: _rowTitle(r),
                          icon: Icons.assessment_outlined,
                        ),
                        onTap: () => detailSheet(
                          context,
                          title: _rowTitle(r),
                          rows: [
                            for (final e in r.entries)
                              if (e.value is num || e.value is String)
                                if (!e.key.startsWith('_') &&
                                    e.key != 'businessId' &&
                                    e.key != '__v')
                                  (
                                    titleCase(e.key),
                                    e.value is num
                                        ? numFmt(dOf(e.value))
                                        : sOf(e.value),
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

// ---------------------------------- Staff ----------------------------------
const permissionGroups = <String, List<String>>{
  'Basic Permissions': ['dashboard:read', 'products:read', 'parties:read'],
  'Sales & Parties': [
    'sales:read',
    'sales:write',
    'parties:read',
    'parties:write',
    'due:read',
    'due:write',
    'income:read',
    'income:write',
  ],
  'Inventory Management': [
    'products:read',
    'products:write',
    'stock:read',
    'stock:write',
  ],
  'Financial Management': [
    'accounts:read',
    'accounts:write',
    'income:read',
    'income:write',
    'reports:read',
    'dashboard:read',
  ],
  'Loan Management': ['loan:read', 'loan:write', 'invest:read', 'invest:write'],
  'Production Management': [
    'production:read',
    'production:write',
    'hrm:read',
    'hrm:write',
  ],
  'Reports Detail Permissions': [
    'reports:read',
    'staff:read',
    'online_shop:read',
    'online_shop:write',
  ],
};

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  int _tab = 0;
  static const _roles = [null, 'admin', 'manager', 'cashier', 'staff'];
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Staff List',
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: ChipTabs(
            labels: const ['All', 'Admin', 'Manager', 'Cashier', 'Staff'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ),
        Expanded(
          child: CrudList(
            embedded: true,
            title: 'Staff',
            path: '/staff',
            icon: Icons.badge_outlined,
            searchHint: 'Search staff',
            emptyMessage: 'No staff yet. Tap Add Staff.',
            fabLabel: 'Add Staff',
            canDelete: false,
            clientFilter: (r) =>
                _roles[_tab] == null || sOf(r['role']) == _roles[_tab],
            tileTitle: (r) => sOf(r['name'], sOf(r['email'], 'Staff')),
            tileSubtitle: (r) =>
                '${sOf(r['email'])} • ${titleCase(sOf(r['role']))}${sOf(r['title']).isEmpty ? '' : ' • ${sOf(r['title'])}'}',
            tileTrailing: (r) => titleCase(sOf(r['role'])),
            formBuilder: (_) => const StaffForm(),
            onTap: (r, reload) async {
              await detailSheet(
                context,
                title: sOf(r['name'], 'Staff'),
                rows: [
                  ('Email', sOf(r['email'])),
                  ('Role', titleCase(sOf(r['role']))),
                  ('Title', sOf(r['title'], '—')),
                  ('Status', titleCase(sOf(r['status'], 'active'))),
                  (
                    'Permissions',
                    (r['permissions'] is List &&
                            (r['permissions'] as List).isNotEmpty)
                        ? (r['permissions'] as List).join(', ')
                        : 'Role defaults',
                  ),
                ],
                actions: [
                  FilledButton.icon(
                    onPressed: () async {
                      Navigator.pop(context);
                      final res = await push<bool>(
                        context,
                        StaffForm(existing: r),
                      );
                      if (res == true) reload();
                    },
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      push(context, StaffLedgerDetailScreen(staff: r));
                    },
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text('Ledger'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(context);
                      final ok = await confirmDialog(
                        context,
                        'Remove staff?',
                        'This user will lose access to this business.',
                        confirmLabel: 'Remove',
                      );
                      if (!ok || !context.mounted) return;
                      final done = await runAction(
                        context,
                        () async =>
                            state.api.delete('/staff/${sOf(r['userId'])}'),
                        success: 'Staff removed',
                      );
                      if (done) reload();
                    },
                    icon: const Icon(Icons.delete_outline, color: red),
                    label: const Text('Remove', style: TextStyle(color: red)),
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

class StaffForm extends StatefulWidget {
  const StaffForm({super.key, this.existing});
  final J? existing;
  @override
  State<StaffForm> createState() => _StaffFormState();
}

class _StaffFormState extends State<StaffForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _title = TextEditingController();
  String _role = 'staff';
  String? _storeId;
  List<(String, String)> _stores = [];
  bool _allPermissions = false;
  final _permissions = <String>{};
  List<String> _catalog = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = sOf(e['name']);
      _email.text = sOf(e['email']);
      _title.text = sOf(e['title']);
      _role = sOf(e['role'], 'staff');
      _storeId = sOf(e['storeId']).isEmpty ? null : sOf(e['storeId']);
      if (e['permissions'] is List) {
        _permissions.addAll((e['permissions'] as List).map((x) => '$x'));
      }
    }
    state.api.listOrEmpty('/stores').then((rows) {
      if (mounted) {
        setState(
          () => _stores = [for (final s in rows) (idOf(s), sOf(s['name']))],
        );
      }
    });
    state.api.mapOrEmpty('/permissions').then((data) {
      if (mounted && data['permissions'] is List) {
        setState(
          () => _catalog = (data['permissions'] as List)
              .map((x) => '$x')
              .toList(),
        );
      }
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (widget.existing == null && _password.text != _confirm.text) {
      snack(context, 'Password and confirm password do not match', error: true);
      return;
    }
    final permissions = _allPermissions
        ? (_catalog.isEmpty
              ? permissionGroups.values.expand((e) => e).toSet().toList()
              : _catalog)
        : _permissions.toList();
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        await state.api.patch('/staff/${sOf(widget.existing!['userId'])}', {
          'role': _role,
          'title': _title.text.trim(),
          if (_storeId != null) 'storeId': _storeId,
          'permissions': permissions,
        });
      } else {
        await state.api.post('/staff', {
          'name': _name.text.trim(),
          'email': _email.text.trim(),
          'password': _password.text,
          'confirmPassword': _confirm.text,
          'role': _role,
          'title': _title.text.trim(),
          if (_storeId != null) 'storeId': _storeId,
          'permissions': permissions,
        });
      }
    }, success: 'Staff saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: widget.existing != null ? 'Edit Staff' : 'Add Staff',
    formKey: _formKey,
    saving: _saving,
    saveLabel: widget.existing != null ? 'Save' : 'Create',
    onSave: _save,
    children: [
      if (widget.existing == null) ...[
        akField(_name, 'Name', required: true, icon: Icons.person_outline),
        akField(
          _email,
          'Email',
          required: true,
          icon: Icons.email_outlined,
          keyboard: TextInputType.emailAddress,
        ),
        PasswordField(controller: _password, label: 'Password'),
        PasswordField(
          controller: _confirm,
          label: 'Confirm Password',
          validator: (v) =>
              v != _password.text ? 'Passwords do not match' : null,
        ),
      ] else ...[
        akField(_name, 'Name'),
        akField(_email, 'Email'),
      ],
      DropField<String>(
        label: 'User Role',
        required: true,
        value: _role,
        items: dropItems(const [
          ('admin', 'Admin — all access'),
          ('manager', 'Manager'),
          ('cashier', 'Cashier — POS & dues'),
          ('staff', 'Staff — granted permissions only'),
        ]),
        onChanged: (v) => setState(() => _role = v ?? 'staff'),
      ),
      akField(
        _title,
        'User Title',
        required: true,
        hint: 'e.g. Salesman, Accountant',
      ),
      DropField<String>(
        label: 'Select Store',
        required: true,
        value: _storeId,
        hint: 'Select store',
        items: dropItems(_stores),
        onChanged: (v) => setState(() => _storeId = v),
      ),
      SwitchRow(
        label: 'All Permission',
        subtitle: 'Grant every permission in the catalog',
        value: _allPermissions,
        onChanged: (v) => setState(() => _allPermissions = v),
      ),
      if (!_allPermissions)
        for (final group in permissionGroups.entries)
          Card(
            child: ExpansionTile(
              title: Text(
                group.key,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${group.value.where(_permissions.contains).length}/${group.value.length} selected',
                style: const TextStyle(fontSize: 12),
              ),
              children: [
                for (final perm in group.value)
                  CheckboxListTile(
                    dense: true,
                    title: Text(perm, style: const TextStyle(fontSize: 13.5)),
                    value: _permissions.contains(perm),
                    activeColor: primary,
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _permissions.add(perm);
                      } else {
                        _permissions.remove(perm);
                      }
                    }),
                  ),
              ],
            ),
          ),
    ],
  );
}

// ------------------------------ Staff ledger -------------------------------
class StaffLedgerScreen extends StatelessWidget {
  const StaffLedgerScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Staff Ledger',
    path: '/staff',
    icon: Icons.menu_book_outlined,
    searchHint: 'Search staff',
    emptyMessage: 'No Staff Ledger Found',
    canDelete: false,
    tileTitle: (r) => sOf(r['name'], sOf(r['email'], 'Staff')),
    tileSubtitle: (r) =>
        '${titleCase(sOf(r['role']))}${sOf(r['title']).isEmpty ? '' : ' • ${sOf(r['title'])}'} • ${sOf(r['email'])}',
    onTap: (r, _) => push(context, StaffLedgerDetailScreen(staff: r)),
  );
}

class StaffLedgerDetailScreen extends StatefulWidget {
  const StaffLedgerDetailScreen({super.key, required this.staff});
  final J staff;
  @override
  State<StaffLedgerDetailScreen> createState() =>
      _StaffLedgerDetailScreenState();
}

class _StaffLedgerDetailScreenState extends State<StaffLedgerDetailScreen> {
  int _tab = 0;
  PeriodSelection _period = PeriodSelection(Period.all);
  late Future<J> _future;
  static const _tabs = [
    'Sale',
    'Purchase',
    'Due',
    'Expense',
    'Income',
    'Invest',
    'Loan',
    'Production',
    'Transaction',
  ];
  static const _keys = [
    'sale',
    'purchase',
    'due',
    'expense',
    'income',
    'invest',
    'loan',
    'production',
    'transaction',
  ];

  Future<J> _load() async => asMap(
    unwrap(
      await state.api.get(
        '/staff/${sOf(widget.staff['userId'])}/ledger${queryOf(_period.params)}',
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
  Widget build(BuildContext context) => AkScaffold(
    title: '${sOf(widget.staff['name'], 'Staff')} — Ledger',
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              ChipTabs(
                labels: _tabs,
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
            ],
          ),
        ),
        Expanded(
          child: AsyncView<J>(
            future: _future,
            onRetry: _reload,
            builder: (data) {
              final summary = asMap(data['summary']);
              final rows = asList(asMap(data['tabs'])[_keys[_tab]]);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          SummaryRow(
                            'Sales (${summary['salesCount'] ?? 0})',
                            money(dOf(summary['salesTotal'])),
                            color: green,
                          ),
                          SummaryRow(
                            'Purchases (${summary['purchasesCount'] ?? 0})',
                            money(dOf(summary['purchasesTotal'])),
                          ),
                          SummaryRow(
                            'Due Collected',
                            money(dOf(summary['dueCollected'])),
                            color: green,
                          ),
                          SummaryRow(
                            'Income',
                            money(dOf(summary['incomeTotal'])),
                            color: green,
                          ),
                          SummaryRow(
                            'Expenses',
                            money(dOf(summary['expensesTotal'])),
                            color: red,
                          ),
                          SummaryRow(
                            'Production Count',
                            '${summary['productionCount'] ?? 0}',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (rows.isEmpty)
                    const SizedBox(
                      height: 220,
                      child: EmptyView(
                        message: 'No Staff Ledger Found',
                        icon: Icons.menu_book_outlined,
                      ),
                    ),
                  for (final r in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RowCard(
                        title: sOf(
                          r['invoiceNo'],
                          sOf(
                            r['title'],
                            sOf(r['note'], titleCase(_keys[_tab])),
                          ),
                        ),
                        subtitle:
                            '${dateFmt(r['date'] ?? r['createdAt'])} • ${titleCase(_keys[_tab])}',
                        trailing: money(
                          dOf(r['total'] != 0 ? r['total'] : r['amount']),
                        ),
                        leading: IconBadge(
                          icon: Icons.receipt_long_outlined,
                          color: colorFor(_keys[_tab]),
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

// ----------------------------------- HRM -----------------------------------
Future<List<(String, String)>> _employeeOptions() async {
  final rows = await state.api.listOrEmpty('/hrm/employees?limit=200');
  return [for (final r in rows) (idOf(r), sOf(r['name']))];
}

class HrmScreen extends StatelessWidget {
  const HrmScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final tiles = <(String, IconData, Widget)>[
      ('Employee List', Icons.people_outline, const EmployeeScreen()),
      ('Attendance', Icons.fact_check_outlined, const AttendanceScreen()),
      ('Leave', Icons.event_busy_outlined, const LeaveScreen()),
      ('Payroll', Icons.payments_outlined, const PayrollScreen()),
      ('Holiday', Icons.celebration_outlined, const HolidayScreen()),
      ('Department', Icons.domain_outlined, const DepartmentScreen()),
      ('Designation', Icons.work_outline, const DesignationScreen()),
    ];
    return AkScaffold(
      title: 'HRM',
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.88,
        ),
        itemCount: tiles.length,
        itemBuilder: (_, i) {
          final color = tileColors[i % tileColors.length];
          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => push(context, tiles[i].$3),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconBadge(icon: tiles[i].$2, color: color, size: 50),
                    const SizedBox(height: 10),
                    Text(
                      tiles[i].$1,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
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
  }
}

class EmployeeScreen extends StatelessWidget {
  const EmployeeScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Employee List',
    path: '/hrm/employees',
    icon: Icons.people_outline,
    searchHint: 'Search employees by name or phone',
    emptyMessage: 'No employees yet. Tap Add Employee.',
    fabLabel: 'Add Employee',
    tileTitle: (r) => sOf(r['name'], 'Employee'),
    tileSubtitle: (r) =>
        '${sOf(r['designation'], 'Employee')}${sOf(r['department']).isEmpty ? '' : ' • ${sOf(r['department'])}'} • ${sOf(r['phone'])} • ${titleCase(sOf(r['status'], 'active'))}',
    tileTrailing: (r) => money(dOf(r['salary'])),
    tileTrailingSub: (r) => 'Salary',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Employee' : 'Add Employee',
      path: '/hrm/employees',
      existing: existing,
      specs: [
        const FSpec('name', 'Employee Name', required: true),
        const FSpec('phone', 'Phone', type: 'phone', required: true),
        const FSpec('email', 'Email', type: 'email'),
        const FSpec('address', 'Address', type: 'textarea'),
        FSpec(
          'departmentId',
          'Department',
          type: 'dropdown',
          optionsLoader: () async {
            final rows = await state.api.listOrEmpty('/hrm/departments');
            return [for (final r in rows) (idOf(r), sOf(r['name']))];
          },
        ),
        FSpec(
          'designationId',
          'Designation',
          type: 'dropdown',
          optionsLoader: () async {
            final rows = await state.api.listOrEmpty('/hrm/designations');
            return [for (final r in rows) (idOf(r), sOf(r['name']))];
          },
        ),
        const FSpec('salary', 'Monthly Salary', type: 'num'),
        const FSpec('joiningDate', 'Joining Date', type: 'date'),
        const FSpec(
          'status',
          'Status',
          type: 'dropdown',
          options: [
            ('active', 'Active'),
            ('inactive', 'Inactive'),
            ('left', 'Left'),
          ],
          defaultValue: 'active',
        ),
        const FSpec('note', 'Note (Optional)', type: 'textarea'),
      ],
    ),
  );
}

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Attendance',
    path: '/hrm/attendance',
    icon: Icons.fact_check_outlined,
    searchHint: 'Search attendance',
    emptyMessage: 'No attendance records yet.',
    fabLabel: 'Add Attendance',
    actions: [
      IconButton(
        icon: const Icon(Icons.done_all_outlined),
        tooltip: 'Mark all present today',
        onPressed: () async {
          final employees = await state.api.listOrEmpty(
            '/hrm/employees?limit=200',
          );
          if (employees.isEmpty) {
            if (context.mounted) {
              snack(context, 'Add employees first.', error: true);
            }
            return;
          }
          if (!context.mounted) return;
          final ok = await confirmDialog(
            context,
            'Mark all present?',
            '${employees.length} employee(s) will be marked present for today.',
          );
          if (!ok || !context.mounted) return;
          final done = await runAction(context, () async {
            await state.api.post('/hrm/attendance/bulk', {
              'rows': [
                for (final e in employees)
                  {
                    'employeeId': idOf(e),
                    'date': isoDate(DateTime.now()),
                    'status': 'present',
                  },
              ],
            });
          }, success: 'Attendance marked for today');
          if (done && context.mounted) setState(() {});
        },
      ),
    ],
    tileTitle: (r) => titleCase(sOf(r['status'], 'present')),
    tileSubtitle: (r) =>
        '${dateFmt(r['date'])}${sOf(r['checkIn']).isEmpty ? '' : ' • In ${sOf(r['checkIn'])}'}${sOf(r['checkOut']).isEmpty ? '' : ' • Out ${sOf(r['checkOut'])}'}',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Attendance' : 'Add Attendance',
      path: '/hrm/attendance',
      existing: existing,
      specs: [
        FSpec(
          'employeeId',
          'Employee',
          type: 'dropdown',
          required: true,
          optionsLoader: _employeeOptions,
        ),
        const FSpec('date', 'Date', type: 'date'),
        const FSpec(
          'status',
          'Status',
          type: 'dropdown',
          options: [
            ('present', 'Present'),
            ('absent', 'Absent'),
            ('late', 'Late'),
            ('half_day', 'Half Day'),
            ('leave', 'Leave'),
            ('holiday', 'Holiday'),
          ],
          defaultValue: 'present',
        ),
        const FSpec('checkIn', 'Check In (e.g. 09:00)'),
        const FSpec('checkOut', 'Check Out (e.g. 17:00)'),
        const FSpec('note', 'Note (Optional)'),
      ],
    ),
  );
}

class LeaveScreen extends StatelessWidget {
  const LeaveScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Leave',
    path: '/hrm/leave',
    icon: Icons.event_busy_outlined,
    searchHint: 'Search leave',
    emptyMessage: 'No leave records yet.',
    fabLabel: 'Add Leave',
    tileTitle: (r) => '${titleCase(sOf(r['type'], 'Leave'))} Leave',
    tileSubtitle: (r) =>
        '${dateFmt(r['fromDate'])} → ${dateFmt(r['toDate'])} • ${dOf(r['days']).toStringAsFixed(0)} day(s) • ${titleCase(sOf(r['status'], 'pending'))}',
    tileTrailing: (r) => titleCase(sOf(r['status'], 'pending')),
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Leave' : 'Add Leave',
      path: '/hrm/leave',
      existing: existing,
      specs: [
        FSpec(
          'employeeId',
          'Employee',
          type: 'dropdown',
          required: true,
          optionsLoader: _employeeOptions,
        ),
        const FSpec(
          'type',
          'Leave Type',
          type: 'dropdown',
          options: [
            ('casual', 'Casual'),
            ('sick', 'Sick'),
            ('annual', 'Annual'),
            ('unpaid', 'Unpaid'),
          ],
          defaultValue: 'casual',
        ),
        const FSpec('fromDate', 'From Date', type: 'date', required: true),
        const FSpec('toDate', 'To Date', type: 'date', required: true),
        const FSpec('reason', 'Reason', type: 'textarea'),
        const FSpec(
          'status',
          'Status',
          type: 'dropdown',
          options: [
            ('pending', 'Pending'),
            ('approved', 'Approved'),
            ('rejected', 'Rejected'),
          ],
          defaultValue: 'pending',
        ),
      ],
    ),
  );
}

class PayrollScreen extends StatelessWidget {
  const PayrollScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Payroll',
    path: '/hrm/payroll',
    icon: Icons.payments_outlined,
    searchHint: 'Search by month (YYYY-MM)',
    emptyMessage: 'No payroll records yet.',
    fabLabel: 'Add Payroll',
    tileTitle: (r) => 'Payroll ${sOf(r['month'])}',
    tileSubtitle: (r) =>
        'Basic ${money(dOf(r['basicSalary']))} • ${titleCase(sOf(r['status'], 'pending'))}',
    tileTrailing: (r) => money(dOf(r['netSalary'])),
    tileTrailingSub: (r) => 'Net Salary',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Payroll' : 'Add Payroll',
      path: '/hrm/payroll',
      existing: existing,
      specs: [
        FSpec(
          'employeeId',
          'Employee',
          type: 'dropdown',
          required: true,
          optionsLoader: _employeeOptions,
        ),
        FSpec(
          'month',
          'Month (YYYY-MM)',
          required: true,
          defaultValue:
              '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}',
        ),
        const FSpec(
          'basicSalary',
          'Basic Salary (blank = employee salary)',
          type: 'num',
        ),
        const FSpec('allowances', 'Allowances', type: 'num'),
        const FSpec('overtime', 'Overtime', type: 'num'),
        const FSpec('bonus', 'Bonus', type: 'num'),
        const FSpec('deductions', 'Deductions', type: 'num'),
        const FSpec('advanceDeduction', 'Advance Deduction', type: 'num'),
        const FSpec(
          'status',
          'Status',
          type: 'dropdown',
          options: [('pending', 'Pending'), ('paid', 'Paid')],
          defaultValue: 'pending',
        ),
        FSpec(
          'accountId',
          'Pay From Account',
          type: 'dropdown',
          optionsLoader: accountOptions,
        ),
        const FSpec('note', 'Note (Optional)'),
      ],
    ),
  );
}

class HolidayScreen extends StatelessWidget {
  const HolidayScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Holiday',
    path: '/hrm/holidays',
    icon: Icons.celebration_outlined,
    searchHint: 'Search holidays',
    emptyMessage: 'No holidays added yet.',
    fabLabel: 'Add Holiday',
    tileTitle: (r) => sOf(r['name'], 'Holiday'),
    tileSubtitle: (r) =>
        '${dateFmt(r['date'])}${sOf(r['description']).isEmpty ? '' : ' • ${sOf(r['description'])}'}',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Holiday' : 'Add Holiday',
      path: '/hrm/holidays',
      existing: existing,
      specs: const [
        FSpec('name', 'Holiday Name', required: true),
        FSpec('date', 'Date', type: 'date', required: true),
        FSpec('description', 'Description', type: 'textarea'),
      ],
    ),
  );
}

class DepartmentScreen extends StatelessWidget {
  const DepartmentScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Department',
    path: '/hrm/departments',
    icon: Icons.domain_outlined,
    searchHint: 'Search departments',
    emptyMessage: 'No departments yet.',
    fabLabel: 'Add Department',
    tileTitle: (r) => sOf(r['name'], 'Department'),
    tileSubtitle: (r) => sOf(r['description']),
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Department' : 'Add Department',
      path: '/hrm/departments',
      existing: existing,
      specs: const [
        FSpec('name', 'Department Name', required: true),
        FSpec('description', 'Description', type: 'textarea'),
      ],
    ),
  );
}

class DesignationScreen extends StatelessWidget {
  const DesignationScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Designation',
    path: '/hrm/designations',
    icon: Icons.work_outline,
    searchHint: 'Search designations',
    emptyMessage: 'No designations yet.',
    fabLabel: 'Add Designation',
    tileTitle: (r) => sOf(r['name'], 'Designation'),
    tileSubtitle: (r) => sOf(r['description']),
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Designation' : 'Add Designation',
      path: '/hrm/designations',
      existing: existing,
      specs: [
        const FSpec('name', 'Designation Name', required: true),
        FSpec(
          'departmentId',
          'Department',
          type: 'dropdown',
          optionsLoader: () async {
            final rows = await state.api.listOrEmpty('/hrm/departments');
            return [for (final r in rows) (idOf(r), sOf(r['name']))];
          },
        ),
        const FSpec('description', 'Description', type: 'textarea'),
      ],
    ),
  );
}

// ---------------------------------- Assets ---------------------------------
class AssetsScreen extends StatefulWidget {
  const AssetsScreen({super.key});
  @override
  State<AssetsScreen> createState() => _AssetsScreenState();
}

class _AssetsScreenState extends State<AssetsScreen> {
  int _tab = 0;
  static const _statuses = [null, 'active', 'damaged', 'sold', 'disposed'];
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Asset List',
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: ChipTabs(
            labels: const ['All', 'Active', 'Damaged', 'Sold', 'Disposed'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ),
        Expanded(
          child: CrudList(
            embedded: true,
            title: 'Assets',
            path: '/assets',
            icon: Icons.domain_outlined,
            searchHint: 'Search assets',
            emptyMessage: 'No assets here. Tap Add Asset.',
            fabLabel: 'Add Asset',
            clientFilter: (r) =>
                _statuses[_tab] == null ||
                sOf(r['status'], 'active') == _statuses[_tab],
            tileTitle: (r) => sOf(r['name'], 'Asset'),
            tileSubtitle: (r) =>
                '${sOf(r['category'], 'Asset')} • Bought ${money(dOf(r['purchasePrice']))} • ${titleCase(sOf(r['status'], 'active'))}',
            tileTrailing: (r) => money(dOf(r['currentValue'])),
            tileTrailingSub: (r) => 'Current Value',
            formBuilder: (existing) => AssetForm(existing: existing),
          ),
        ),
      ],
    ),
  );
}

class AssetForm extends StatefulWidget {
  const AssetForm({super.key, this.existing});
  final J? existing;
  @override
  State<AssetForm> createState() => _AssetFormState();
}

class _AssetFormState extends State<AssetForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _purchasePrice = TextEditingController();
  final _depreciation = TextEditingController();
  final _salvage = TextEditingController();
  final _soldPrice = TextEditingController();
  final _note = TextEditingController();
  String? _categoryId;
  String _categoryName = '';
  List<J> _categories = [];
  DateTime? _purchaseDate = DateTime.now();
  bool _existingAsset = false;
  String _status = 'active';
  String _imageUrl = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = sOf(e['name']);
      _code.text = sOf(e['code']);
      _purchasePrice.text = dOf(e['purchasePrice']).toStringAsFixed(0);
      _depreciation.text = dOf(e['depreciationRatePercent']) == 0
          ? ''
          : dOf(e['depreciationRatePercent']).toString();
      _salvage.text = dOf(e['salvageValue']) == 0
          ? ''
          : dOf(e['salvageValue']).toStringAsFixed(0);
      _soldPrice.text = dOf(e['soldPrice']) == 0
          ? ''
          : dOf(e['soldPrice']).toStringAsFixed(0);
      _note.text = sOf(e['note']);
      _categoryId = sOf(e['categoryId']).isEmpty ? null : sOf(e['categoryId']);
      _categoryName = sOf(e['category']);
      _purchaseDate =
          DateTime.tryParse(sOf(e['purchaseDate'])) ?? _purchaseDate;
      _status = sOf(e['status'], 'active');
      _existingAsset = true;
    }
    state.api.listOrEmpty('/asset-categories').then((rows) {
      if (mounted) setState(() => _categories = rows);
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final payload = {
      'name': _name.text.trim(),
      'code': _code.text.trim(),
      if (_categoryId != null) 'categoryId': _categoryId,
      'category': _categoryName,
      'purchasePrice': double.tryParse(_purchasePrice.text.trim()) ?? 0,
      if (_purchaseDate != null) 'purchaseDate': isoDate(_purchaseDate!),
      'depreciationRatePercent':
          double.tryParse(_depreciation.text.trim()) ?? 0,
      'salvageValue': double.tryParse(_salvage.text.trim()) ?? 0,
      'soldPrice': double.tryParse(_soldPrice.text.trim()) ?? 0,
      'status': _status,
      'note': _note.text.trim(),
    };
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        await state.api.patch('/assets/${idOf(widget.existing!)}', payload);
      } else {
        await state.api.post('/assets', payload);
      }
    }, success: 'Asset saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: widget.existing != null ? 'Edit Asset' : 'Add Asset',
    formKey: _formKey,
    saving: _saving,
    onSave: _save,
    children: [
      akField(_name, 'Asset Name', required: true),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: DropField<String>(
              label: 'Asset Category',
              value: _categoryId,
              hint: 'Select category',
              items: dropItems([
                for (final c in _categories) (idOf(c), sOf(c['name'])),
              ]),
              onChanged: (v) => setState(() {
                _categoryId = v;
                _categoryName = sOf(
                  _categories.where((c) => idOf(c) == v).firstOrNull?['name'],
                );
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14, left: 8),
            child: IconButton.filledTonal(
              tooltip: 'Add asset category',
              icon: const Icon(Icons.add),
              onPressed: () async {
                final c = TextEditingController();
                final name = await showDialog<String>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Add Asset Category'),
                    content: TextField(
                      controller: c,
                      decoration: const InputDecoration(
                        labelText: 'Category Name',
                      ),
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
                if (name == null || name.isEmpty || !context.mounted) return;
                await runAction(context, () async {
                  final res = await state.api.post('/asset-categories', {
                    'name': name,
                  });
                  final created = asMap(unwrap(res));
                  setState(() {
                    _categories = [..._categories, created];
                    _categoryId = idOf(created);
                    _categoryName = name;
                  });
                });
              },
            ),
          ),
        ],
      ),
      PhotoPlaceholder(
        label: 'Asset Image',
        url: _imageUrl,
        height: 100,
        onChanged: (v) => setState(() => _imageUrl = v),
      ),
      akField(_code, 'Asset Code (Optional)'),
      DateField(
        label: 'Purchase Date',
        value: _purchaseDate,
        onChanged: (d) => setState(() => _purchaseDate = d),
      ),
      SwitchRow(
        label: 'Is Existing Asset?',
        subtitle: 'Already owned before using AK Traders',
        value: _existingAsset,
        onChanged: (v) => setState(() => _existingAsset = v),
      ),
      numField(_purchasePrice, 'Purchase Price', required: true),
      numField(_depreciation, 'Depreciation Rate (%)'),
      numField(_salvage, 'Salvage Value (Optional)'),
      DropField<String>(
        label: 'Asset Status',
        value: _status,
        items: dropItems(const [
          ('active', 'Active'),
          ('damaged', 'Damaged'),
          ('sold', 'Sold'),
          ('disposed', 'Disposed'),
        ]),
        onChanged: (v) => setState(() => _status = v ?? 'active'),
      ),
      if (_status == 'sold') numField(_soldPrice, 'Sold Price'),
      akField(_note, 'Note (Optional)', maxLines: 2),
    ],
  );
}

// ----------------------------- Printer settings ----------------------------
class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({super.key});
  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  bool _loading = true;
  bool _enabled = false;
  String _paper = '58mm';
  bool _autoPrint = false;
  List<J> _printers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await state.api.mapOrEmpty('/settings');
    final printer = asMap(settings['printer']);
    if (!mounted) return;
    setState(() {
      _enabled = bOf(printer['enabled']);
      _paper = sOf(printer['paperSize'], '58mm');
      _autoPrint = bOf(printer['autoPrint']);
      _printers = asList(printer['printers']);
      _loading = false;
    });
  }

  Future<void> _save() async {
    final ok = await runAction(context, () async {
      await state.api.patch('/settings', {
        'printer': {
          'enabled': _enabled,
          'paperSize': _paper,
          'autoPrint': _autoPrint,
          'printers': _printers,
        },
      });
      await state.loadSettings();
    }, success: 'Printer settings saved');
    if (ok && mounted) _load();
  }

  Future<void> _addPrinter(String type) async {
    final name = TextEditingController();
    final address = TextEditingController();
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add $type Printer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Printer Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: address,
              decoration: InputDecoration(
                labelText: type == 'Network'
                    ? 'IP Address (e.g. 192.168.1.50)'
                    : 'Device / MAC Address',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Printer connection needs the mobile app with a real printer nearby. '
              'The printer is saved here; test printing is not available in this build yet.',
              style: TextStyle(color: muted, fontSize: 12.5),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, name.text.trim().isNotEmpty),
            child: const Text('Save Printer'),
          ),
        ],
      ),
    );
    if (done == true) {
      setState(
        () => _printers = [
          ..._printers,
          {
            'name': name.text.trim(),
            'type': type.toLowerCase(),
            'address': address.text.trim(),
          },
        ],
      );
      await _save();
    }
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Printer Settings',
    body: _loading
        ? const LoadingView()
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            children: [
              SwitchRow(
                label: 'Enable Printing',
                subtitle: 'Receipts can be shared / printed after each sale',
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
              DropField<String>(
                label: 'Paper Size',
                value: _paper,
                items: dropItems(const [
                  ('58mm', '58mm Thermal'),
                  ('80mm', '80mm Thermal'),
                  ('a4', 'A4'),
                ]),
                onChanged: (v) => setState(() => _paper = v ?? '58mm'),
              ),
              SwitchRow(
                label: 'Auto Print Receipt',
                subtitle: 'Print automatically after saving a sale',
                value: _autoPrint,
                onChanged: (v) => setState(() => _autoPrint = v),
              ),
              const SectionTitle('My Printers'),
              if (_printers.isEmpty)
                const SizedBox(
                  height: 150,
                  child: EmptyView(
                    message: 'No printers added yet.',
                    icon: Icons.print_outlined,
                  ),
                ),
              for (var i = 0; i < _printers.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: RowCard(
                    title: sOf(_printers[i]['name'], 'Printer'),
                    subtitle:
                        '${titleCase(sOf(_printers[i]['type']))} • ${sOf(_printers[i]['address'])}',
                    leading: const IconBadge(
                      icon: Icons.print_outlined,
                      color: primary,
                    ),
                    onLongPress: () async {
                      setState(() => _printers.removeAt(i));
                      await _save();
                    },
                  ),
                ),
              const SizedBox(height: 8),
              for (final type in ['Bluetooth', 'Network', 'USB'])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OutlinedButton.icon(
                    onPressed: () => _addPrinter(type),
                    icon: Icon(
                      type == 'Bluetooth'
                          ? Icons.bluetooth_outlined
                          : type == 'Network'
                          ? Icons.wifi_outlined
                          : Icons.usb_outlined,
                    ),
                    label: Text('Add $type Printer'),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => infoDialog(
                  context,
                  'Test Print',
                  'Test printing needs a connected printer in the mobile app. '
                      'Receipt text format (32-column thermal) is ready — use Share / Print on any sale receipt to preview it.',
                ),
                icon: const Icon(Icons.print_outlined),
                label: const Text('Test Print'),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: const Text('Save Printer Settings'),
              ),
            ],
          ),
  );
}

// ------------------------------- Online shop -------------------------------
class OnlineShopScreen extends StatefulWidget {
  const OnlineShopScreen({super.key});
  @override
  State<OnlineShopScreen> createState() => _OnlineShopScreenState();
}

class _OnlineShopScreenState extends State<OnlineShopScreen> {
  late Future<J> _future;
  Future<J> _load() async => asMap(unwrap(await state.api.get('/online-shop')));
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  int _setupDone(J setup) {
    var done = 0;
    if (bOf(setup['enabled'])) done++;
    if (sOf(setup['slug']).isNotEmpty) done++;
    if (sOf(setup['tagline']).isNotEmpty) done++;
    if (asMap(setup['policies']).isNotEmpty) done++;
    return done;
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Online Shop',
    body: AsyncView<J>(
      future: _future,
      onRetry: _reload,
      builder: (data) {
        final setup = asMap(data['setup']);
        final stats = asMap(data['stats']);
        final tiles = <(String, IconData, Widget)>[
          (
            'Setup Checklist ${_setupDone(setup)}/4',
            Icons.checklist_outlined,
            ShopSetupScreen(setup: setup),
          ),
          ('Orders', Icons.shopping_bag_outlined, const ShopOrdersScreen()),
          (
            'Online Products',
            Icons.inventory_2_outlined,
            const ShopProductsScreen(),
          ),
          ('Fraud Check', Icons.shield_outlined, const ShopFraudScreen()),
          (
            'Shop Settings',
            Icons.settings_outlined,
            ShopSetupScreen(setup: setup),
          ),
          ('Theme', Icons.palette_outlined, ShopThemeScreen(setup: setup)),
          (
            'Delivery',
            Icons.local_shipping_outlined,
            const ShopDeliveryScreen(),
          ),
          (
            'Social Marketing',
            Icons.campaign_outlined,
            ShopMarketingScreen(setup: setup),
          ),
          ('Promo Codes', Icons.local_offer_outlined, const ShopPromoScreen()),
          ('Policies', Icons.policy_outlined, ShopPoliciesScreen(setup: setup)),
          (
            'Custom Domain',
            Icons.language_outlined,
            ShopDomainScreen(setup: setup),
          ),
          (
            'Analytics',
            Icons.analytics_outlined,
            ShopAnalyticsScreen(stats: stats),
          ),
          ('Product Reviews', Icons.star_outline, const ShopReviewsScreen()),
          ('Live Chat', Icons.chat_outlined, const ShopLiveChatScreen()),
          (
            'Notifications',
            Icons.notifications_outlined,
            const NotificationSettingsScreen(),
          ),
          (
            'Product Badges',
            Icons.verified_outlined,
            ShopBadgesScreen(setup: setup),
          ),
        ];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [primary, purple]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.storefront,
                        color: Colors.white,
                        size: 32,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sOf(data['businessName'], state.businessName),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              bOf(setup['enabled'])
                                  ? 'Shop is live${sOf(setup['slug']).isEmpty ? '' : ' • /store/${sOf(setup['slug'])}'}'
                                  : 'Shop is not enabled yet',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _shopStat('Orders', '${stats['orders'] ?? 0}'),
                      _shopStat('Pending', '${stats['pendingOrders'] ?? 0}'),
                      _shopStat('Products', '${stats['onlineProducts'] ?? 0}'),
                      _shopStat('Revenue', money(dOf(stats['revenue']))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.86,
              ),
              itemCount: tiles.length,
              itemBuilder: (_, i) {
                final color = tileColors[i % tileColors.length];
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () async {
                      await push(context, tiles[i].$3);
                      _reload();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconBadge(icon: tiles[i].$2, color: color, size: 46),
                          const SizedBox(height: 8),
                          Text(
                            tiles[i].$1,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    ),
  );

  Widget _shopStat(String label, String value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11.5),
        ),
      ],
    ),
  );
}

Future<bool> _patchShop(
  BuildContext context,
  J patch, {
  String success = 'Shop settings saved',
}) => runAction(context, () async {
  await state.api.patch('/online-shop', patch);
}, success: success);

class ShopSetupScreen extends StatefulWidget {
  const ShopSetupScreen({super.key, required this.setup});
  final J setup;
  @override
  State<ShopSetupScreen> createState() => _ShopSetupScreenState();
}

class _ShopSetupScreenState extends State<ShopSetupScreen> {
  late bool _enabled = bOf(widget.setup['enabled']);
  late final _slug = TextEditingController(text: sOf(widget.setup['slug']));
  late final _tagline = TextEditingController(
    text: sOf(widget.setup['tagline']),
  );
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final checks = <(String, bool)>[
      ('Enable online shop', _enabled),
      ('Set shop slug (link name)', _slug.text.trim().isNotEmpty),
      ('Add tagline', _tagline.text.trim().isNotEmpty),
      ('Add shop policies', asMap(widget.setup['policies']).isNotEmpty),
    ];
    final done = checks.where((c) => c.$2).length;
    return FormScaffold(
      title: 'Shop Setup',
      saving: _saving,
      onSave: () async {
        setState(() => _saving = true);
        final ok = await _patchShop(context, {
          'enabled': _enabled,
          'slug': _slug.text.trim(),
          'tagline': _tagline.text.trim(),
        });
        if (mounted) setState(() => _saving = false);
        if (ok && context.mounted) Navigator.pop(context, true);
      },
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Setup Checklist $done/4',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: done / 4,
                  color: primary,
                  backgroundColor: lineColor,
                  minHeight: 8,
                ),
                const SizedBox(height: 12),
                for (final c in checks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(
                          c.$2
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: c.$2 ? green : muted,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          c.$1,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        SwitchRow(
          label: 'Enable Online Shop',
          subtitle: 'Customers can order online (Cash on Delivery)',
          value: _enabled,
          onChanged: (v) => setState(() => _enabled = v),
        ),
        akField(
          _slug,
          'Shop Slug (link name)',
          hint: 'e.g. ak-traders',
          icon: Icons.link_outlined,
          onChanged: (_) => setState(() {}),
        ),
        akField(
          _tagline,
          'Tagline',
          hint: 'e.g. Fresh goods, best prices',
          onChanged: (_) => setState(() {}),
        ),
        if (_slug.text.trim().isNotEmpty)
          Card(
            child: ListTile(
              leading: const IconBadge(
                icon: Icons.language_outlined,
                color: primary,
              ),
              title: Text('/store/${_slug.text.trim()}'),
              subtitle: const Text('Public shop link path on your server'),
              trailing: IconButton(
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => copyText(
                  context,
                  '${apiBaseUrl().replaceAll('/api/v1', '')}/store/${_slug.text.trim()}',
                  'Shop link',
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class ShopOrdersScreen extends StatelessWidget {
  const ShopOrdersScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Online Orders',
    path: '/online-orders',
    icon: Icons.shopping_bag_outlined,
    searchHint: 'Search orders',
    emptyMessage: 'No online orders yet.',
    canDelete: false,
    tileTitle: (r) => sOf(r['customerName'], 'Customer'),
    tileSubtitle: (r) =>
        '${sOf(r['phone'])} • ${dateFmt(r['createdAt'])} • ${titleCase(sOf(r['status'], 'pending'))} • ${titleCase(sOf(r['paymentStatus'], 'unpaid'))}',
    tileTrailing: (r) => money(dOf(r['total'])),
    tileTrailingSub: (r) => titleCase(sOf(r['status'], 'pending')),
    onTap: (r, reload) async {
      await detailSheet(
        context,
        title: 'Order — ${sOf(r['customerName'])}',
        rows: [
          ('Phone', sOf(r['phone'])),
          ('Address', sOf(r['address'], '—')),
          if (sOf(r['city']).isNotEmpty) ('City', sOf(r['city'])),
          for (final i in asList(r['items']))
            (
              sOf(i['name']),
              '${qtyFmt(dOf(i['qty']), weight: sOf(i['unitType']) == 'kg')} × ${money(dOf(i['rate']))} = ${money(dOf(i['amount']))}',
            ),
          ('Subtotal', money(dOf(r['subtotal']))),
          if (dOf(r['discount']) > 0) ('Discount', money(dOf(r['discount']))),
          if (dOf(r['deliveryCharge']) > 0)
            ('Delivery', money(dOf(r['deliveryCharge']))),
          ('Total (COD)', money(dOf(r['total']))),
          ('Status', titleCase(sOf(r['status'], 'pending'))),
          ('Payment', titleCase(sOf(r['paymentStatus'], 'unpaid'))),
          if (sOf(r['trackingNo']).isNotEmpty)
            ('Tracking', sOf(r['trackingNo'])),
        ],
        actions: [
          for (final s in [
            'confirmed',
            'shipped',
            'delivered',
            'returned',
            'cancelled',
          ])
            if (sOf(r['status']) != s)
              OutlinedButton(
                onPressed: () async {
                  Navigator.pop(context);
                  final done = await runAction(context, () async {
                    await state.api.patch('/online-orders/${idOf(r)}', {
                      'status': s,
                    });
                  }, success: 'Order ${titleCase(s)}');
                  if (done) reload();
                },
                child: Text(titleCase(s)),
              ),
          OutlinedButton.icon(
            onPressed: () async {
              Navigator.pop(context);
              await _fraudCheck(context, r);
            },
            icon: const Icon(Icons.shield_outlined),
            label: const Text('Fraud Check'),
          ),
        ],
      );
    },
  );
}

Future<void> _fraudCheck(BuildContext context, J order) async {
  J? result;
  final ok = await runAction(context, () async {
    result = asMap(
      unwrap(
        await state.api.post('/online-orders/${idOf(order)}/fraud-check', {}),
      ),
    );
  });
  if (!ok || !context.mounted || result == null) return;
  final fraud = asMap(result!['fraudCheck']);
  final history = asMap(fraud['localHistory']);
  await infoDialog(
    context,
    'Fraud Check — ${sOf(order['customerName'])}',
    'Status: ${titleCase(sOf(fraud['status'], 'not configured'))}\n\n'
        '${sOf(fraud['note'], 'No external fraud-check provider is configured.')}\n\n'
        'Local order history for ${sOf(order['phone'])}:\n'
        '• Prior orders: ${history['priorOrders'] ?? 0}\n'
        '• Cancelled orders: ${history['cancelledOrders'] ?? 0}\n\n'
        'This is local history only — not an external fraud verification.',
  );
}

class ShopFraudScreen extends StatelessWidget {
  const ShopFraudScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Fraud Check',
    path: '/online-orders',
    icon: Icons.shield_outlined,
    searchHint: 'Search orders by customer',
    emptyMessage: 'No orders to check yet.',
    canDelete: false,
    header: (_) => const Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.info_outline, color: amber),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'No external fraud-check provider is configured. '
                  'Tap an order to see its local order history (prior / cancelled orders).',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    tileTitle: (r) => sOf(r['customerName'], 'Customer'),
    tileSubtitle: (r) =>
        '${sOf(r['phone'])} • ${titleCase(sOf(r['status'], 'pending'))} • ${money(dOf(r['total']))}',
    tileTrailing: (r) => 'Check',
    onTap: (r, _) => _fraudCheck(context, r),
  );
}

class ShopProductsScreen extends StatefulWidget {
  const ShopProductsScreen({super.key});
  @override
  State<ShopProductsScreen> createState() => _ShopProductsScreenState();
}

class _ShopProductsScreenState extends State<ShopProductsScreen> {
  late Future<List<J>> _future;
  Future<List<J>> _load() async =>
      asList(await state.api.get('/online-shop/products'));
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Online Products',
    body: AsyncView<List<J>>(
      future: _future,
      onRetry: _reload,
      isEmpty: (d) => d.isEmpty,
      emptyMessage: 'No products yet. Add products first.',
      builder: (rows) => ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final p = rows[i];
          final online = p['onlineShop'] != false;
          return Card(
            child: SwitchListTile(
              secondary: AvatarCircle(
                name: sOf(p['name']),
                icon: Icons.inventory_2_outlined,
              ),
              title: Text(
                sOf(p['name']),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Online ${money(dOf(p['onlinePrice']))}${isWeightProduct(p) ? '/kg' : ''} • Stock ${qtyFmt(dOf(p['stockQuantity']), weight: isWeightProduct(p))}',
              ),
              value: online,
              activeThumbColor: primary,
              onChanged: (v) async {
                final done = await runAction(
                  context,
                  () async {
                    await state.api.patch('/products/${idOf(p)}', {
                      'onlineShop': v,
                    });
                  },
                  success: v
                      ? 'Visible in online shop'
                      : 'Hidden from online shop',
                );
                if (done) _reload();
              },
            ),
          );
        },
      ),
    ),
  );
}

class ShopPromoScreen extends StatelessWidget {
  const ShopPromoScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Promo Codes',
    path: '/online-shop/promo-codes',
    icon: Icons.local_offer_outlined,
    searchHint: 'Search promo codes',
    emptyMessage: 'No promo codes yet.',
    fabLabel: 'Add Promo Code',
    tileTitle: (r) => sOf(r['code'], 'PROMO'),
    tileSubtitle: (r) =>
        '${dOf(r['discountPercent']) > 0 ? '${dOf(r['discountPercent'])}% off' : '${money(dOf(r['discountAmount']))} off'} • Min order ${money(dOf(r['minOrderAmount']))} • Used ${r['usageCount'] ?? 0}${dOf(r['usageLimit']) > 0 ? '/${dOf(r['usageLimit']).toStringAsFixed(0)}' : ''}',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Promo Code' : 'Add Promo Code',
      path: '/online-shop/promo-codes',
      existing: existing,
      specs: const [
        FSpec('code', 'Promo Code', required: true, hint: 'e.g. WELCOME10'),
        FSpec('discountPercent', 'Discount %', type: 'num'),
        FSpec('discountAmount', 'Discount Amount (PKR)', type: 'num'),
        FSpec('minOrderAmount', 'Minimum Order Amount', type: 'num'),
        FSpec('maxDiscount', 'Maximum Discount', type: 'num'),
        FSpec('usageLimit', 'Usage Limit', type: 'num'),
        FSpec('expiresAt', 'Expiry Date', type: 'date'),
        FSpec('isActive', 'Active', type: 'switch', defaultValue: true),
      ],
    ),
  );
}

class ShopDeliveryScreen extends StatelessWidget {
  const ShopDeliveryScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Delivery Options',
    path: '/online-shop/delivery-options',
    icon: Icons.local_shipping_outlined,
    searchHint: 'Search delivery options',
    emptyMessage: 'No delivery options yet.',
    fabLabel: 'Add Delivery Option',
    tileTitle: (r) => sOf(r['name'], 'Delivery'),
    tileSubtitle: (r) =>
        'Charge ${money(dOf(r['charge']))}${dOf(r['freeAboveAmount']) > 0 ? ' • Free above ${money(dOf(r['freeAboveAmount']))}' : ''} • ${dOf(r['estimatedDays']).toStringAsFixed(0)} day(s)${sOf(r['areas']).isEmpty ? '' : ' • ${sOf(r['areas'])}'}',
    tileTrailing: (r) => money(dOf(r['charge'])),
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Delivery Option' : 'Add Delivery Option',
      path: '/online-shop/delivery-options',
      existing: existing,
      specs: const [
        FSpec(
          'name',
          'Delivery Name',
          required: true,
          hint: 'e.g. Standard, Express',
        ),
        FSpec('charge', 'Delivery Charge', type: 'num'),
        FSpec('freeAboveAmount', 'Free Above Amount', type: 'num'),
        FSpec('estimatedDays', 'Estimated Days', type: 'num'),
        FSpec('areas', 'Areas (comma separated)'),
        FSpec('isActive', 'Active', type: 'switch', defaultValue: true),
      ],
    ),
  );
}

class ShopReviewsScreen extends StatelessWidget {
  const ShopReviewsScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Product Reviews',
    path: '/online-shop/reviews',
    icon: Icons.star_outline,
    searchHint: 'Search reviews',
    emptyMessage: 'No reviews yet.',
    fabLabel: 'Add Review',
    tileTitle: (r) => sOf(r['customerName'], 'Customer'),
    tileSubtitle: (r) =>
        '${'★' * dOf(r['rating']).round().clamp(0, 5)} ${sOf(r['comment'])} • ${titleCase(sOf(r['status'], 'pending'))}',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit Review' : 'Add Review',
      path: '/online-shop/reviews',
      existing: existing,
      specs: [
        const FSpec('customerName', 'Customer Name', required: true),
        FSpec(
          'productId',
          'Product',
          type: 'dropdown',
          optionsLoader: () async {
            final rows = await state.api.listOrEmpty('/products?limit=200');
            return [for (final r in rows) (idOf(r), sOf(r['name']))];
          },
        ),
        const FSpec('rating', 'Rating (1-5)', type: 'num'),
        const FSpec('comment', 'Comment', type: 'textarea'),
        const FSpec(
          'status',
          'Status',
          type: 'dropdown',
          options: [
            ('pending', 'Pending'),
            ('approved', 'Approved'),
            ('rejected', 'Rejected'),
          ],
          defaultValue: 'approved',
        ),
      ],
    ),
  );
}

class ShopPoliciesScreen extends StatefulWidget {
  const ShopPoliciesScreen({super.key, required this.setup});
  final J setup;
  @override
  State<ShopPoliciesScreen> createState() => _ShopPoliciesScreenState();
}

class _ShopPoliciesScreenState extends State<ShopPoliciesScreen> {
  late final _policies = asMap(widget.setup['policies']);
  late final _returns = TextEditingController(text: sOf(_policies['returns']));
  late final _shipping = TextEditingController(
    text: sOf(_policies['shipping']),
  );
  late final _privacy = TextEditingController(text: sOf(_policies['privacy']));
  late final _terms = TextEditingController(text: sOf(_policies['terms']));
  bool _saving = false;

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Shop Policies',
    saving: _saving,
    onSave: () async {
      setState(() => _saving = true);
      final ok = await _patchShop(context, {
        'policies': {
          'returns': _returns.text.trim(),
          'shipping': _shipping.text.trim(),
          'privacy': _privacy.text.trim(),
          'terms': _terms.text.trim(),
        },
      }, success: 'Policies saved');
      if (mounted) setState(() => _saving = false);
      if (ok && context.mounted) Navigator.pop(context, true);
    },
    children: [
      akField(_returns, 'Return / Refund Policy', maxLines: 4),
      akField(_shipping, 'Shipping Policy', maxLines: 4),
      akField(_privacy, 'Privacy Policy', maxLines: 4),
      akField(_terms, 'Terms & Conditions', maxLines: 4),
    ],
  );
}

class ShopThemeScreen extends StatefulWidget {
  const ShopThemeScreen({super.key, required this.setup});
  final J setup;
  @override
  State<ShopThemeScreen> createState() => _ShopThemeScreenState();
}

class _ShopThemeScreenState extends State<ShopThemeScreen> {
  late final _theme = asMap(widget.setup['theme']);
  late String _color = sOf(_theme['color'], '#008AE8');
  late final _banner = TextEditingController(
    text:
        (widget.setup['bannerUrls'] is List &&
            (widget.setup['bannerUrls'] as List).isNotEmpty)
        ? '${(widget.setup['bannerUrls'] as List).first}'
        : '',
  );
  bool _saving = false;

  static const _colors = [
    '#008AE8',
    '#6A5AE0',
    '#12A150',
    '#F59E0B',
    '#E5484D',
    '#0EA5A4',
    '#EC4899',
    '#17233B',
  ];

  Color _parse(String hex) =>
      Color(int.parse(hex.replaceAll('#', 'FF'), radix: 16));

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Shop Theme',
    saving: _saving,
    onSave: () async {
      setState(() => _saving = true);
      final ok = await _patchShop(context, {
        'theme': {'color': _color},
        'bannerUrls': _banner.text.trim().isEmpty ? [] : [_banner.text.trim()],
      }, success: 'Theme saved');
      if (mounted) setState(() => _saving = false);
      if (ok && context.mounted) Navigator.pop(context, true);
    },
    children: [
      const FieldLabel('Theme Color'),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final c in _colors)
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => setState(() => _color = c),
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: _parse(c),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _color == c ? ink : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: _color == c
                    ? const Icon(Icons.check, color: Colors.white)
                    : null,
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
      PhotoPlaceholder(
        label: 'Banner Image',
        url: _banner.text,
        height: 120,
        onChanged: (v) => setState(() => _banner.text = v),
      ),
      Card(
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [_parse(_color), purple]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Icon(Icons.storefront, color: Colors.white, size: 30),
              const SizedBox(width: 12),
              Text(
                state.businessName,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class ShopBadgesScreen extends StatefulWidget {
  const ShopBadgesScreen({super.key, required this.setup});
  final J setup;
  @override
  State<ShopBadgesScreen> createState() => _ShopBadgesScreenState();
}

class _ShopBadgesScreenState extends State<ShopBadgesScreen> {
  late final _selected = <String>{
    if (widget.setup['badges'] is List)
      ...(widget.setup['badges'] as List).map((e) => '$e'),
  };
  bool _saving = false;
  static const _badges = [
    'Trusted Seller',
    'Fast Delivery',
    'Cash on Delivery',
    'Quality Checked',
    'Best Prices',
    'Easy Returns',
    'Verified Business',
  ];

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Product Badges',
    saving: _saving,
    onSave: () async {
      setState(() => _saving = true);
      final ok = await _patchShop(context, {
        'badges': _selected.toList(),
      }, success: 'Badges saved');
      if (mounted) setState(() => _saving = false);
      if (ok && context.mounted) Navigator.pop(context, true);
    },
    children: [
      const Text(
        'Badges shown on your online shop to build customer trust.',
        style: TextStyle(color: muted),
      ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final b in _badges)
            FilterChip(
              avatar: const Icon(Icons.verified_outlined, size: 17),
              label: Text(b),
              selected: _selected.contains(b),
              selectedColor: primary.withValues(alpha: 0.16),
              checkmarkColor: primary,
              onSelected: (v) => setState(() {
                if (v) {
                  _selected.add(b);
                } else {
                  _selected.remove(b);
                }
              }),
            ),
        ],
      ),
    ],
  );
}

class ShopDomainScreen extends StatefulWidget {
  const ShopDomainScreen({super.key, required this.setup});
  final J setup;
  @override
  State<ShopDomainScreen> createState() => _ShopDomainScreenState();
}

class _ShopDomainScreenState extends State<ShopDomainScreen> {
  late final _domain = TextEditingController(
    text: sOf(widget.setup['customDomain']),
  );
  late final _seo = asMap(widget.setup['seo']);
  late final _seoTitle = TextEditingController(text: sOf(_seo['title']));
  late final _seoDesc = TextEditingController(text: sOf(_seo['description']));
  bool _saving = false;

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Custom Domain & SEO',
    saving: _saving,
    onSave: () async {
      setState(() => _saving = true);
      final ok = await _patchShop(context, {
        'customDomain': _domain.text.trim(),
        'seo': {
          'title': _seoTitle.text.trim(),
          'description': _seoDesc.text.trim(),
        },
      }, success: 'Domain & SEO saved');
      if (mounted) setState(() => _saving = false);
      if (ok && context.mounted) Navigator.pop(context, true);
    },
    children: [
      akField(
        _domain,
        'Custom Domain',
        hint: 'e.g. shop.aktraders.pk',
        icon: Icons.language_outlined,
      ),
      const Text(
        'Point your domain DNS to this server after saving. '
        'Domain verification / SSL is handled on the server side, not in the app.',
        style: TextStyle(color: muted, fontSize: 13),
      ),
      const SizedBox(height: 16),
      akField(_seoTitle, 'SEO Title'),
      akField(_seoDesc, 'SEO Description', maxLines: 3),
    ],
  );
}

class ShopMarketingScreen extends StatefulWidget {
  const ShopMarketingScreen({super.key, required this.setup});
  final J setup;
  @override
  State<ShopMarketingScreen> createState() => _ShopMarketingScreenState();
}

class _ShopMarketingScreenState extends State<ShopMarketingScreen> {
  late final _seo = asMap(widget.setup['seo']);
  late final _facebook = TextEditingController(text: sOf(_seo['facebook']));
  late final _instagram = TextEditingController(text: sOf(_seo['instagram']));
  late final _whatsapp = TextEditingController(text: sOf(_seo['whatsapp']));
  bool _saving = false;

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Social Marketing',
    saving: _saving,
    onSave: () async {
      setState(() => _saving = true);
      final ok = await _patchShop(context, {
        'seo': {
          ..._seo,
          'facebook': _facebook.text.trim(),
          'instagram': _instagram.text.trim(),
          'whatsapp': _whatsapp.text.trim(),
        },
      }, success: 'Social links saved');
      if (mounted) setState(() => _saving = false);
      if (ok && context.mounted) Navigator.pop(context, true);
    },
    children: [
      akField(_facebook, 'Facebook Page URL', icon: Icons.facebook_outlined),
      akField(_instagram, 'Instagram URL', icon: Icons.camera_alt_outlined),
      akField(
        _whatsapp,
        'WhatsApp Number',
        icon: Icons.chat_outlined,
        keyboard: TextInputType.phone,
      ),
      OutlinedButton.icon(
        onPressed: () => copyText(
          context,
          'Shop online at ${state.businessName}! Order here: ${apiBaseUrl().replaceAll('/api/v1', '')}/store/${sOf(widget.setup['slug'])}',
          'Share message',
        ),
        icon: const Icon(Icons.share_outlined),
        label: const Text('Copy Shop Share Message'),
      ),
    ],
  );
}

class ShopAnalyticsScreen extends StatelessWidget {
  const ShopAnalyticsScreen({super.key, required this.stats});
  final J stats;
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Shop Analytics',
    body: FutureBuilder<List<J>>(
      future: state.api.listOrEmpty('/online-orders?limit=200'),
      builder: (context, snap) {
        final orders = snap.data ?? [];
        final byStatus = <String, int>{};
        for (final o in orders) {
          byStatus[sOf(o['status'], 'pending')] =
              (byStatus[sOf(o['status'], 'pending')] ?? 0) + 1;
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: StatMini(
                    label: 'Total Orders',
                    value: '${stats['orders'] ?? 0}',
                    icon: Icons.shopping_bag_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatMini(
                    label: 'Revenue',
                    value: money(dOf(stats['revenue'])),
                    icon: Icons.payments_outlined,
                    color: green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: StatMini(
                    label: 'Online Products',
                    value: '${stats['onlineProducts'] ?? 0}',
                    icon: Icons.inventory_2_outlined,
                    color: purple,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatMini(
                    label: 'Reviews',
                    value: '${stats['reviews'] ?? 0}',
                    icon: Icons.star_outline,
                    color: amber,
                  ),
                ),
              ],
            ),
            const SectionTitle('Orders by Status'),
            if (byStatus.isEmpty)
              const SizedBox(
                height: 180,
                child: EmptyView(message: 'No orders yet.'),
              ),
            for (final e in byStatus.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RowCard(
                  title: titleCase(e.key),
                  trailing: '${e.value}',
                  leading: IconBadge(
                    icon: Icons.shopping_bag_outlined,
                    color: colorFor(e.key),
                  ),
                ),
              ),
            if (orders.isNotEmpty) ...[
              const SectionTitle('Recent Orders Value'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: BarChart(
                    labels: [
                      for (final o in orders.take(7)) dateFmt(o['createdAt']),
                    ],
                    values: [for (final o in orders.take(7)) dOf(o['total'])],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class ShopLiveChatScreen extends StatelessWidget {
  const ShopLiveChatScreen({super.key});
  @override
  Widget build(BuildContext context) => const AkScaffold(
    title: 'Live Chat',
    body: EmptyView(
      message:
          'Live chat is not connected yet.\nCustomers can contact you on WhatsApp — add your number in Social Marketing.',
      icon: Icons.chat_outlined,
    ),
  );
}

// -------------------------------- Settings ---------------------------------
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Widget _tile(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    Widget? page,
    Color color, {
    VoidCallback? onTap,
    Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: RowCard(
      title: title,
      subtitle: subtitle,
      leading: IconBadge(icon: icon, color: color),
      trailing: trailing == null ? null : '',
      onTap: onTap ?? (page == null ? null : () => push(context, page)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    var i = 0;
    Color next() => tileColors[i++ % tileColors.length];
    return AkScaffold(
      title: 'Setting',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Card(
            child: ListTile(
              leading: AvatarCircle(name: state.userName, size: 52),
              title: Text(
                state.userName,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              subtitle: Text(
                '${sOf(state.user?['email'])} • ${titleCase(state.role)}',
              ),
              trailing: const Icon(Icons.chevron_right, color: muted),
              onTap: () => push(context, const ProfileScreen()),
            ),
          ),
          const SizedBox(height: 12),
          _tile(
            context,
            Icons.person_outline,
            'Profile',
            'Name, phone, password',
            const ProfileScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.swap_horiz_outlined,
            'Switch / Manage Business',
            state.businessName,
            businessGateBuilder?.call(),
            next(),
          ),
          _tile(
            context,
            Icons.add_business_outlined,
            'Create Business',
            'Start another business',
            businessGateBuilder?.call(),
            next(),
          ),
          _tile(
            context,
            Icons.print_outlined,
            'Printer Settings',
            'Bluetooth / Network / USB',
            const PrinterSettingsScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.notifications_outlined,
            'Notification Settings',
            'Low stock, due, online orders',
            const NotificationSettingsScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.lock_outline,
            'App Lock (PIN)',
            'Protect the app with a PIN',
            const AppLockScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.payments_outlined,
            'Currency',
            state.currency,
            const CurrencyScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.language_outlined,
            'Select Language',
            state.language == 'ur' ? 'اردو (Urdu)' : 'English',
            const LanguageScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.palette_outlined,
            'Theme',
            'Light / Dark / Color',
            const ThemeScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.swap_vert_outlined,
            'Use Debit/Credit labels',
            state.useDebitCredit ? 'On' : 'Off',
            const LabelsScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.receipt_long_outlined,
            'Invoice Settings',
            'Prefix, footer, terms',
            const InvoiceSettingsScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.sms_outlined,
            'SMS Configure',
            'Provider setup (stored, not sent)',
            const SmsConfigureScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.message_outlined,
            'SMS Templates',
            'Due reminder templates',
            const SmsTemplatesScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.help_outline,
            'Help & Support',
            'FAQs and guides',
            const HelpScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.school_outlined,
            'How to use',
            'Quick start guide',
            const HelpScreen(),
            next(),
          ),
          _tile(
            context,
            Icons.description_outlined,
            'Terms & Conditions',
            'App terms',
            null,
            next(),
            onTap: () => infoDialog(
              context,
              'Terms & Conditions',
              'AK Traders is your own business tool. Your data belongs to your business. '
                  'Keep your login safe and back up important records regularly.',
            ),
          ),
          _tile(
            context,
            Icons.share_outlined,
            'Share',
            'Share AK Traders',
            null,
            next(),
            onTap: () => copyText(
              context,
              'AK Traders — POS, KG weight selling, dues, stock and online shop in one app.',
              'Share text',
            ),
          ),
          _tile(
            context,
            Icons.star_outline,
            'Rate us',
            'Tell us how we are doing',
            null,
            next(),
            onTap: () => infoDialog(
              context,
              'Rate AK Traders',
              'Thank you for using AK Traders! Store rating will be available when the app is published.',
            ),
          ),
          Card(
            child: ListTile(
              leading: const IconBadge(icon: Icons.logout_outlined, color: red),
              title: const Text(
                'Log Out',
                style: TextStyle(fontWeight: FontWeight.w700, color: red),
              ),
              onTap: () async {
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
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text(
              'AK Traders • App Version 1.0.0',
              style: TextStyle(color: muted, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController(text: sOf(state.user?['name']));
  final _phone = TextEditingController(text: sOf(state.user?['phone']));
  final _avatar = TextEditingController(text: sOf(state.user?['avatarUrl']));
  final _current = TextEditingController();
  final _newPass = TextEditingController();
  final _confirmPass = TextEditingController();
  bool _saving = false;

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Profile',
    saving: _saving,
    onSave: () async {
      setState(() => _saving = true);
      final ok = await runAction(context, () async {
        final res = await state.api.patch('/auth/profile', {
          'name': _name.text.trim(),
          'phone': _phone.text.trim(),
          'avatarUrl': _avatar.text.trim(),
        }, tenant: false);
        final user = asMap(asMap(res)['user']);
        state.user = {
          ...?state.user,
          ...user,
          'name': _name.text.trim(),
          'phone': _phone.text.trim(),
          'avatarUrl': _avatar.text.trim(),
        };
        await state.persistSession();
        state.bump();
      }, success: 'Profile saved');
      if (mounted) setState(() => _saving = false);
      if (ok && context.mounted) Navigator.pop(context, true);
    },
    children: [
      Center(child: AvatarCircle(name: state.userName, size: 76)),
      const SizedBox(height: 16),
      akField(_name, 'Full Name', required: true, icon: Icons.person_outline),
      akField(
        _phone,
        'Phone',
        icon: Icons.phone_outlined,
        keyboard: TextInputType.phone,
      ),
      akField(
        _avatar,
        'Profile Photo URL (Optional)',
        icon: Icons.image_outlined,
      ),
      akField(
        TextEditingController(text: sOf(state.user?['email'])),
        'Email',
        icon: Icons.email_outlined,
        readOnly: true,
      ),
      const SectionTitle('Change Password'),
      PasswordField(controller: _current, label: 'Current Password'),
      PasswordField(controller: _newPass, label: 'New Password'),
      PasswordField(
        controller: _confirmPass,
        label: 'Confirm Password',
        validator: (v) => v != _newPass.text ? 'Passwords do not match' : null,
      ),
      OutlinedButton.icon(
        onPressed: () async {
          if (_newPass.text.length < 6) {
            snack(
              context,
              'Password must be at least 6 characters',
              error: true,
            );
            return;
          }
          if (_newPass.text != _confirmPass.text) {
            snack(context, 'Passwords do not match', error: true);
            return;
          }
          await runAction(
            context,
            () async {
              await state.api.post('/auth/change-password', {
                'currentPassword': _current.text,
                'newPassword': _newPass.text,
                'confirmPassword': _confirmPass.text,
              }, tenant: false);
            },
            success: 'Password changed. Please log in again on other devices.',
          );
        },
        icon: const Icon(Icons.lock_reset_outlined),
        label: const Text('Change Password'),
      ),
    ],
  );
}

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  bool _loading = true;
  bool _lowStock = true;
  bool _due = true;
  bool _orders = true;

  @override
  void initState() {
    super.initState();
    state.api.mapOrEmpty('/settings').then((s) {
      final n = asMap(s['notifications']);
      if (mounted) {
        setState(() {
          _lowStock = n['lowStock'] != false;
          _due = n['dueReminder'] != false;
          _orders = n['onlineOrder'] != false;
          _loading = false;
        });
      }
    });
  }

  Future<void> _save() async {
    await runAction(context, () async {
      await state.api.patch('/settings', {
        'notifications': {
          'lowStock': _lowStock,
          'dueReminder': _due,
          'onlineOrder': _orders,
        },
      });
      await state.loadSettings();
    }, success: 'Notification settings saved');
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Notification Settings',
    body: _loading
        ? const LoadingView()
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            children: [
              SwitchRow(
                label: 'Low Stock Alerts',
                subtitle: 'When product stock falls below threshold',
                value: _lowStock,
                onChanged: (v) => setState(() => _lowStock = v),
              ),
              SwitchRow(
                label: 'Due Reminders',
                subtitle: 'Customer / supplier due reminders',
                value: _due,
                onChanged: (v) => setState(() => _due = v),
              ),
              SwitchRow(
                label: 'Online Order Alerts',
                subtitle: 'New orders from your online shop',
                value: _orders,
                onChanged: (v) => setState(() => _orders = v),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: const Text('Save Settings'),
              ),
            ],
          ),
  );
}

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});
  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    state.api.mapOrEmpty('/settings').then((s) {
      if (mounted) setState(() => _enabled = bOf(s['appLockEnabled']));
    });
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'App Lock (PIN)',
    saveLabel: _enabled ? 'Change PIN' : 'Set PIN',
    onSave: () async {
      if (_pin.text.trim().length < 4) {
        snack(context, 'PIN must be at least 4 digits', error: true);
        return;
      }
      if (_pin.text.trim() != _confirm.text.trim()) {
        snack(context, 'PINs do not match', error: true);
        return;
      }
      final ok = await runAction(context, () async {
        await state.api.post('/settings/app-lock', {'pin': _pin.text.trim()});
        await state.loadSettings();
      }, success: 'App lock PIN set');
      if (ok && context.mounted) Navigator.pop(context, true);
    },
    children: [
      const EmptyView(
        message:
            'Set a PIN to protect the app.\nThe PIN is stored securely (hashed) on the server and never shown.',
        icon: Icons.lock_outline,
      ),
      const SizedBox(height: 8),
      PasswordField(controller: _pin, label: 'Enter PIN (min 4 digits)'),
      PasswordField(
        controller: _confirm,
        label: 'Confirm PIN',
        validator: (v) => v != _pin.text ? 'PINs do not match' : null,
      ),
      if (_enabled)
        OutlinedButton.icon(
          onPressed: () async {
            final ok = await confirmDialog(
              context,
              'Remove App Lock?',
              'The PIN will be removed.',
              confirmLabel: 'Remove',
            );
            if (!ok || !context.mounted) return;
            final done = await runAction(context, () async {
              await state.api.delete('/settings/app-lock');
              await state.loadSettings();
            }, success: 'App lock removed');
            if (done && context.mounted) Navigator.pop(context, true);
          },
          icon: const Icon(Icons.lock_open_outlined, color: red),
          label: const Text('Remove App Lock', style: TextStyle(color: red)),
        ),
    ],
  );
}

class CurrencyScreen extends StatefulWidget {
  const CurrencyScreen({super.key});
  @override
  State<CurrencyScreen> createState() => _CurrencyScreenState();
}

class _CurrencyScreenState extends State<CurrencyScreen> {
  static const _currencies = [
    ('PKR', 'Pakistani Rupee (PKR)'),
    ('USD', 'US Dollar (USD)'),
    ('AED', 'UAE Dirham (AED)'),
    ('SAR', 'Saudi Riyal (SAR)'),
    ('INR', 'Indian Rupee (INR)'),
    ('BDT', 'Bangladeshi Taka (BDT)'),
    ('EUR', 'Euro (EUR)'),
    ('GBP', 'British Pound (GBP)'),
  ];
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Currency',
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        for (final c in _currencies)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: RowCard(
              title: c.$2,
              trailing: state.currency == c.$1 ? '✓' : null,
              leading: IconBadge(
                icon: Icons.payments_outlined,
                color: colorFor(c.$1),
              ),
              onTap: () async {
                final done = await runAction(context, () async {
                  await state.api.patch('/settings', {'currency': c.$1});
                  state.currency = c.$1;
                  await state.loadSettings();
                  state.bump();
                }, success: 'Currency set to ${c.$1}');
                if (done && context.mounted) Navigator.pop(context, true);
              },
            ),
          ),
      ],
    ),
  );
}

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Select Language',
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        for (final lang in [('en', 'English'), ('ur', 'اردو (Urdu)')])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: RowCard(
              title: lang.$2,
              subtitle: lang.$1 == 'ur'
                  ? 'Core screens in Urdu with RTL layout'
                  : 'Full app in English',
              trailing: state.language == lang.$1 ? '✓' : null,
              leading: IconBadge(
                icon: Icons.language_outlined,
                color: colorFor(lang.$1),
              ),
              onTap: () async {
                await state.setLanguage(lang.$1);
                if (!context.mounted) return;
                await runAction(context, () async {
                  await state.api.patch('/settings', {'language': lang.$1});
                }, success: 'Language updated');
                if (context.mounted) Navigator.pop(context, true);
              },
            ),
          ),
      ],
    ),
  );
}

class ThemeScreen extends StatefulWidget {
  const ThemeScreen({super.key});
  @override
  State<ThemeScreen> createState() => _ThemeScreenState();
}

class _ThemeScreenState extends State<ThemeScreen> {
  static const _seeds = <(String, Color)>[
    ('Blue', Color(0xFF008AE8)),
    ('Purple', Color(0xFF6A5AE0)),
    ('Green', Color(0xFF12A150)),
    ('Orange', Color(0xFFF97316)),
    ('Pink', Color(0xFFEC4899)),
    ('Teal', Color(0xFF0EA5A4)),
  ];
  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Theme',
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        const FieldLabel('Appearance'),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(
              value: ThemeMode.light,
              label: Text('Light'),
              icon: Icon(Icons.light_mode_outlined),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              label: Text('Dark'),
              icon: Icon(Icons.dark_mode_outlined),
            ),
            ButtonSegment(
              value: ThemeMode.system,
              label: Text('System'),
              icon: Icon(Icons.phone_android_outlined),
            ),
          ],
          selected: {state.themeMode},
          onSelectionChanged: (s) async {
            await state.setTheme(s.first);
            await state.api
                .patch('/settings', {'theme': s.first.name})
                .catchError((_) => null);
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 20),
        const FieldLabel('Theme Color'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final seed in _seeds)
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  await state.setTheme(state.themeMode, seed.$2);
                  if (mounted) setState(() {});
                },
                child: Column(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: seed.$2,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: state.seedColor == seed.$2
                              ? ink
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: state.seedColor == seed.$2
                          ? const Icon(Icons.check, color: Colors.white)
                          : null,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      seed.$1,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class LabelsScreen extends StatefulWidget {
  const LabelsScreen({super.key});
  @override
  State<LabelsScreen> createState() => _LabelsScreenState();
}

class _LabelsScreenState extends State<LabelsScreen> {
  late bool _use = state.useDebitCredit;
  late final _debit = TextEditingController(text: state.debitLabel);
  late final _credit = TextEditingController(text: state.creditLabel);
  bool _saving = false;

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Debit / Credit Labels',
    saving: _saving,
    onSave: () async {
      setState(() => _saving = true);
      final ok = await runAction(context, () async {
        await state.api.patch('/settings', {
          'debitLabel': _debit.text.trim().isEmpty
              ? 'Debit'
              : _debit.text.trim(),
          'creditLabel': _credit.text.trim().isEmpty
              ? 'Credit'
              : _credit.text.trim(),
          'terminology': {'useDebitCreditLabels': _use},
        });
        await state.loadSettings();
      }, success: 'Labels saved');
      if (mounted) setState(() => _saving = false);
      if (ok && context.mounted) Navigator.pop(context, true);
    },
    children: [
      SwitchRow(
        label: 'Use Debit/Credit labels',
        subtitle: 'Show Received/Credit and Paid/Debit across the app',
        value: _use,
        onChanged: (v) => setState(() => _use = v),
      ),
      akField(_credit, 'Credit Label (money in)'),
      akField(_debit, 'Debit Label (money out)'),
    ],
  );
}

class InvoiceSettingsScreen extends StatefulWidget {
  const InvoiceSettingsScreen({super.key});
  @override
  State<InvoiceSettingsScreen> createState() => _InvoiceSettingsScreenState();
}

class _InvoiceSettingsScreenState extends State<InvoiceSettingsScreen> {
  bool _loading = true;
  final _prefix = TextEditingController();
  final _footer = TextEditingController();
  final _terms = TextEditingController();
  bool _showLogo = true;
  String _paper = '58mm';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    state.api.mapOrEmpty('/settings').then((s) {
      final inv = asMap(s['invoice']);
      if (mounted) {
        setState(() {
          _prefix.text = sOf(
            inv['prefix'],
            sOf(state.business?['invoicePrefix'], 'INV'),
          );
          _footer.text = sOf(inv['footer']);
          _terms.text = sOf(inv['terms']);
          _showLogo = inv['showLogo'] != false;
          _paper = sOf(inv['paperSize'], '58mm');
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => _loading
      ? const AkScaffold(title: 'Invoice Settings', body: LoadingView())
      : FormScaffold(
          title: 'Invoice Settings',
          saving: _saving,
          onSave: () async {
            setState(() => _saving = true);
            final ok = await runAction(context, () async {
              await state.api.patch('/settings', {
                'invoice': {
                  'prefix': _prefix.text.trim(),
                  'footer': _footer.text.trim(),
                  'terms': _terms.text.trim(),
                  'showLogo': _showLogo,
                  'paperSize': _paper,
                },
              });
              if (_prefix.text.trim().isNotEmpty &&
                  state.api.businessId != null) {
                await state.api.patch('/businesses/${state.api.businessId}', {
                  'invoicePrefix': _prefix.text.trim(),
                }, tenant: false);
              }
              await state.loadSettings();
            }, success: 'Invoice settings saved');
            if (mounted) setState(() => _saving = false);
            if (ok && context.mounted) Navigator.pop(context, true);
          },
          children: [
            akField(_prefix, 'Invoice Prefix', hint: 'e.g. INV'),
            DropField<String>(
              label: 'Paper Size',
              value: _paper,
              items: dropItems(const [
                ('58mm', '58mm Thermal'),
                ('80mm', '80mm Thermal'),
                ('a4', 'A4'),
              ]),
              onChanged: (v) => setState(() => _paper = v ?? '58mm'),
            ),
            SwitchRow(
              label: 'Show Logo on Invoice',
              value: _showLogo,
              onChanged: (v) => setState(() => _showLogo = v),
            ),
            akField(
              _footer,
              'Invoice Footer',
              hint: 'Thank you for shopping!',
              maxLines: 2,
            ),
            akField(_terms, 'Terms & Conditions', maxLines: 3),
          ],
        );
}

class SmsConfigureScreen extends StatefulWidget {
  const SmsConfigureScreen({super.key});
  @override
  State<SmsConfigureScreen> createState() => _SmsConfigureScreenState();
}

class _SmsConfigureScreenState extends State<SmsConfigureScreen> {
  bool _loading = true;
  bool _enabled = false;
  String _provider = '';
  final _sender = TextEditingController();
  final _apiKey = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    state.api.mapOrEmpty('/settings').then((s) {
      final sms = asMap(s['sms']);
      if (mounted) {
        setState(() {
          _enabled = bOf(sms['enabled']);
          _provider = sOf(sms['provider']);
          _sender.text = sOf(sms['senderId']);
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => _loading
      ? const AkScaffold(title: 'SMS Configure', body: LoadingView())
      : FormScaffold(
          title: 'SMS Configure',
          saving: _saving,
          onSave: () async {
            setState(() => _saving = true);
            final ok = await runAction(context, () async {
              await state.api.patch('/settings', {
                'sms': {
                  'enabled': _enabled,
                  'provider': _provider,
                  'senderId': _sender.text.trim(),
                  if (_apiKey.text.trim().isNotEmpty)
                    'apiKey': _apiKey.text.trim(),
                },
              });
              await state.loadSettings();
            }, success: 'SMS configuration saved (stored only)');
            if (mounted) setState(() => _saving = false);
            if (ok && context.mounted) Navigator.pop(context, true);
          },
          children: [
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: amber),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'SMS sending is not integrated yet. Configuration and templates are '
                        'stored safely; no SMS is sent from the app right now.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            SwitchRow(
              label: 'Enable SMS',
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
            DropField<String>(
              label: 'SMS Provider',
              value: _provider.isEmpty ? null : _provider,
              hint: 'Select provider',
              items: dropItems(const [
                ('bulksmsbd', 'BulkSMS BD'),
                ('twilio', 'Twilio'),
                ('other', 'Other'),
              ]),
              onChanged: (v) => setState(() => _provider = v ?? ''),
            ),
            akField(_sender, 'Sender ID'),
            PasswordField(
              controller: _apiKey,
              label: 'API Key (leave blank to keep saved)',
            ),
            OutlinedButton.icon(
              onPressed: () async {
                J? result;
                await runAction(context, () async {
                  result = asMap(
                    unwrap(
                      await state.api.post('/settings/sms/send', {
                        'to': state.user?['phone'],
                      }),
                    ),
                  );
                });
                if (context.mounted && result != null) {
                  infoDialog(
                    context,
                    'Test SMS',
                    sOf(
                      result!['reason'],
                      'SMS provider is not configured; nothing was sent.',
                    ),
                  );
                }
              },
              icon: const Icon(Icons.send_outlined),
              label: const Text('Send Test SMS'),
            ),
          ],
        );
}

class SmsTemplatesScreen extends StatelessWidget {
  const SmsTemplatesScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'SMS Templates',
    path: '/settings/sms-templates',
    icon: Icons.message_outlined,
    searchHint: 'Search templates',
    emptyMessage: 'No SMS templates yet.',
    fabLabel: 'Add Template',
    tileTitle: (r) => sOf(r['name'], 'Template'),
    tileSubtitle: (r) =>
        '${titleCase(sOf(r['type'], 'custom'))} • ${sOf(r['body'])}',
    formBuilder: (existing) => GenericForm(
      title: existing != null ? 'Edit SMS Template' : 'Add SMS Template',
      path: '/settings/sms-templates',
      existing: existing,
      specs: const [
        FSpec('name', 'Template Name', required: true),
        FSpec(
          'type',
          'Template Type',
          type: 'dropdown',
          options: [
            ('due_reminder', 'Due Reminder'),
            ('sale', 'Sale Confirmation'),
            ('payment', 'Payment Received'),
            ('custom', 'Custom'),
          ],
          defaultValue: 'due_reminder',
        ),
        FSpec(
          'body',
          'Message Body',
          type: 'textarea',
          required: true,
          hint:
              'Assalam-o-Alaikum {name}, your due amount is {amount}. Please pay soon.',
        ),
        FSpec('isActive', 'Active', type: 'switch', defaultValue: true),
      ],
    ),
  );
}

// ---------------------------------- Help -----------------------------------
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final faqs = <(String, String)>[
      (
        'How do I sell by weight (KG)?',
        'Add a product with “Sell by weight (KG)” on and price per KG. '
            'On Add Sale, tap the product and enter KG + grams (e.g. 0.25 kg = 250 g), or use the 100g/250g/500g chips.',
      ),
      (
        'How do I record a due (baki) sale?',
        'Choose a customer on Add Sale, then in the payment sheet pay part amount — '
            'the rest is saved as Due. Collect it later from Due List or the party ledger.',
      ),
      (
        'How do I collect due?',
        'Open Due List, tap the party, enter amount and payment method. '
            'The money goes to your selected account and the party balance updates.',
      ),
      (
        'What happens when I am offline?',
        'Sales saved offline are queued on this device and sync automatically when '
            'connection returns. Check Draft Sales for pending sync count.',
      ),
      (
        'How do split payments work?',
        'In the payment sheet tap “Add split payment” to pay part cash, part bank / mobile money. '
            'Each part goes to its account.',
      ),
      (
        'How do I add staff with limited access?',
        'Staff → Add Staff, choose role Staff, then tick only the permission groups they need.',
      ),
      (
        'How do I set up my online shop?',
        'Online Shop → Setup Checklist: enable shop, set slug and tagline, add policies. '
            'Then mark products “Show in Online Shop”. Orders are Cash on Delivery.',
      ),
      (
        'Barcode labels / printing?',
        'Barcode tile lets you pick products, presets and copies with a live preview. '
            'PDF printing needs a connected printer; label sheet can be copied/shared meanwhile.',
      ),
    ];
    return AkScaffold(
      title: 'Help & Support',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const AkLogo(size: 54),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AK Traders Help',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          'POS • KG weight selling • Dues • Stock • Online Shop',
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('Quick Start'),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                '1. Add products (KG price for weight items)\n'
                '2. Add parties (customers / suppliers)\n'
                '3. Tap the center Sale button to sell\n'
                '4. Collect dues from Due List\n'
                '5. Watch Dashboard for balance, profit and dues',
                style: TextStyle(height: 1.55),
              ),
            ),
          ),
          const SectionTitle('Frequently Asked Questions'),
          for (final faq in faqs)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ExpansionTile(
                  title: Text(
                    faq.$1,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(faq.$2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => copyText(
              context,
              'Assalam-o-Alaikum, I need help with AK Traders app.',
              'Support message',
            ),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Copy WhatsApp Support Message'),
          ),
        ],
      ),
    );
  }
}
