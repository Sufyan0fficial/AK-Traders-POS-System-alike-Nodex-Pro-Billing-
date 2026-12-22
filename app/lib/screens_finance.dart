// Finance: income/expense, parties, dues, accounts, transactions,
// balance transfer, loss/profit, invest, loan.
import 'dart:async';

import 'package:flutter/material.dart';

import 'core.dart';

const partyTypes = <(String, String)>[
  ('customer', 'Customer'),
  ('supplier', 'Supplier'),
  ('wholesaler', 'Wholesaler'),
  ('dealer', 'Dealer'),
  ('worker', 'Worker'),
  ('others', 'Others'),
];

String partyTypeLabel(String t) =>
    partyTypes.where((p) => p.$1 == t).map((p) => p.$2).firstOrNull ??
    titleCase(t);

/// Choose a party (optionally restricted types), with Add Party shortcut.
Future<J?> chooseParty(
  BuildContext context, {
  String title = 'Choose a Customer',
  String? type,
  bool walkIn = false,
}) {
  return pickFromApi(
    context,
    title: title,
    path: '/parties${type == null ? '' : '?type=$type'}',
    titleOf: (p) => sOf(p['name'], 'Party'),
    subtitleOf: (p) =>
        '${partyTypeLabel(sOf(p['type'], 'customer'))} • ${sOf(p['phone'])}${sOf(p['address']).isEmpty ? '' : ' • ${sOf(p['address'])}'}',
    icon: Icons.person_outline,
    addLabel: 'Add Party',
    addBuilder: (_) => PartyForm(initialType: type ?? 'customer'),
    extraTop: walkIn
        ? [
            {
              '_walkIn': true,
              'name': 'Walk-in customer',
              'type': 'customer',
              'phone': 'Guest',
            },
          ]
        : const [],
  );
}

Future<List<(String, String)>> staffOptions({bool includeMe = false}) async {
  final rows = await state.api.listOrEmpty('/staff');
  return [
    if (includeMe) ('', 'Me (Owner)'),
    for (final r in rows)
      if (sOf(r['userId']).isNotEmpty)
        (
          sOf(r['userId']),
          '${sOf(r['name'], sOf(r['email']))} (${titleCase(sOf(r['role']))})',
        ),
  ];
}

Future<List<(String, String)>> accountOptions() async {
  final rows = await state.api.listOrEmpty('/accounts');
  return [
    for (final a in rows)
      (idOf(a), '${sOf(a['name'])} • ${money(dOf(a['balance']))}'),
  ];
}

// ----------------------------- Income / Expense ----------------------------
class IncomeExpenseScreen extends StatefulWidget {
  const IncomeExpenseScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<IncomeExpenseScreen> createState() => _IncomeExpenseScreenState();
}

class _IncomeExpenseScreenState extends State<IncomeExpenseScreen> {
  late int _tab = widget.initialTab;
  PeriodSelection _period = PeriodSelection(Period.monthly);
  String? _category;
  late Future<(List<J>, List<J>, List<String>)> _future;

  Future<(List<J>, List<J>, List<String>)> _load() async {
    final q = queryOf({..._period.params, 'limit': '300'});
    final results = await Future.wait([
      state.api.listOrEmpty('/income$q'),
      state.api.listOrEmpty('/expenses$q'),
      state.api.listOrEmpty('/income-categories'),
      state.api.listOrEmpty('/expense-categories'),
    ]);
    final cats = <String>{
      'Interest Income',
      'Investment',
      'Maintenance',
      'Miscellaneous',
      'Office Expense',
      'Other Income',
      'Rent',
      'Sales',
      'Service',
      'Staff Salary',
      'Transport',
      'Utility Bills',
      for (final c in results[2]) sOf(c['name']),
      for (final c in results[3]) sOf(c['name']),
    }..remove('');
    return (results[0], results[1], cats.toList()..sort());
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _openForm(bool income, [J? existing]) async {
    final r = await push<bool>(
      context,
      IncomeExpenseForm(income: income, existing: existing),
    );
    if (r == true) _reload();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Income / Expense',
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            children: [
              ChipTabs(
                labels: const ['All', 'Income', 'Expense'],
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
          child: AsyncView<(List<J>, List<J>, List<String>)>(
            future: _future,
            onRetry: _reload,
            builder: (data) {
              final (incomes, expenses, cats) = data;
              bool catOk(J r) =>
                  _category == null || sOf(r['category']) == _category;
              final inc = incomes.where(catOk).toList();
              final exp = expenses.where(catOk).toList();
              final totalIn = inc.fold<double>(
                0,
                (a, r) => a + dOf(r['amount']),
              );
              final totalOut = exp.fold<double>(
                0,
                (a, r) => a + dOf(r['amount']),
              );
              final rows = <(J, bool)>[
                if (_tab != 2)
                  for (final r in inc) (r, true),
                if (_tab != 1)
                  for (final r in exp) (r, false),
              ]..sort((a, b) => sOf(b.$1['date']).compareTo(sOf(a.$1['date'])));
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                children: [
                  SizedBox(
                    height: 42,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: cats.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final label = i == 0 ? 'All Categories' : cats[i - 1];
                        final sel = i == 0
                            ? _category == null
                            : _category == cats[i - 1];
                        return ChoiceChip(
                          label: Text(label),
                          selected: sel,
                          showCheckmark: false,
                          selectedColor: purple,
                          backgroundColor: Colors.white,
                          labelStyle: TextStyle(
                            color: sel ? Colors.white : ink,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                          onSelected: (_) => setState(
                            () => _category = i == 0 ? null : cats[i - 1],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          SummaryRow(
                            'Received / ${state.creditLabel}',
                            money(totalIn),
                            color: green,
                          ),
                          SummaryRow(
                            'Paid / ${state.debitLabel}',
                            money(totalOut),
                            color: red,
                          ),
                          const Divider(),
                          SummaryRow(
                            'Balance',
                            money(totalIn - totalOut),
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: green),
                          onPressed: () => _openForm(true),
                          icon: const Icon(Icons.south_west),
                          label: Text('Received / ${state.creditLabel}'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: red),
                          onPressed: () => _openForm(false),
                          icon: const Icon(Icons.north_east),
                          label: Text('Paid / ${state.debitLabel}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (rows.isEmpty)
                    const SizedBox(
                      height: 220,
                      child: EmptyView(
                        message:
                            'No income / expense in this period.\nTap Received or Paid to add one.',
                        icon: Icons.swap_vert_circle_outlined,
                      ),
                    ),
                  for (final (r, isIncome) in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RowCard(
                        title: sOf(r['title'], isIncome ? 'Income' : 'Expense'),
                        subtitle:
                            '${sOf(r['category'], 'General')} • ${dateFmt(r['date'])} • ${titleCase(sOf(r['method'], 'cash'))}${sOf(r['purpose']).isEmpty ? '' : ' • ${sOf(r['purpose'])}'}',
                        trailing:
                            '${isIncome ? '+' : '-'} ${money(dOf(r['amount']))}',
                        trailingColor: isIncome ? green : red,
                        leading: IconBadge(
                          icon: isIncome ? Icons.south_west : Icons.north_east,
                          color: isIncome ? green : red,
                        ),
                        onTap: () => _openForm(isIncome, r),
                        onLongPress: () async {
                          final ok = await confirmDialog(
                            context,
                            'Delete entry?',
                            'This entry will be removed.',
                            confirmLabel: 'Delete',
                          );
                          if (!ok || !context.mounted) return;
                          final done = await runAction(
                            context,
                            () async => state.api.delete(
                              '${isIncome ? '/income' : '/expenses'}/${idOf(r)}',
                            ),
                            success: 'Deleted',
                          );
                          if (done) _reload();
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

class IncomeExpenseForm extends StatefulWidget {
  const IncomeExpenseForm({super.key, required this.income, this.existing});
  final bool income;
  final J? existing;
  @override
  State<IncomeExpenseForm> createState() => _IncomeExpenseFormState();
}

class _IncomeExpenseFormState extends State<IncomeExpenseForm> {
  final _formKey = GlobalKey<FormState>();
  late bool _income = widget.income;
  DateTime _date = DateTime.now();
  String? _category;
  String _method = 'cash';
  String? _accountId;
  String? _entryBy;
  final _purpose = TextEditingController();
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();
  List<String> _cats = [];
  List<(String, String)> _accounts = [];
  List<(String, String)> _staff = [('', 'Me (Owner)')];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _purpose.text = sOf(e['purpose'], sOf(e['title']));
      _amount.text = dOf(e['amount']).toStringAsFixed(0);
      _reference.text = sOf(e['reference']);
      _note.text = sOf(e['note']);
      _category = sOf(e['category']).isEmpty ? null : sOf(e['category']);
      _method = sOf(e['method'], 'cash');
      _date = DateTime.tryParse(sOf(e['date'])) ?? _date;
      _accountId = sOf(e['accountId']).isEmpty ? null : sOf(e['accountId']);
    }
    _loadCats();
    accountOptions().then((a) {
      if (mounted) setState(() => _accounts = a);
    });
    staffOptions(includeMe: true).then((s) {
      if (mounted) setState(() => _staff = s);
    });
  }

  Future<void> _loadCats() async {
    final rows = await state.api.listOrEmpty(
      _income ? '/income-categories' : '/expense-categories',
    );
    final defaults = _income
        ? ['Sales', 'Service', 'Interest Income', 'Investment', 'Other Income']
        : [
            'Rent',
            'Staff Salary',
            'Transport',
            'Utility Bills',
            'Maintenance',
            'Office Expense',
            'Miscellaneous',
          ];
    if (mounted) {
      setState(
        () =>
            _cats = {...defaults, for (final r in rows) sOf(r['name'])}.toList()
              ..sort(),
      );
    }
  }

  Future<void> _addCategory() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(_income ? 'Add Income Category' : 'Add Expense Category'),
        content: TextField(
          controller: c,
          decoration: const InputDecoration(labelText: 'Category Name'),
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
    if (name == null || name.isEmpty || !mounted) return;
    await runAction(context, () async {
      await state.api.post(
        _income ? '/income-categories' : '/expense-categories',
        {'name': name},
      );
    });
    setState(() => _category = name);
    _loadCats();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) {
      snack(context, 'Enter a valid amount', error: true);
      return;
    }
    final purpose = _purpose.text.trim();
    final payload = {
      'title': purpose.isEmpty
          ? (_category ?? (_income ? 'Income' : 'Expense'))
          : purpose,
      'purpose': purpose,
      'category': _category ?? 'General',
      'amount': amount,
      'date': isoDate(_date),
      'method': _method,
      if (_accountId != null && _accountId!.isNotEmpty) 'accountId': _accountId,
      'reference': _reference.text.trim(),
      'note': _note.text.trim(),
    };
    setState(() => _saving = true);
    final path = _income ? '/income' : '/expenses';
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        await state.api.patch('$path/${idOf(widget.existing!)}', payload);
      } else {
        await state.api.post(path, payload);
      }
    }, success: _income ? 'Income saved' : 'Expense saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: widget.existing != null
        ? 'Edit ${_income ? 'Income' : 'Expense'}'
        : 'Add ${_income ? 'Income' : 'Expense'}',
    formKey: _formKey,
    saving: _saving,
    onSave: _save,
    children: [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(
            value: true,
            label: Text('Income'),
            icon: Icon(Icons.south_west),
          ),
          ButtonSegment(
            value: false,
            label: Text('Expense'),
            icon: Icon(Icons.north_east),
          ),
        ],
        selected: {_income},
        onSelectionChanged: widget.existing != null
            ? null
            : (s) {
                setState(() {
                  _income = s.first;
                  _category = null;
                });
                _loadCats();
              },
      ),
      const SizedBox(height: 16),
      DropField<String>(
        label: 'Entry by (staff)',
        value: _entryBy ?? '',
        items: dropItems(_staff),
        onChanged: (v) => setState(() => _entryBy = v),
      ),
      DateField(
        label: 'Date',
        value: _date,
        onChanged: (d) => setState(() => _date = d ?? _date),
      ),
      akField(_purpose, '${_income ? 'Income' : 'Expense'} purpose (Optional)'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: DropField<String>(
              label: 'Select category',
              value: _category,
              hint: 'Select category',
              items: dropItems([for (final c in _cats) (c, c)]),
              onChanged: (v) => setState(() => _category = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14, left: 8),
            child: IconButton.filledTonal(
              onPressed: _addCategory,
              icon: const Icon(Icons.add),
              tooltip: 'Add category',
            ),
          ),
        ],
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: DropField<String>(
              label: 'Payment method',
              value: _method,
              items: dropItems(const [
                ('cash', 'Cash'),
                ('bank', 'Bank'),
                ('mobile_money', 'Mobile Money'),
                ('card', 'Card'),
                ('wallet', 'Wallet'),
              ]),
              onChanged: (v) => setState(() => _method = v ?? 'cash'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: numField(_amount, 'Enter Amount', required: true)),
        ],
      ),
      if (_accounts.isNotEmpty)
        DropField<String>(
          label: 'Account',
          value: _accountId,
          hint: 'Default Cash account',
          items: dropItems(_accounts),
          onChanged: (v) => setState(() => _accountId = v),
        ),
      akField(_reference, 'Reference Number'),
      akField(_note, 'Note (Optional)', maxLines: 2),
    ],
  );
}

// --------------------------------- Parties ---------------------------------
class PartiesScreen extends StatefulWidget {
  const PartiesScreen({
    super.key,
    this.ledgerMode = false,
    this.title = 'All Party',
  });
  final bool ledgerMode;
  final String title;
  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  int _tab = 0;
  String _q = '';
  Timer? _debounce;
  late Future<List<J>> _future;

  static const _tabs = [
    'All',
    'Customer',
    'Supplier',
    'Wholesaler',
    'Dealer',
    'Worker',
  ];
  static const _tabTypes = [
    null,
    'customer',
    'supplier',
    'wholesaler',
    'dealer',
    'worker',
  ];

  Future<List<J>> _load() => state.api
      .get(
        '/parties${queryOf({'type': _tabTypes[_tab], 'search': _q.isEmpty ? null : _q, 'limit': '300'})}',
      )
      .then(asList);

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: widget.title,
    fab: FloatingActionButton.extended(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.person_add_alt),
      label: const Text('Add Party'),
      onPressed: () async {
        final r = await push<bool>(
          context,
          PartyForm(initialType: _tabTypes[_tab] ?? 'customer'),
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
                labels: _tabs,
                index: _tab,
                onChanged: (i) {
                  _tab = i;
                  _reload();
                },
              ),
              const SizedBox(height: 10),
              SearchField(
                hint: 'Search all parties by name or phone',
                onChanged: (v) {
                  _q = v;
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 350), _reload);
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
            emptyMessage: 'No parties found.\nTap Add Party to create one.',
            emptyIcon: Icons.people_outline,
            builder: (rows) => ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final p = rows[i];
                final opening =
                    dOf(p['openingBalance']) - dOf(p['advanceBalance']);
                return RowCard(
                  title: sOf(p['name'], 'Party'),
                  subtitle:
                      '${partyTypeLabel(sOf(p['type'], 'customer'))} • ${sOf(p['phone'])}${sOf(p['address']).isEmpty ? '' : '\n${sOf(p['address'])}'}',
                  trailing: opening == 0 ? null : money(opening.abs()),
                  trailingSub: opening == 0
                      ? null
                      : (opening > 0 ? 'Due' : 'Advance'),
                  trailingColor: opening > 0 ? red : green,
                  onTap: () async {
                    await push(context, PartyDetailScreen(party: p));
                    _reload();
                  },
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
}

class PartyForm extends StatefulWidget {
  const PartyForm({
    super.key,
    this.existing,
    this.initialType = 'customer',
    this.title,
  });
  final J? existing;
  final String initialType;
  final String? title;
  @override
  State<PartyForm> createState() => _PartyFormState();
}

class _PartyFormState extends State<PartyForm> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _opening = TextEditingController();
  final _advance = TextEditingController();
  final _email = TextEditingController();
  final _company = TextEditingController();
  final _city = TextEditingController();
  final _nid = TextEditingController();
  final _creditLimit = TextEditingController();
  final _chargeRate = TextEditingController();
  final _note = TextEditingController();
  late String _type = widget.initialType;
  String _imageUrl = '';
  bool _seeMore = false;
  String? _assignedStaff;
  String? _chargeType;
  List<(String, String)> _staff = [('', 'Shared all staff')];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _phone.text = sOf(e['phone']);
      _name.text = sOf(e['name']);
      _address.text = sOf(e['address']);
      _opening.text = dOf(e['openingBalance']) == 0
          ? ''
          : dOf(e['openingBalance']).toStringAsFixed(0);
      _advance.text = dOf(e['advanceBalance']) == 0
          ? ''
          : dOf(e['advanceBalance']).toStringAsFixed(0);
      _email.text = sOf(e['email']);
      _company.text = sOf(e['companyName']);
      _city.text = sOf(e['city']);
      _nid.text = sOf(e['nid']);
      _creditLimit.text = dOf(e['creditLimit']) == 0
          ? ''
          : dOf(e['creditLimit']).toStringAsFixed(0);
      _chargeRate.text = dOf(e['chargeRate']) == 0
          ? ''
          : dOf(e['chargeRate']).toString();
      _note.text = sOf(e['note']);
      _type = sOf(e['type'], _type);
      _imageUrl = sOf(e['imageUrl']);
      _assignedStaff = sOf(e['assignedStaffId']).isEmpty
          ? ''
          : sOf(e['assignedStaffId']);
      _chargeType = sOf(e['artisanChargeType']).isEmpty
          ? null
          : sOf(e['artisanChargeType']);
      _seeMore = _email.text.isNotEmpty || _company.text.isNotEmpty;
    }
    staffOptions().then((s) {
      if (mounted) setState(() => _staff = [('', 'Shared all staff'), ...s]);
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final payload = {
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'address': _address.text.trim(),
      'type': _type,
      'imageUrl': _imageUrl,
      'openingBalance': double.tryParse(_opening.text.trim()) ?? 0,
      'advanceBalance': double.tryParse(_advance.text.trim()) ?? 0,
      'email': _email.text.trim(),
      'companyName': _company.text.trim(),
      'city': _city.text.trim(),
      'nid': _nid.text.trim(),
      'creditLimit': double.tryParse(_creditLimit.text.trim()) ?? 0,
      'chargeRate': double.tryParse(_chargeRate.text.trim()) ?? 0,
      if (_chargeType != null) 'artisanChargeType': _chargeType,
      if (_assignedStaff != null && _assignedStaff!.isNotEmpty)
        'assignedStaffId': _assignedStaff,
      'note': _note.text.trim(),
    };
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        await state.api.patch('/parties/${idOf(widget.existing!)}', payload);
      } else {
        await state.api.post('/parties', payload);
      }
    }, success: 'Party saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title:
        widget.title ?? (widget.existing != null ? 'Edit Party' : 'Add Party'),
    formKey: _formKey,
    saving: _saving,
    onSave: _save,
    children: [
      PhotoPlaceholder(
        label: 'Add Image',
        url: _imageUrl,
        height: 100,
        onChanged: (v) => setState(() => _imageUrl = v),
      ),
      akField(
        _phone,
        'Phone',
        required: true,
        icon: Icons.phone_outlined,
        keyboard: TextInputType.phone,
        hint: 'Enter phone number',
      ),
      akField(
        _name,
        'Name',
        required: true,
        icon: Icons.person_outline,
        hint: 'Enter name',
      ),
      akField(
        _address,
        'Address',
        icon: Icons.location_on_outlined,
        maxLines: 2,
      ),
      const FieldLabel('Party Type', required: true),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in partyTypes)
            ChoiceChip(
              label: Text(t.$2),
              selected: _type == t.$1,
              showCheckmark: false,
              selectedColor: primary,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: _type == t.$1 ? Colors.white : ink,
                fontWeight: FontWeight.w700,
              ),
              onSelected: (_) => setState(() => _type = t.$1),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(child: numField(_opening, 'Opening Balance')),
          const SizedBox(width: 12),
          Expanded(child: numField(_advance, 'Advanced')),
        ],
      ),
      OutlinedButton.icon(
        onPressed: () => setState(() => _seeMore = !_seeMore),
        icon: Icon(_seeMore ? Icons.expand_less : Icons.expand_more),
        label: Text(_seeMore ? 'See Less' : 'See More'),
      ),
      if (_seeMore) ...[
        const SizedBox(height: 14),
        akField(
          _email,
          'Email',
          icon: Icons.email_outlined,
          keyboard: TextInputType.emailAddress,
        ),
        akField(_company, 'Company / Shop Name'),
        akField(_city, 'City'),
        akField(_nid, 'NID (Optional)'),
        numField(_creditLimit, 'Credit Limit'),
        if (_type == 'worker') ...[
          DropField<String>(
            label: 'Worker Chg. Type',
            value: _chargeType,
            hint: 'Select charge type',
            items: dropItems(const [
              ('per_piece', 'Per Piece'),
              ('per_kg', 'Per KG'),
              ('per_day', 'Per Day'),
              ('fixed', 'Fixed'),
            ]),
            onChanged: (v) => setState(() => _chargeType = v),
          ),
          numField(_chargeRate, 'Charge Rate'),
        ],
        akField(_note, 'Note (Optional)', maxLines: 2),
      ],
      const SizedBox(height: 14),
      DropField<String>(
        label: 'Assigned staff',
        value: _assignedStaff ?? '',
        items: dropItems(_staff),
        onChanged: (v) => setState(() => _assignedStaff = v),
      ),
    ],
  );
}

class PartyDetailScreen extends StatefulWidget {
  const PartyDetailScreen({super.key, required this.party});
  final J party;
  @override
  State<PartyDetailScreen> createState() => _PartyDetailScreenState();
}

class _PartyDetailScreenState extends State<PartyDetailScreen> {
  late Future<J> _future;
  void _reload() => setState(() => _future = _load());
  Future<J> _load() async => asMap(
    unwrap(await state.api.get('/parties/${idOf(widget.party)}/ledger')),
  );

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  bool get _receivable => [
    'customer',
    'wholesaler',
    'dealer',
  ].contains(sOf(widget.party['type'], 'customer'));

  Future<void> _collect(double balance) async {
    final done = await collectDueSheet(
      context,
      partyType: 'party',
      partyId: idOf(widget.party),
      partyName: sOf(widget.party['name']),
      balance: balance,
      receivable: _receivable,
    );
    if (done) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.party;
    return AkScaffold(
      title: sOf(p['name'], 'Party'),
      actions: [
        IconButton(
          icon: const Icon(Icons.edit_outlined),
          tooltip: 'Edit party',
          onPressed: () async {
            final r = await push<bool>(context, PartyForm(existing: p));
            if (r == true && context.mounted) Navigator.pop(context, true);
          },
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Delete party',
          onPressed: () async {
            final ok = await confirmDialog(
              context,
              'Delete party?',
              'Ledger history stays in reports, but the party will be removed.',
              confirmLabel: 'Delete',
            );
            if (!ok || !context.mounted) return;
            final done = await runAction(
              context,
              () async => state.api.delete('/parties/${idOf(p)}'),
              success: 'Party deleted',
            );
            if (done && context.mounted) Navigator.pop(context, true);
          },
        ),
      ],
      body: AsyncView<J>(
        future: _future,
        onRetry: _reload,
        builder: (data) {
          final balance = dOf(data['balance']);
          final entries = asList(data['entries']);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      AvatarCircle(name: sOf(p['name']), size: 54),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sOf(p['name']),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${partyTypeLabel(sOf(p['type'], 'customer'))} • ${sOf(p['phone'])}',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 13,
                              ),
                            ),
                            if (sOf(p['address']).isNotEmpty)
                              Text(
                                sOf(p['address']),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [primary, purple]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            balance >= 0
                                ? 'Due to collect'
                                : 'Advance / payable',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            money(balance.abs()),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: primaryDark,
                      ),
                      onPressed: () => _collect(balance),
                      child: Text(_receivable ? 'Collect Due' : 'Pay Due'),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Ledger'),
              if (entries.isEmpty)
                const SizedBox(
                  height: 200,
                  child: EmptyView(
                    message: 'No ledger entries yet.',
                    icon: Icons.receipt_long_outlined,
                  ),
                ),
              for (final e in entries.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: RowCard(
                    title: sOf(e['description'], titleCase(sOf(e['type']))),
                    subtitle:
                        '${dateFmt(e['date'])} • ${titleCase(sOf(e['type']))} • Balance ${money(dOf(e['balance']).abs())}${dOf(e['balance']) < 0 ? ' (advance)' : ''}',
                    trailing: dOf(e['debit']) > 0
                        ? '+ ${money(dOf(e['debit']))}'
                        : '- ${money(dOf(e['credit']))}',
                    trailingColor: dOf(e['debit']) > 0 ? red : green,
                    leading: IconBadge(
                      icon: dOf(e['debit']) > 0
                          ? Icons.north_east
                          : Icons.south_west,
                      color: dOf(e['debit']) > 0 ? red : green,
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

/// Collect / pay due sheet. Returns true when saved.
Future<bool> collectDueSheet(
  BuildContext context, {
  required String partyType,
  required String partyId,
  required String partyName,
  required double balance,
  required bool receivable,
}) async {
  final amount = TextEditingController(
    text: balance.abs() > 0 ? balance.abs().toStringAsFixed(0) : '',
  );
  final reference = TextEditingController();
  final note = TextEditingController();
  var method = 'cash';
  String? accountId;
  final accounts = await accountOptions();
  if (!context.mounted) return false;
  final result = await showModalBottomSheet<bool>(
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
            14,
            20,
            20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  receivable
                      ? 'Collect Due — $partyName'
                      : 'Pay Due — $partyName',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                SummaryRow(
                  'Current balance',
                  money(balance.abs()),
                  bold: true,
                  color: balance >= 0 ? red : green,
                ),
                const SizedBox(height: 10),
                numField(
                  amount,
                  receivable ? 'Amount being collected' : 'Amount being paid',
                  required: true,
                ),
                DropField<String>(
                  label: 'Payment method',
                  value: method,
                  items: dropItems(const [
                    ('cash', 'Cash'),
                    ('bank', 'Bank'),
                    ('mobile_money', 'Mobile Money'),
                    ('card', 'Card'),
                    ('wallet', 'Wallet'),
                  ]),
                  onChanged: (v) => setSheet(() => method = v ?? 'cash'),
                ),
                if (accounts.isNotEmpty)
                  DropField<String>(
                    label: 'Account',
                    value: accountId,
                    hint: 'Default Cash account',
                    items: dropItems(accounts),
                    onChanged: (v) => setSheet(() => accountId = v),
                  ),
                akField(reference, 'Reference Number'),
                akField(note, 'Note (Optional)'),
                FilledButton.icon(
                  onPressed: () async {
                    final amt = double.tryParse(amount.text.trim()) ?? 0;
                    if (amt <= 0) {
                      snack(ctx, 'Enter a valid amount', error: true);
                      return;
                    }
                    final ok = await runAction(ctx, () async {
                      await state.api.post('/due-collection', {
                        'partyType': partyType,
                        'partyId': partyId,
                        'amount': amt,
                        'method': method,
                        if (accountId != null) 'accountId': accountId,
                        'reference': reference.text.trim(),
                        'note': note.text.trim(),
                        'kind': receivable ? 'collection' : 'payment',
                      });
                    }, success: receivable ? 'Due collected' : 'Due paid');
                    if (ok && ctx.mounted) Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.check),
                  label: Text(receivable ? 'Collect' : 'Pay'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return result ?? false;
}

// ------------------------------ Due list / collection ----------------------
class DueListScreen extends StatefulWidget {
  const DueListScreen({super.key});
  @override
  State<DueListScreen> createState() => _DueListScreenState();
}

class _DueListScreenState extends State<DueListScreen> {
  int _tab = 0;
  String _q = '';
  late Future<J> _future;
  static const _tabs = [
    'All',
    'Customer',
    'Supplier',
    'Wholesaler',
    'Dealer',
    'Worker',
  ];
  static const _types = [
    null,
    'customer',
    'supplier',
    'wholesaler',
    'dealer',
    'worker',
  ];

  Future<J> _load() async => asMap(unwrap(await state.api.get('/due-list')));
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Due List',
    actions: [
      IconButton(
        icon: const Icon(Icons.download_outlined),
        tooltip: 'Copy due list',
        onPressed: () async {
          final data = await _future;
          final parties = asList(data['parties']);
          final lines = [
            'Name,Phone,Type,Balance',
            for (final r in parties)
              '${sOf(asMap(r['party'])['name'])},${sOf(asMap(r['party'])['phone'])},${sOf(asMap(r['party'])['type'])},${dOf(r['balance'])}',
          ];
          if (context.mounted) {
            copyText(context, lines.join('\n'), 'Due list CSV');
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
              ChipTabs(
                labels: _tabs,
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: 10),
              SearchField(
                hint: 'Search by name or phone',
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
              final totals = asMap(data['totals']);
              var rows = asList(data['parties']);
              // Legacy customers/suppliers dues (pre-unified parties).
              final legacy = <J>[
                for (final r in asList(data['receivables']))
                  {
                    'party': {
                      ...asMap(r['customer']),
                      'type': 'customer',
                      '_legacy': 'customer',
                    },
                    'balance': r['balance'],
                  },
                for (final r in asList(data['payables']))
                  {
                    'party': {
                      ...asMap(r['supplier']),
                      'type': 'supplier',
                      '_legacy': 'supplier',
                    },
                    'balance': -(dOf(r['balance'])),
                  },
              ];
              rows = [...rows, ...legacy];
              rows = rows.where((r) {
                final p = asMap(r['party']);
                if (_types[_tab] != null && sOf(p['type']) != _types[_tab]) {
                  return false;
                }
                if (_q.isNotEmpty &&
                    !'${sOf(p['name'])} ${sOf(p['phone'])}'
                        .toLowerCase()
                        .contains(_q)) {
                  return false;
                }
                return true;
              }).toList();
              final receivable =
                  dOf(totals['partyReceivable']) + dOf(totals['receivable']);
              final payable =
                  dOf(totals['partyPayable']) + dOf(totals['payable']);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StatMini(
                          label: 'Due to Collect (AR)',
                          value: money(receivable),
                          icon: Icons.south_west,
                          color: green,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatMini(
                          label: 'Due to Pay (AP)',
                          value: money(payable),
                          icon: Icons.north_east,
                          color: red,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (rows.isEmpty)
                    const SizedBox(
                      height: 240,
                      child: EmptyView(
                        message:
                            'No dues found. Do a due transaction to see the due list.',
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                    ),
                  for (final r in rows)
                    Builder(
                      builder: (context) {
                        final p = asMap(r['party']);
                        final balance = dOf(r['balance']);
                        final receivableParty = balance >= 0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: RowCard(
                            title: sOf(p['name'], 'Party'),
                            subtitle:
                                '${partyTypeLabel(sOf(p['type'], 'customer'))} • ${sOf(p['phone'])}',
                            trailing: money(balance.abs()),
                            trailingSub: receivableParty
                                ? 'To collect'
                                : 'To pay',
                            trailingColor: receivableParty ? green : red,
                            onTap: () async {
                              final legacyKind = sOf(p['_legacy']);
                              final done = await collectDueSheet(
                                context,
                                partyType: legacyKind.isEmpty
                                    ? 'party'
                                    : legacyKind,
                                partyId: idOf(p),
                                partyName: sOf(p['name']),
                                balance: balance,
                                receivable: receivableParty,
                              );
                              if (done) _reload();
                            },
                          ),
                        );
                      },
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

class DueCollectionScreen extends StatefulWidget {
  const DueCollectionScreen({super.key});
  @override
  State<DueCollectionScreen> createState() => _DueCollectionScreenState();
}

class _DueCollectionScreenState extends State<DueCollectionScreen> {
  PeriodSelection _period = PeriodSelection(Period.monthly);
  String _q = '';
  late Future<List<J>> _future;

  Future<List<J>> _load() async {
    final rows = asList(
      await state.api.get(
        '/due-collection${queryOf({..._period.params, 'limit': '300'})}',
      ),
    );
    // Resolve party names for display.
    final parties = await state.api.listOrEmpty('/parties?limit=300');
    final names = {for (final p in parties) idOf(p): sOf(p['name'])};
    for (final r in rows) {
      r['_partyName'] =
          names[sOf(r['partyId'])] ?? titleCase(sOf(r['partyType'], 'party'));
    }
    return rows;
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Due Collection',
    fab: FloatingActionButton.extended(
      backgroundColor: green,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add),
      label: const Text('Collect Due'),
      onPressed: () async {
        final party = await chooseParty(context, title: 'Choose a Party');
        if (party == null || !context.mounted) return;
        final ledger = await state.api.mapOrEmpty(
          '/parties/${idOf(party)}/ledger',
        );
        if (!context.mounted) return;
        final balance = dOf(ledger['balance']);
        final done = await collectDueSheet(
          context,
          partyType: 'party',
          partyId: idOf(party),
          partyName: sOf(party['name']),
          balance: balance,
          receivable: balance >= 0,
        );
        if (done) _reload();
      },
    ),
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
                hint: 'Search by invoice, name or phone',
                onChanged: (v) => setState(() => _q = v.toLowerCase()),
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<List<J>>(
            future: _future,
            onRetry: _reload,
            isEmpty: (d) => d.isEmpty,
            emptyMessage: 'No due collections in this period.',
            emptyIcon: Icons.payments_outlined,
            builder: (rows) {
              final filtered = rows
                  .where(
                    (r) =>
                        _q.isEmpty ||
                        '${sOf(r['_partyName'])} ${sOf(r['reference'])} ${sOf(r['note'])}'
                            .toLowerCase()
                            .contains(_q),
                  )
                  .toList();
              final received = filtered
                  .where((r) => sOf(r['kind']) != 'payment')
                  .fold<double>(0, (a, r) => a + dOf(r['amount']));
              final paid = filtered
                  .where((r) => sOf(r['kind']) == 'payment')
                  .fold<double>(0, (a, r) => a + dOf(r['amount']));
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          SummaryRow(
                            'Due Received',
                            money(received),
                            color: green,
                          ),
                          SummaryRow('Due Paid', money(paid), color: red),
                          const Divider(),
                          SummaryRow('Net', money(received - paid), bold: true),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final r in filtered)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RowCard(
                        title: sOf(r['_partyName'], 'Party'),
                        subtitle:
                            '${dateFmt(r['date'])} • ${titleCase(sOf(r['method'], 'cash'))}${sOf(r['reference']).isEmpty ? '' : ' • Ref ${sOf(r['reference'])}'}${sOf(r['note']).isEmpty ? '' : '\n${sOf(r['note'])}'}',
                        trailing:
                            '${sOf(r['kind']) == 'payment' ? '-' : '+'} ${money(dOf(r['amount']))}',
                        trailingColor: sOf(r['kind']) == 'payment'
                            ? red
                            : green,
                        leading: IconBadge(
                          icon: sOf(r['kind']) == 'payment'
                              ? Icons.north_east
                              : Icons.south_west,
                          color: sOf(r['kind']) == 'payment' ? red : green,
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

// ------------------------------- Accounts ----------------------------------
class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'My Accounts',
    path: '/accounts',
    icon: Icons.account_balance_outlined,
    searchHint: 'Search accounts',
    emptyMessage:
        'No accounts yet. Cash in hand is created with your business.',
    fabLabel: 'Add Account',
    tileTitle: (a) => sOf(a['name'], 'Account'),
    tileSubtitle: (a) =>
        '${titleCase(sOf(a['type'], 'cash'))}${sOf(a['bankName']).isEmpty ? '' : ' • ${sOf(a['bankName'])}'}${sOf(a['accountNumber']).isEmpty ? '' : ' • ${sOf(a['accountNumber'])}'}${bOf(a['isDefault']) ? ' • Default' : ''}',
    tileTrailing: (a) => money(dOf(a['balance'])),
    tileTrailingSub: (a) => 'Balance',
    header: (rows) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [primary, purple]),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.account_balance_wallet,
              color: Colors.white,
              size: 34,
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Available Balance',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                Text(
                  money(rows.fold<double>(0, (a, r) => a + dOf(r['balance']))),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
    formBuilder: (existing) => AccountForm(existing: existing),
    onTap: (a, reload) async {
      await push(context, AccountDetailScreen(account: a));
      reload();
    },
  );
}

class AccountForm extends StatefulWidget {
  const AccountForm({super.key, this.existing});
  final J? existing;
  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _number = TextEditingController();
  final _bank = TextEditingController();
  final _opening = TextEditingController();
  final _note = TextEditingController();
  String _type = 'bank';
  bool _isDefault = false;
  bool _saving = false;

  static const _types = <(String, String, IconData)>[
    ('bank', 'Bank', Icons.account_balance),
    ('mobile_money', 'Mobile Money', Icons.phone_android),
    ('card', 'Credit Card', Icons.credit_card),
    ('card', 'Debit Card', Icons.credit_card_outlined),
    ('cash', 'Cash', Icons.payments_outlined),
    ('other', 'Other', Icons.wallet_outlined),
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = sOf(e['name']);
      _number.text = sOf(e['accountNumber']);
      _bank.text = sOf(e['bankName']);
      _opening.text = dOf(e['openingBalance']) == 0
          ? ''
          : dOf(e['openingBalance']).toStringAsFixed(0);
      _note.text = sOf(e['note']);
      _type = sOf(e['type'], 'bank');
      _isDefault = bOf(e['isDefault']);
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final payload = {
      'name': _name.text.trim(),
      'type': _type,
      'accountNumber': _number.text.trim(),
      'bankName': _bank.text.trim(),
      'openingBalance': double.tryParse(_opening.text.trim()) ?? 0,
      'isDefault': _isDefault,
      'note': _note.text.trim(),
    };
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        await state.api.patch('/accounts/${idOf(widget.existing!)}', payload);
      } else {
        await state.api.post('/accounts', payload);
      }
    }, success: 'Account saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: widget.existing != null ? 'Edit Account' : 'Add Account',
    formKey: _formKey,
    saving: _saving,
    onSave: _save,
    children: [
      const FieldLabel('Select Payment Type', required: true),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final t in _types)
            ChoiceChip(
              avatar: Icon(
                t.$3,
                size: 17,
                color: _type == t.$1 ? Colors.white : primary,
              ),
              label: Text(t.$2),
              selected: _type == t.$1,
              showCheckmark: false,
              selectedColor: primary,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: _type == t.$1 ? Colors.white : ink,
                fontWeight: FontWeight.w700,
              ),
              onSelected: (_) => setState(() => _type = t.$1),
            ),
        ],
      ),
      const SizedBox(height: 18),
      akField(
        _name,
        'Account Name',
        required: true,
        hint: 'e.g. Meezan Bank, JazzCash',
      ),
      if (_type == 'bank') akField(_bank, 'Bank Name'),
      if (_type != 'cash') akField(_number, 'Account Number'),
      numField(_opening, 'Opening Balance'),
      SwitchRow(
        label: 'Default account',
        subtitle: 'Payments go here when no account is selected',
        value: _isDefault,
        onChanged: (v) => setState(() => _isDefault = v),
      ),
      akField(_note, 'Note (Optional)', maxLines: 2),
    ],
  );
}

class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({super.key, required this.account});
  final J account;
  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  late Future<List<J>> _future;
  void _reload() => setState(() => _future = _load());
  Future<List<J>> _load() async => asList(
    await state.api.get(
      '/accounts/${idOf(widget.account)}/transactions?limit=300',
    ),
  );

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.account;
    return AkScaffold(
      title: sOf(a['name'], 'Account'),
      actions: [
        IconButton(
          icon: const Icon(Icons.edit_outlined),
          onPressed: () async {
            final r = await push<bool>(context, AccountForm(existing: a));
            if (r == true && context.mounted) Navigator.pop(context, true);
          },
        ),
      ],
      body: AsyncView<List<J>>(
        future: _future,
        onRetry: _reload,
        builder: (rows) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SummaryRow('Type', titleCase(sOf(a['type'], 'cash'))),
                    SummaryRow(
                      'Opening Balance',
                      money(dOf(a['openingBalance'])),
                    ),
                    const Divider(),
                    SummaryRow(
                      'Current Balance',
                      money(dOf(a['balance'])),
                      bold: true,
                      color: primary,
                    ),
                  ],
                ),
              ),
            ),
            const SectionTitle('Transactions'),
            if (rows.isEmpty)
              const SizedBox(
                height: 200,
                child: EmptyView(
                  message: 'No transactions in this account yet.',
                ),
              ),
            for (final r in rows) TxnRow(txn: r),
          ],
        ),
      ),
    );
  }
}

class TxnRow extends StatelessWidget {
  const TxnRow({super.key, required this.txn});
  final J txn;
  @override
  Widget build(BuildContext context) {
    final isIn = sOf(txn['direction']) == 'in';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RowCard(
        title: sOf(txn['note'], titleCase(sOf(txn['type'], 'Transaction'))),
        subtitle:
            '${dateFmt(txn['date'])} • ${titleCase(sOf(txn['type']))}${sOf(txn['category']).isEmpty ? '' : ' • ${sOf(txn['category'])}'}${sOf(txn['reference']).isEmpty ? '' : ' • ${sOf(txn['reference'])}'}',
        trailing: '${isIn ? '+' : '-'} ${money(dOf(txn['amount']))}',
        trailingColor: isIn ? green : red,
        leading: IconBadge(
          icon: isIn ? Icons.south_west : Icons.north_east,
          color: isIn ? green : red,
        ),
      ),
    );
  }
}

// ------------------------------ Transactions -------------------------------
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  int _tab = 0;
  PeriodSelection _period = PeriodSelection(Period.monthly);
  late Future<(List<J>, J, double)> _future;

  static const _tabs = [
    'All',
    'Income',
    'Expense',
    'Sales',
    'Purchase',
    'Due Collection',
    'Due Paid',
    'Invest',
    'Invest Return',
    'Loan',
    'Production',
    'Loan Profit',
    'Loan Return',
  ];
  static const _apiTabs = [
    'all',
    'income',
    'expense',
    'sale',
    'purchase',
    'due',
    'due',
    'invest',
    'invest',
    'loan',
    'production',
    'loan',
    'loan',
  ];

  Future<(List<J>, J, double)> _load() async {
    final res = await state.api.get(
      '/transactions${queryOf({'tab': _apiTabs[_tab], ..._period.params, 'limit': '300'})}',
    );
    var rows = asList(res);
    // Client-side split for tabs the backend groups together.
    rows = switch (_tab) {
      5 => rows.where((r) => sOf(r['direction']) == 'in').toList(),
      6 => rows.where((r) => sOf(r['direction']) == 'out').toList(),
      8 => rows.where((r) => sOf(r['direction']) == 'out').toList(),
      11 =>
        rows
            .where((r) => sOf(r['note']).toLowerCase().contains('profit'))
            .toList(),
      12 =>
        rows
            .where((r) => sOf(r['note']).toLowerCase().contains('return'))
            .toList(),
      _ => rows,
    };
    final accounts = await state.api.listOrEmpty('/accounts');
    final closing = accounts.fold<double>(0, (a, r) => a + dOf(r['balance']));
    return (rows, asMap(asMap(res)['totals']), closing);
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Transactions',
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              ChipTabs(
                labels: _tabs,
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
          child: AsyncView<(List<J>, J, double)>(
            future: _future,
            onRetry: _reload,
            builder: (data) {
              final (rows, _, closing) = data;
              final totalIn = rows
                  .where((r) => sOf(r['direction']) == 'in')
                  .fold<double>(0, (a, r) => a + dOf(r['amount']));
              final totalOut = rows
                  .where((r) => sOf(r['direction']) == 'out')
                  .fold<double>(0, (a, r) => a + dOf(r['amount']));
              final net = totalIn - totalOut;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  if (rows.isEmpty)
                    const SizedBox(
                      height: 240,
                      child: EmptyView(
                        message: 'No transactions in this period.',
                        icon: Icons.receipt_long_outlined,
                      ),
                    ),
                  for (final r in rows) TxnRow(txn: r),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          SummaryRow(
                            'Total ${state.creditLabel}',
                            money(totalIn),
                            color: green,
                          ),
                          SummaryRow(
                            'Total ${state.debitLabel}',
                            money(totalOut),
                            color: red,
                          ),
                          SummaryRow('Balance', money(net), bold: true),
                          const Divider(),
                          SummaryRow('Opening Balance', money(closing - net)),
                          SummaryRow(
                            'Closing Balance',
                            money(closing),
                            bold: true,
                            color: primary,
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

// ---------------------------- Balance Transfer -----------------------------
class BalanceTransferScreen extends StatefulWidget {
  const BalanceTransferScreen({super.key});
  @override
  State<BalanceTransferScreen> createState() => _BalanceTransferScreenState();
}

class _BalanceTransferScreenState extends State<BalanceTransferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  List<J> _accounts = [];
  String? _from;
  String? _to;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    state.api.listOrEmpty('/accounts').then((a) {
      if (mounted) setState(() => _accounts = a);
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_from == null || _to == null) {
      snack(context, 'Select both accounts', error: true);
      return;
    }
    if (_from == _to) {
      snack(context, 'Source and destination are the same', error: true);
      return;
    }
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) {
      snack(context, 'Enter a valid amount', error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      await state.api.post('/accounts/transfer', {
        'fromAccountId': _from,
        'toAccountId': _to,
        'amount': amount,
        'note': _note.text.trim(),
      });
    }, success: 'Balance transferred');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final items = _accounts
        .map(
          (a) => (idOf(a), '${sOf(a['name'])} • ${money(dOf(a['balance']))}'),
        )
        .toList();
    return FormScaffold(
      title: 'Balance Transfer',
      formKey: _formKey,
      saving: _saving,
      saveLabel: 'Transfer',
      onSave: _save,
      children: [
        const EmptyView(
          message:
              'Move money between your accounts.\nBoth balances update instantly.',
          icon: Icons.swap_horiz,
        ),
        const SizedBox(height: 8),
        DropField<String>(
          label: 'From Account',
          required: true,
          value: _from,
          hint: 'Select account',
          items: dropItems(items),
          onChanged: (v) => setState(() => _from = v),
        ),
        DropField<String>(
          label: 'To Account',
          required: true,
          value: _to,
          hint: 'Select account',
          items: dropItems(items),
          onChanged: (v) => setState(() => _to = v),
        ),
        numField(_amount, 'Amount', required: true),
        akField(_note, 'Note (Optional)', maxLines: 2),
      ],
    );
  }
}

// ------------------------------ Loss / Profit ------------------------------
class LossProfitScreen extends StatefulWidget {
  const LossProfitScreen({super.key});
  @override
  State<LossProfitScreen> createState() => _LossProfitScreenState();
}

class _LossProfitScreenState extends State<LossProfitScreen> {
  PeriodSelection _period = PeriodSelection(Period.monthly);
  String _q = '';
  late Future<(J, List<J>)> _future;

  Future<(J, List<J>)> _load() async {
    final q = queryOf(_period.params);
    final results = await Future.wait([
      state.api.mapOrEmpty('/loss-profit$q'),
      state.api.listOrEmpty(
        '/sales${queryOf({..._period.params, 'limit': '300'})}',
      ),
    ]);
    return (results[0] as J, results[1] as List<J>);
  }

  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: 'Loss / Profit',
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
                hint: 'Search by invoice or name',
                onChanged: (v) => setState(() => _q = v.toLowerCase()),
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<(J, List<J>)>(
            future: _future,
            onRetry: _reload,
            builder: (data) {
              final (lp, sales) = data;
              // Per-invoice profit from item rate vs cost.
              final rows = <(J, double)>[];
              for (final s in sales) {
                var profit = 0.0;
                for (final i in asList(s['items'])) {
                  profit +=
                      dOf(i['qty']) * (dOf(i['rate']) - dOf(i['costPrice'])) -
                      dOf(i['discount']);
                }
                profit -= dOf(s['discountAmount']);
                if (_q.isEmpty ||
                    '${sOf(s['invoiceNo'])} ${sOf(s['walkInName'])}'
                        .toLowerCase()
                        .contains(_q)) {
                  rows.add((s, profit));
                }
              }
              final totalProfit = rows
                  .where((r) => r.$2 >= 0)
                  .fold<double>(0, (a, r) => a + r.$2);
              final totalLoss = rows
                  .where((r) => r.$2 < 0)
                  .fold<double>(0, (a, r) => a - r.$2);
              final net = dOf(lp['netProfit']);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: net >= 0 ? [green, primary] : [red, purple],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          net >= 0 ? Icons.trending_up : Icons.trending_down,
                          color: Colors.white,
                          size: 36,
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              net >= 0 ? 'Net Profit' : 'Net Loss',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              money(net.abs()),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          SummaryRow(
                            'Revenue (Sales)',
                            money(dOf(lp['revenue'])),
                          ),
                          SummaryRow('Cost of Goods', money(dOf(lp['cogs']))),
                          SummaryRow(
                            'Gross Profit',
                            money(dOf(lp['grossProfit'])),
                            bold: true,
                          ),
                          SummaryRow(
                            'Other Income',
                            money(dOf(lp['income'])),
                            color: green,
                          ),
                          SummaryRow(
                            'Expenses',
                            money(dOf(lp['expenses'])),
                            color: red,
                          ),
                          SummaryRow(
                            'Damage Loss',
                            money(dOf(lp['damageLoss'])),
                            color: red,
                          ),
                          SummaryRow('Purchases', money(dOf(lp['purchases']))),
                          const Divider(),
                          SummaryRow(
                            'Net Profit / Loss',
                            money(net),
                            bold: true,
                            color: net >= 0 ? green : red,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SectionTitle('Invoice-wise Profit / Loss'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: const [
                          SizedBox(
                            width: 34,
                            child: Text(
                              'SL',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'Date / INV NO',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 92,
                            child: Text(
                              'Profit',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 92,
                            child: Text(
                              'Loss',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (rows.isEmpty)
                    const SizedBox(
                      height: 180,
                      child: EmptyView(
                        message: 'No sales in this period.',
                        icon: Icons.trending_up,
                      ),
                    ),
                  for (var i = 0; i < rows.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 34,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(color: muted),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      sOf(rows[i].$1['invoiceNo']),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      dateFmt(rows[i].$1['date']),
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 92,
                                child: Text(
                                  rows[i].$2 >= 0 ? money(rows[i].$2) : '—',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    color: green,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 92,
                                child: Text(
                                  rows[i].$2 < 0 ? money(-rows[i].$2) : '—',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    color: red,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          SummaryRow(
                            'Total Profit',
                            money(totalProfit),
                            color: green,
                          ),
                          SummaryRow(
                            'Total Loss',
                            money(totalLoss),
                            color: red,
                          ),
                          const Divider(),
                          SummaryRow(
                            'Net (invoices)',
                            money(totalProfit - totalLoss),
                            bold: true,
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

// --------------------------------- Invest ----------------------------------
class InvestorForm extends StatelessWidget {
  const InvestorForm({super.key, this.existing});
  final J? existing;
  @override
  Widget build(BuildContext context) => GenericForm(
    title: existing != null ? 'Edit Investor' : 'Add Investor',
    path: '/investors',
    existing: existing,
    specs: const [
      FSpec('phone', 'Phone', type: 'phone', required: true),
      FSpec('name', 'Investor Name', required: true),
      FSpec('address', 'Address', type: 'textarea'),
      FSpec('email', 'Email', type: 'email'),
      FSpec('note', 'Note (Optional)', type: 'textarea'),
    ],
  );
}

class InvestScreen extends StatefulWidget {
  const InvestScreen({super.key, this.listMode = false});
  final bool listMode;
  @override
  State<InvestScreen> createState() => _InvestScreenState();
}

class _InvestScreenState extends State<InvestScreen> {
  String _q = '';
  late Future<J> _future;
  Future<J> _load() async => asMap(unwrap(await state.api.get('/invest')));
  void _reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) => AkScaffold(
    title: widget.listMode ? 'Invest List' : 'Invest',
    fab: FloatingActionButton.extended(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.person_add_alt),
      label: const Text('Add Investor'),
      onPressed: () async {
        final r = await push<bool>(context, const InvestorForm());
        if (r == true) _reload();
      },
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SearchField(
            hint: widget.listMode
                ? 'Search investors'
                : 'Choose an investor — search by name or phone',
            onChanged: (v) => setState(() => _q = v.toLowerCase()),
          ),
        ),
        Expanded(
          child: AsyncView<J>(
            future: _future,
            onRetry: _reload,
            builder: (data) {
              final totals = asMap(data['totals']);
              final rows = asList(data['investors'])
                  .where(
                    (r) =>
                        _q.isEmpty ||
                        '${sOf(r['name'])} ${sOf(r['phone'])}'
                            .toLowerCase()
                            .contains(_q),
                  )
                  .toList();
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StatMini(
                          label: 'Total Invested',
                          value: money(dOf(totals['totalInvested'])),
                          icon: Icons.savings_outlined,
                          color: green,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatMini(
                          label: 'Balance',
                          value: money(dOf(totals['balance'])),
                          icon: Icons.account_balance_wallet_outlined,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: StatMini(
                          label: 'Total Returned',
                          value: money(dOf(totals['totalReturned'])),
                          icon: Icons.undo_outlined,
                          color: amber,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatMini(
                          label: 'Total Profit',
                          value: money(dOf(totals['totalProfit'])),
                          icon: Icons.trending_up,
                          color: purple,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (rows.isEmpty)
                    const SizedBox(
                      height: 220,
                      child: EmptyView(
                        message:
                            'No investors yet.\nTap Add Investor to create one.',
                        icon: Icons.savings_outlined,
                      ),
                    ),
                  for (final r in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RowCard(
                        title: sOf(r['name'], 'Investor'),
                        subtitle:
                            '${sOf(r['phone'])} • Invested ${money(dOf(r['totalInvested']))} • Profit ${money(dOf(r['totalProfit']))}',
                        trailing: money(dOf(r['balance'])),
                        trailingSub: 'Balance',
                        onTap: () async {
                          await push(
                            context,
                            InvestorDetailScreen(investor: r),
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

class InvestorDetailScreen extends StatefulWidget {
  const InvestorDetailScreen({super.key, required this.investor});
  final J investor;
  @override
  State<InvestorDetailScreen> createState() => _InvestorDetailScreenState();
}

class _InvestorDetailScreenState extends State<InvestorDetailScreen> {
  late Future<List<J>> _future;
  void _reload() => setState(() => _future = _load());
  Future<List<J>> _load() async => asList(
    await state.api.get('/investors/${idOf(widget.investor)}/entries'),
  );

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _addEntry() async {
    final amount = TextEditingController();
    final note = TextEditingController();
    var type = 'invest';
    String? accountId;
    final accounts = await accountOptions();
    if (!mounted) return;
    final done = await showModalBottomSheet<bool>(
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
                    'Add Invest Entry',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  ChipTabs(
                    labels: const ['Invest', 'Return', 'Profit'],
                    index: ['invest', 'return', 'profit'].indexOf(type),
                    onChanged: (i) => setSheet(
                      () => type = ['invest', 'return', 'profit'][i],
                    ),
                  ),
                  const SizedBox(height: 14),
                  numField(amount, 'Amount', required: true),
                  if (accounts.isNotEmpty)
                    DropField<String>(
                      label: 'Account',
                      value: accountId,
                      hint: 'Default Cash account',
                      items: dropItems(accounts),
                      onChanged: (v) => setSheet(() => accountId = v),
                    ),
                  akField(note, 'Note (Optional)'),
                  FilledButton.icon(
                    onPressed: () async {
                      final amt = double.tryParse(amount.text.trim()) ?? 0;
                      if (amt <= 0) {
                        snack(ctx, 'Enter a valid amount', error: true);
                        return;
                      }
                      final ok = await runAction(ctx, () async {
                        await state.api.post(
                          '/investors/${idOf(widget.investor)}/entries',
                          {
                            'type': type,
                            'amount': amt,
                            if (accountId != null) 'accountId': accountId,
                            'note': note.text.trim(),
                          },
                        );
                      }, success: 'Entry saved');
                      if (ok && ctx.mounted) Navigator.pop(ctx, true);
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('Save Entry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (done == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.investor;
    return AkScaffold(
      title: sOf(inv['name'], 'Investor'),
      fab: FloatingActionButton.extended(
        backgroundColor: green,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Entry'),
        onPressed: _addEntry,
      ),
      body: AsyncView<List<J>>(
        future: _future,
        onRetry: _reload,
        builder: (rows) {
          final invested = rows
              .where((r) => sOf(r['type']) == 'invest')
              .fold<double>(0, (a, r) => a + dOf(r['amount']));
          final returned = rows
              .where((r) => sOf(r['type']) == 'return')
              .fold<double>(0, (a, r) => a + dOf(r['amount']));
          final profit = rows
              .where((r) => sOf(r['type']) == 'profit')
              .fold<double>(0, (a, r) => a + dOf(r['amount']));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      SummaryRow(
                        'Total Invested',
                        money(invested),
                        color: green,
                      ),
                      SummaryRow(
                        'Total Returned',
                        money(returned),
                        color: amber,
                      ),
                      SummaryRow('Profit Paid', money(profit), color: purple),
                      const Divider(),
                      SummaryRow(
                        'Balance',
                        money(invested - returned),
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
              const SectionTitle('Entries'),
              if (rows.isEmpty)
                const SizedBox(
                  height: 200,
                  child: EmptyView(message: 'No entries yet.'),
                ),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: RowCard(
                    title: titleCase(sOf(r['type'])),
                    subtitle:
                        '${dateFmt(r['date'])}${sOf(r['note']).isEmpty ? '' : ' • ${sOf(r['note'])}'}',
                    trailing:
                        '${sOf(r['type']) == 'invest' ? '+' : '-'} ${money(dOf(r['amount']))}',
                    trailingColor: sOf(r['type']) == 'invest' ? green : red,
                    leading: IconBadge(
                      icon: Icons.savings_outlined,
                      color: colorFor(sOf(r['type'])),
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

// ---------------------------------- Loan -----------------------------------
class LoanScreen extends StatelessWidget {
  const LoanScreen({super.key});
  @override
  Widget build(BuildContext context) => CrudList(
    title: 'Loan',
    path: '/loans',
    icon: Icons.handshake_outlined,
    searchHint: 'Search loans by name or phone',
    emptyMessage: 'No loans yet. Tap Add Loan to create one.',
    fabLabel: 'Add Loan',
    tileTitle: (r) => sOf(r['name'], 'Loan'),
    tileSubtitle: (r) =>
        '${sOf(r['direction']) == 'taken' ? 'Loan Taken' : 'Loan Given'} • Principal ${money(dOf(r['principal']))} • ${titleCase(sOf(r['status'], 'active'))}${sOf(r['dueDate']).isEmpty ? '' : ' • Due ${dateFmt(r['dueDate'])}'}',
    tileTrailing: (r) => money(dOf(r['balance'])),
    tileTrailingSub: (r) => 'Balance',
    formBuilder: (existing) => LoanForm(existing: existing),
    onTap: (r, reload) async {
      await push(context, LoanDetailScreen(loan: r));
      reload();
    },
  );
}

class LoanForm extends StatefulWidget {
  const LoanForm({super.key, this.existing});
  final J? existing;
  @override
  State<LoanForm> createState() => _LoanFormState();
}

class _LoanFormState extends State<LoanForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _principal = TextEditingController();
  final _profitRate = TextEditingController();
  final _collateral = TextEditingController();
  final _note = TextEditingController();
  String _direction = 'given';
  DateTime? _dueDate;
  J? _party;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = sOf(e['name']);
      _phone.text = sOf(e['phone']);
      _principal.text = dOf(e['principal']).toStringAsFixed(0);
      _profitRate.text = dOf(e['profitRatePercent']) == 0
          ? ''
          : dOf(e['profitRatePercent']).toString();
      _collateral.text = sOf(e['collateral']);
      _note.text = sOf(e['note']);
      _direction = sOf(e['direction'], 'given');
      _dueDate = DateTime.tryParse(sOf(e['dueDate']));
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final payload = {
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'direction': _direction,
      'principal': double.tryParse(_principal.text.trim()) ?? 0,
      'profitRatePercent': double.tryParse(_profitRate.text.trim()) ?? 0,
      'collateral': _collateral.text.trim(),
      if (_dueDate != null) 'dueDate': isoDate(_dueDate!),
      if (_party != null) 'partyId': idOf(_party!),
      'note': _note.text.trim(),
    };
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      if (widget.existing != null) {
        await state.api.patch('/loans/${idOf(widget.existing!)}', payload);
      } else {
        await state.api.post('/loans', payload);
      }
    }, success: 'Loan saved');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: widget.existing != null ? 'Edit Loan' : 'Add Loan',
    formKey: _formKey,
    saving: _saving,
    onSave: _save,
    children: [
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(
            value: 'given',
            label: Text('Loan Given'),
            icon: Icon(Icons.north_east),
          ),
          ButtonSegment(
            value: 'taken',
            label: Text('Loan Taken'),
            icon: Icon(Icons.south_west),
          ),
        ],
        selected: {_direction},
        onSelectionChanged: (s) => setState(() => _direction = s.first),
      ),
      const SizedBox(height: 16),
      akField(_name, 'Name', required: true, icon: Icons.person_outline),
      akField(
        _phone,
        'Phone',
        icon: Icons.phone_outlined,
        keyboard: TextInputType.phone,
      ),
      OutlinedButton.icon(
        onPressed: () async {
          final p = await chooseParty(
            context,
            title: 'Link a Party (Optional)',
          );
          if (p != null) {
            setState(() {
              _party = p;
              if (_name.text.isEmpty) _name.text = sOf(p['name']);
              if (_phone.text.isEmpty) _phone.text = sOf(p['phone']);
            });
          }
        },
        icon: const Icon(Icons.link),
        label: Text(
          _party == null
              ? 'Link Party (Optional)'
              : 'Linked: ${sOf(_party!['name'])}',
        ),
      ),
      const SizedBox(height: 14),
      numField(_principal, 'Principal Amount', required: true),
      numField(_profitRate, 'Profit Rate % (Optional)'),
      DateField(
        label: 'Due Date',
        value: _dueDate,
        onChanged: (d) => setState(() => _dueDate = d),
      ),
      akField(_collateral, 'Collateral / Guarantee (Optional)'),
      akField(_note, 'Note (Optional)', maxLines: 2),
    ],
  );
}

class LoanDetailScreen extends StatefulWidget {
  const LoanDetailScreen({super.key, required this.loan});
  final J loan;
  @override
  State<LoanDetailScreen> createState() => _LoanDetailScreenState();
}

class _LoanDetailScreenState extends State<LoanDetailScreen> {
  late Future<List<J>> _future;
  void _reload() => setState(() => _future = _load());
  Future<List<J>> _load() async =>
      asList(await state.api.get('/loans/${idOf(widget.loan)}/entries'));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _addEntry() async {
    final amount = TextEditingController();
    final note = TextEditingController();
    var type = 'return';
    String? accountId;
    final accounts = await accountOptions();
    if (!mounted) return;
    const types = ['disbursement', 'return', 'profit', 'interest'];
    final done = await showModalBottomSheet<bool>(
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
                    'Add Loan Entry',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  ChipTabs(
                    labels: const [
                      'Disbursement',
                      'Return',
                      'Profit',
                      'Interest',
                    ],
                    index: types.indexOf(type),
                    onChanged: (i) => setSheet(() => type = types[i]),
                  ),
                  const SizedBox(height: 14),
                  numField(amount, 'Amount', required: true),
                  if (accounts.isNotEmpty)
                    DropField<String>(
                      label: 'Account',
                      value: accountId,
                      hint: 'Default Cash account',
                      items: dropItems(accounts),
                      onChanged: (v) => setSheet(() => accountId = v),
                    ),
                  akField(note, 'Note (Optional)'),
                  FilledButton.icon(
                    onPressed: () async {
                      final amt = double.tryParse(amount.text.trim()) ?? 0;
                      if (amt <= 0) {
                        snack(ctx, 'Enter a valid amount', error: true);
                        return;
                      }
                      final ok = await runAction(ctx, () async {
                        await state.api
                            .post('/loans/${idOf(widget.loan)}/entries', {
                              'type': type,
                              'amount': amt,
                              if (accountId != null) 'accountId': accountId,
                              'note': note.text.trim(),
                            });
                      }, success: 'Entry saved');
                      if (ok && ctx.mounted) Navigator.pop(ctx, true);
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('Save Entry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (done == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final loan = widget.loan;
    return AkScaffold(
      title: sOf(loan['name'], 'Loan'),
      actions: [
        IconButton(
          icon: const Icon(Icons.edit_outlined),
          onPressed: () async {
            final r = await push<bool>(context, LoanForm(existing: loan));
            if (r == true && context.mounted) Navigator.pop(context, true);
          },
        ),
      ],
      fab: FloatingActionButton.extended(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Entry'),
        onPressed: _addEntry,
      ),
      body: AsyncView<List<J>>(
        future: _future,
        onRetry: _reload,
        builder: (rows) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SummaryRow(
                      'Direction',
                      sOf(loan['direction']) == 'taken'
                          ? 'Loan Taken'
                          : 'Loan Given',
                    ),
                    SummaryRow('Principal', money(dOf(loan['principal']))),
                    SummaryRow(
                      'Total Returned',
                      money(dOf(loan['totalReturned'])),
                      color: green,
                    ),
                    SummaryRow(
                      'Profit / Interest',
                      money(dOf(loan['totalProfit'])),
                      color: purple,
                    ),
                    SummaryRow(
                      'Status',
                      titleCase(sOf(loan['status'], 'active')),
                    ),
                    const Divider(),
                    SummaryRow(
                      'Balance',
                      money(dOf(loan['balance'])),
                      bold: true,
                    ),
                  ],
                ),
              ),
            ),
            const SectionTitle('Entries'),
            if (rows.isEmpty)
              const SizedBox(
                height: 200,
                child: EmptyView(message: 'No entries yet.'),
              ),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RowCard(
                  title: titleCase(sOf(r['type'])),
                  subtitle:
                      '${dateFmt(r['date'])}${sOf(r['note']).isEmpty ? '' : ' • ${sOf(r['note'])}'}',
                  trailing: money(dOf(r['amount'])),
                  leading: IconBadge(
                    icon: Icons.handshake_outlined,
                    color: colorFor(sOf(r['type'])),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
