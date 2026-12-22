'use strict';
/* Phase 1 modules for the AK Traders (Nodex Pro-like) rebuild.
   Registered on the tenant router from app.js; every model is business-scoped.
   No subscription/package/referral features anywhere (by design). */
const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const M = require('./models');
const {
  ApiError, badRequest, notFound, h, round2, round3, pick,
  listResponse, escapeRegex, dateRange, weightLabel,
} = require('./helpers');

const PERMISSIONS = [
  'sales:read', 'sales:write', 'purchases:read', 'purchases:write',
  'products:read', 'products:write', 'parties:read', 'parties:write',
  'stock:read', 'stock:write', 'accounts:read', 'accounts:write',
  'income:read', 'income:write', 'expense:read', 'expense:write',
  'due:read', 'due:write', 'production:read', 'production:write',
  'loan:read', 'loan:write', 'invest:read', 'invest:write',
  'assets:read', 'assets:write', 'staff:read', 'staff:write',
  'hrm:read', 'hrm:write', 'reports:read', 'online_shop:read', 'online_shop:write',
  'settings:read', 'settings:write', 'dashboard:read',
];

/* ---------- account ledger helpers (also used by app.js flows) ---------- */

async function ensureDefaultAccount(businessId) {
  let account = await M.Account.findOne({ businessId, isDefault: true })
    || await M.Account.findOne({ businessId, type: 'cash' });
  if (!account) {
    account = await M.Account.create({
      businessId, name: 'Cash', type: 'cash', isDefault: true, openingBalance: 0,
    });
  }
  return account;
}

async function accountBalance(businessId, account) {
  const rows = await M.AccountTransaction.aggregate([
    { $match: { businessId: account.businessId || businessId, accountId: account._id } },
    { $group: { _id: '$direction', total: { $sum: '$amount' } } },
  ]);
  let balance = account.openingBalance || 0;
  for (const r of rows) balance += r._id === 'in' ? r.total : -r.total;
  return round2(balance);
}

/** Record a money movement; defaults to the business Cash account. */
async function recordAccountTxn(req, {
  accountId, direction, amount, type = 'manual', category = '', reference = '',
  note = '', refId = null, partyId = null, transferId = null, date,
}) {
  if (!(Number(amount) > 0)) return null;
  const businessId = req.businessId;
  let account = null;
  if (accountId) {
    account = await M.Account.findOne({ _id: accountId, businessId });
    if (!account) throw notFound('Account not found');
  } else {
    account = await ensureDefaultAccount(businessId);
  }
  return M.AccountTransaction.create({
    businessId, accountId: account._id, direction, amount: round2(amount),
    type, category, reference, note, refId, partyId, transferId,
    entryBy: req.userId || null, date: date || undefined,
  });
}

function registerPhase1(t, ctx) {
  const {
    adminManager, anyRole, requirePermission, isId, adjustStock, stockAt,
    totalStockMap, lowStockList, defaultStore, resolveLocation, loadProducts,
    createSale, duesSummary, customerLedger, supplierLedger, periodData, publicUser,
  } = ctx;
  const perm = (name) => requirePermission(name);

  /* ---------- generic tenant CRUD ---------- */
  function clean(body, fields) {
    const out = pick(body, fields);
    for (const [k, v] of Object.entries(out)) {
      if (v === '' && /Id$/.test(k)) out[k] = null;
      if (v !== null && v !== undefined && /Id$/.test(k) && !Array.isArray(v) && !isId(v)) {
        throw badRequest(`${k} must be a valid id`);
      }
    }
    return out;
  }
  function crud(pathName, Model, fields, opts = {}) {
    const read = opts.read || adminManager;
    const write = opts.write || adminManager;
    const searchFields = opts.searchFields || ['name'];
    t.get(pathName, read, h(async (req, res) => {
      const filter = { businessId: req.businessId };
      const search = req.query.search || req.query.q;
      if (search) {
        const rx = new RegExp(escapeRegex(search), 'i');
        filter.$or = searchFields.map((f) => ({ [f]: rx }));
      }
      for (const f of opts.filters || []) {
        if (req.query[f] !== undefined) filter[f] = req.query[f];
      }
      const range = dateRange(req);
      if (range && opts.dateField !== null) filter[opts.dateField || 'date'] = range;
      if (opts.listFilter) Object.assign(filter, await opts.listFilter(req));
      if (opts.mapDoc) {
        const docs = await Model.find(filter).sort({ createdAt: -1 });
        const data = await Promise.all(docs.map((d) => opts.mapDoc(req, d)));
        return res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
      }
      return listResponse(req, res, Model, filter, opts.sort || { createdAt: -1 });
    }));
    t.post(pathName, write, h(async (req, res) => {
      const data = clean(req.body, fields);
      for (const f of opts.required || []) {
        if (data[f] === undefined || data[f] === null || data[f] === '') throw badRequest(`${f} is required`);
      }
      if (opts.beforeSave) await opts.beforeSave(req, data);
      const doc = await Model.create({ ...data, businessId: req.businessId });
      if (opts.afterCreate) await opts.afterCreate(req, doc);
      res.status(201).json({ data: opts.mapDoc ? await opts.mapDoc(req, doc) : doc });
    }));
    t.get(`${pathName}/:id`, read, h(async (req, res) => {
      if (!isId(req.params.id)) throw notFound();
      const doc = await Model.findOne({ _id: req.params.id, businessId: req.businessId });
      if (!doc) throw notFound();
      res.json({ data: opts.mapDoc ? await opts.mapDoc(req, doc) : doc });
    }));
    t.patch(`${pathName}/:id`, write, h(async (req, res) => {
      if (!isId(req.params.id)) throw notFound();
      const data = clean(req.body, fields);
      if (opts.beforeSave) await opts.beforeSave(req, data, req.params.id);
      const doc = await Model.findOneAndUpdate(
        { _id: req.params.id, businessId: req.businessId }, data,
        { returnDocument: 'after', runValidators: true },
      );
      if (!doc) throw notFound();
      if (opts.afterUpdate) await opts.afterUpdate(req, doc);
      res.json({ data: opts.mapDoc ? await opts.mapDoc(req, doc) : doc });
    }));
    t.delete(`${pathName}/:id`, write, h(async (req, res) => {
      if (!isId(req.params.id)) throw notFound();
      const doc = await Model.findOneAndDelete({ _id: req.params.id, businessId: req.businessId });
      if (!doc) throw notFound();
      if (opts.afterDelete) await opts.afterDelete(req, doc);
      res.json({ data: { id: String(doc._id), deleted: true } });
    }));
  }
  async function getDoc(req, Model, label) {
    if (!isId(req.params.id)) throw notFound(`${label} not found`);
    const doc = await Model.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!doc) throw notFound(`${label} not found`);
    return doc;
  }
  const sum = (rows, f = (r) => r.total || 0) => round2(rows.reduce((a, r) => a + f(r), 0));

  /* ---------- tax rates / groups ---------- */
  crud('/tax-rates', M.TaxRate, ['name', 'ratePercent', 'rateBps', 'isActive'], {
    required: ['name'], read: anyRole,
    beforeSave: (_req, data) => {
      if (data.ratePercent !== undefined) data.rateBps = Math.round(Number(data.ratePercent) * 100);
      else if (data.rateBps !== undefined) data.ratePercent = Number(data.rateBps) / 100;
    },
  });
  crud('/tax-groups', M.TaxGroup, ['name', 'taxRateIds', 'isActive'], {
    required: ['name'], read: anyRole,
    beforeSave: async (req, data) => {
      if (Array.isArray(data.taxRateIds) && data.taxRateIds.length) {
        const rates = await M.TaxRate.find({ _id: { $in: data.taxRateIds }, businessId: req.businessId });
        data.totalRatePercent = round2(rates.reduce((a, r) => a + (r.ratePercent || 0), 0));
      }
    },
  });

  /* ---------- parties (unified) ---------- */
  const partyFields = ['name', 'type', 'phone', 'email', 'address', 'companyName', 'city', 'nid',
    'imageUrl', 'openingBalance', 'advanceBalance', 'creditLimit', 'assignedStaffId',
    'artisanChargeType', 'chargeRate', 'note', 'isActive'];
  async function partyLedger(req, party) {
    const [sales, purchases, payments, returns] = await Promise.all([
      M.Sale.find({ businessId: req.businessId, partyId: party._id }).sort({ date: 1 }),
      M.Purchase.find({ businessId: req.businessId, partyId: party._id }).sort({ date: 1 }),
      M.PartyPayment.find({ businessId: req.businessId, partyType: 'party', partyId: party._id }).sort({ date: 1 }),
      M.ReturnDoc.find({ businessId: req.businessId, partyId: party._id }).sort({ date: 1 }),
    ]);
    const raw = [];
    if (party.openingBalance) raw.push({ date: party.createdAt, seq: 0, type: 'opening', description: 'Opening balance', debit: round2(party.openingBalance), credit: 0, refId: null });
    if (party.advanceBalance) raw.push({ date: party.createdAt, seq: 0, type: 'advance', description: 'Advance balance', debit: 0, credit: round2(party.advanceBalance), refId: null });
    for (const s of sales) {
      raw.push({ date: s.date, seq: 1, type: 'sale', description: `Sale ${s.invoiceNo}`, debit: s.total, credit: 0, refId: String(s._id) });
      if (s.paid > 0) raw.push({ date: s.date, seq: 2, type: 'payment', description: `Paid at sale ${s.invoiceNo}`, debit: 0, credit: Math.min(s.paid, s.total), refId: String(s._id) });
    }
    for (const p of purchases) {
      raw.push({ date: p.date, seq: 1, type: 'purchase', description: `Purchase ${p.invoiceNo || ''}`.trim(), debit: 0, credit: p.total, refId: String(p._id) });
      if (p.paid > 0) raw.push({ date: p.date, seq: 2, type: 'payment', description: 'Paid at purchase', debit: Math.min(p.paid, p.total), credit: 0, refId: String(p._id) });
    }
    for (const p of payments) {
      // Money received from party = credit; money paid out (supplier/worker) = debit.
      const received = ['customer', 'wholesaler', 'dealer'].includes(party.type);
      raw.push({
        date: p.date, seq: 3, type: p.kind || 'payment',
        description: p.note || `${p.kind || 'Payment'} (${p.method})`,
        debit: received ? 0 : p.amount, credit: received ? p.amount : 0, refId: String(p._id),
      });
    }
    for (const r of returns) {
      raw.push({
        date: r.date, seq: 4, type: 'return', description: `${r.kind} return`,
        debit: r.kind === 'purchase' ? r.total : 0, credit: r.kind === 'sale' ? r.total : 0,
        refId: String(r._id),
      });
    }
    raw.sort((a, b) => new Date(a.date) - new Date(b.date) || a.seq - b.seq);
    let balance = 0; // + party owes us, - we owe party
    const entries = raw.map(({ seq, ...e }) => {
      balance = round2(balance + e.debit - e.credit);
      return { ...e, balance };
    });
    return { balance, entries };
  }
  // Ledger/payment routes first so /parties/:id CRUD does not shadow them (different shapes, but explicit).
  t.get('/parties/:id/ledger', perm('parties:read'), h(async (req, res) => {
    const party = await getDoc(req, M.Party, 'Party');
    res.json({ data: { party, ...(await partyLedger(req, party)) } });
  }));
  t.post('/parties/:id/payments', perm('parties:write'), h(async (req, res) => {
    const party = await getDoc(req, M.Party, 'Party');
    const { amount, method, note } = req.body || {};
    if (!(Number(amount) > 0)) throw badRequest('A positive amount is required');
    const payment = await M.PartyPayment.create({
      businessId: req.businessId, partyType: 'party', partyId: party._id,
      amount: round2(amount), method: method || 'cash', note: note || '',
      accountId: req.body.accountId && isId(req.body.accountId) ? req.body.accountId : null,
      reference: req.body.reference || '', entryBy: req.userId,
      kind: req.body.kind || 'payment', date: req.body.date || undefined,
    });
    const received = ['customer', 'wholesaler', 'dealer'].includes(party.type);
    await recordAccountTxn(req, {
      accountId: payment.accountId, direction: received ? 'in' : 'out', amount: payment.amount,
      type: received ? 'due_collection' : 'party_payment', refId: payment._id, partyId: party._id,
      reference: payment.reference, note: note || `Payment ${received ? 'from' : 'to'} ${party.name}`,
    });
    const { balance } = await partyLedger(req, party);
    res.status(201).json({ data: { payment, balance } });
  }));
  crud('/parties', M.Party, partyFields, {
    required: ['name'], read: perm('parties:read'), write: perm('parties:write'),
    searchFields: ['name', 'phone', 'email', 'companyName'], filters: ['type'], dateField: null,
    beforeSave: (_req, data) => {
      if (data.type !== undefined && !M.PARTY_TYPES.includes(data.type)) {
        throw badRequest(`type must be one of ${M.PARTY_TYPES.join('|')}`);
      }
    },
  });

  /* ---------- due list / collection ---------- */
  t.get('/due-list', perm('due:read'), h(async (req, res) => {
    const dues = await duesSummary(req.businessId);
    const parties = await M.Party.find({ businessId: req.businessId });
    const partyRows = [];
    for (const party of parties) {
      const { balance } = await partyLedger(req, party);
      if (Math.abs(balance) > 0.005) partyRows.push({ party, balance });
    }
    partyRows.sort((a, b) => Math.abs(b.balance) - Math.abs(a.balance));
    res.json({
      data: {
        ...dues,
        parties: partyRows,
        totals: {
          ...dues.totals,
          partyReceivable: round2(partyRows.filter((r) => r.balance > 0).reduce((a, r) => a + r.balance, 0)),
          partyPayable: round2(partyRows.filter((r) => r.balance < 0).reduce((a, r) => a - r.balance, 0)),
        },
      },
    });
  }));
  t.get('/due-collection', perm('due:read'), h(async (req, res) => {
    const filter = { businessId: req.businessId };
    const range = dateRange(req);
    if (range) filter.date = range;
    if (req.query.partyType) filter.partyType = req.query.partyType;
    await listResponse(req, res, M.PartyPayment, filter, { date: -1 });
  }));
  t.post('/due-collection', perm('due:write'), h(async (req, res) => {
    const { partyType, partyId, amount } = req.body || {};
    if (!['customer', 'supplier', 'party'].includes(partyType) || !isId(partyId)) {
      throw badRequest('partyType (customer|supplier|party) and partyId are required');
    }
    if (!(Number(amount) > 0)) throw badRequest('A positive amount is required');
    const Model = { customer: M.Customer, supplier: M.Supplier, party: M.Party }[partyType];
    const party = await Model.findOne({ _id: partyId, businessId: req.businessId });
    if (!party) throw notFound('Party not found');
    const payment = await M.PartyPayment.create({
      businessId: req.businessId, partyType, partyId: party._id, amount: round2(amount),
      method: req.body.method || 'cash', note: req.body.note || '',
      accountId: req.body.accountId && isId(req.body.accountId) ? req.body.accountId : null,
      reference: req.body.reference || '', entryBy: req.userId,
      kind: req.body.kind || 'collection', date: req.body.date || undefined,
    });
    const received = partyType === 'customer'
      || (partyType === 'party' && ['customer', 'wholesaler', 'dealer'].includes(party.type));
    await recordAccountTxn(req, {
      accountId: payment.accountId, direction: received ? 'in' : 'out', amount: payment.amount,
      type: received ? 'due_collection' : 'supplier_payment', refId: payment._id,
      partyId: party._id, reference: payment.reference,
      note: req.body.note || `Due ${received ? 'collection from' : 'payment to'} ${party.name}`,
    });
    let balance;
    if (partyType === 'customer') ({ balance } = await customerLedger(req.businessId, party));
    else if (partyType === 'supplier') ({ balance } = await supplierLedger(req.businessId, party));
    else ({ balance } = await partyLedger(req, party));
    res.status(201).json({ data: { payment, balance } });
  }));

  /* ---------- accounts + balance transfer + transactions ledger ---------- */
  const accountView = async (_req, account) => ({
    ...account.toJSON(), balance: await accountBalance(account.businessId, account),
  });
  t.post('/accounts/transfer', perm('accounts:write'), h(async (req, res) => {
    const { fromAccountId, toAccountId, amount } = req.body || {};
    if (!isId(fromAccountId) || !isId(toAccountId)) throw badRequest('fromAccountId and toAccountId are required');
    if (String(fromAccountId) === String(toAccountId)) throw badRequest('Source and destination accounts are the same');
    if (!(Number(amount) > 0)) throw badRequest('A positive amount is required');
    const [from, to] = await Promise.all([
      M.Account.findOne({ _id: fromAccountId, businessId: req.businessId }),
      M.Account.findOne({ _id: toAccountId, businessId: req.businessId }),
    ]);
    if (!from || !to) throw notFound('Account not found');
    const transferId = crypto.randomUUID ? new (require('mongoose').Types.ObjectId)() : null;
    const note = req.body.note || `Transfer ${from.name} -> ${to.name}`;
    const out = await recordAccountTxn(req, {
      accountId: from._id, direction: 'out', amount, type: 'transfer_out',
      transferId, reference: req.body.reference || '', note, date: req.body.date,
    });
    const into = await recordAccountTxn(req, {
      accountId: to._id, direction: 'in', amount, type: 'transfer_in',
      transferId, reference: req.body.reference || '', note, date: req.body.date,
    });
    res.status(201).json({
      data: {
        transferId: String(transferId), amount: round2(amount),
        from: await accountView(req, from), to: await accountView(req, to),
        transactions: [out, into],
      },
    });
  }));
  crud('/accounts', M.Account,
    ['name', 'type', 'accountNumber', 'bankName', 'openingBalance', 'isDefault', 'isActive', 'note'], {
      required: ['name'], read: perm('accounts:read'), write: perm('accounts:write'),
      filters: ['type'], dateField: null, mapDoc: accountView,
      beforeSave: (_req, data) => {
        if (data.type !== undefined && !['cash', 'bank', 'mobile_money', 'card', 'other'].includes(data.type)) {
          throw badRequest('type must be cash|bank|mobile_money|card|other');
        }
      },
      afterCreate: async (req, doc) => {
        if (doc.isDefault) {
          await M.Account.updateMany({ businessId: req.businessId, _id: { $ne: doc._id } }, { isDefault: false });
        }
      },
    });
  t.get('/accounts/:id/transactions', perm('accounts:read'), h(async (req, res) => {
    const account = await getDoc(req, M.Account, 'Account');
    const filter = { businessId: req.businessId, accountId: account._id };
    const range = dateRange(req);
    if (range) filter.date = range;
    await listResponse(req, res, M.AccountTransaction, filter, { date: -1 });
  }));
  // Transactions ledger with tabs: ?tab=all|sale|purchase|income|expense|due|transfer|loan|invest|payroll|manual
  t.get('/transactions', perm('accounts:read'), h(async (req, res) => {
    const tabMap = {
      sale: ['sale'], purchase: ['purchase'], income: ['income'], expense: ['expense'],
      due: ['due_collection', 'supplier_payment', 'party_payment'],
      transfer: ['transfer_in', 'transfer_out'], loan: ['loan'], invest: ['invest'],
      payroll: ['payroll'], production: ['production'], manual: ['manual'],
    };
    const filter = { businessId: req.businessId };
    const tab = req.query.tab || req.query.type;
    if (tab && tab !== 'all') filter.type = { $in: tabMap[tab] || [tab] };
    if (req.query.accountId && isId(req.query.accountId)) filter.accountId = req.query.accountId;
    if (req.query.direction) filter.direction = req.query.direction;
    const range = dateRange(req);
    if (range) filter.date = range;
    const rows = await M.AccountTransaction.find(filter).sort({ date: -1 });
    const totals = {
      totalIn: sum(rows.filter((r) => r.direction === 'in'), (r) => r.amount),
      totalOut: sum(rows.filter((r) => r.direction === 'out'), (r) => r.amount),
    };
    totals.net = round2(totals.totalIn - totals.totalOut);
    const page = Math.max(1, parseInt(req.query.page, 10) || 1);
    const limit = Math.min(500, Math.max(1, parseInt(req.query.limit, 10) || 100));
    res.json({
      data: rows.slice((page - 1) * limit, page * limit),
      total: rows.length, page, limit, totals, tabs: ['all', ...Object.keys(tabMap)],
    });
  }));
  t.post('/transactions', perm('accounts:write'), h(async (req, res) => {
    const { accountId, direction, amount } = req.body || {};
    if (!['in', 'out'].includes(direction) || !(Number(amount) > 0)) {
      throw badRequest('direction (in|out) and a positive amount are required');
    }
    const txn = await recordAccountTxn(req, {
      accountId: accountId && isId(accountId) ? accountId : null, direction, amount,
      type: req.body.type || 'manual', category: req.body.category || '',
      reference: req.body.reference || '', note: req.body.note || '', date: req.body.date,
    });
    res.status(201).json({ data: txn });
  }));

  /* ---------- income / expense categories ---------- */
  crud('/income-categories', M.IncomeCategory, ['name', 'description'], { required: ['name'], read: anyRole, dateField: null });
  crud('/expense-categories', M.ExpenseCategory, ['name', 'description'], { required: ['name'], read: anyRole, dateField: null });
  crud('/income', M.Income,
    ['title', 'category', 'categoryId', 'amount', 'date', 'method', 'note', 'purpose', 'accountId', 'reference'], {
      required: ['title', 'amount'], read: perm('income:read'), write: perm('income:write'),
      searchFields: ['title', 'category'],
      beforeSave: (req, data) => { data.entryBy = req.userId; },
      afterCreate: async (req, doc) => {
        await recordAccountTxn(req, {
          accountId: doc.accountId, direction: 'in', amount: doc.amount, type: 'income',
          category: doc.category, reference: doc.reference, refId: doc._id, note: doc.title, date: doc.date,
        });
      },
    });

  /* ---------- quotations + draft/offline sales ---------- */
  async function priceItems(req, items, priceType = 'sale') {
    const byId = await loadProducts(req, items);
    const lines = items.map((item) => {
      const product = byId.get(String(item.productId));
      const qty = round3(item.qty);
      const prices = { sale: product.salePrice, dealer: product.dealerPrice || product.salePrice,
        wholesale: product.wholesalePrice || product.salePrice };
      const rate = item.rate !== undefined ? Number(item.rate) : (prices[priceType] || product.salePrice);
      const discount = round2((item.discount || 0) + (qty * rate * (Number(item.discountPercent) || 0)) / 100);
      return {
        productId: product._id, name: product.name, qty,
        unitType: product.sellByWeight ? 'kg' : product.unitType,
        sellByWeight: product.sellByWeight, rate, costPrice: product.costPrice,
        discount, discountPercent: Number(item.discountPercent) || 0,
        amount: round2(qty * rate - discount),
      };
    });
    return lines;
  }
  t.post('/quotations/:id/convert', perm('sales:write'), h(async (req, res) => {
    const quotation = await getDoc(req, M.Quotation, 'Quotation');
    if (quotation.status === 'converted') throw badRequest('Quotation already converted');
    const { sale } = await createSale(req, {
      storeId: req.body.storeId || (quotation.storeId ? String(quotation.storeId) : undefined),
      customerId: quotation.customerId ? String(quotation.customerId) : undefined,
      partyId: quotation.partyId ? String(quotation.partyId) : undefined,
      walkInName: quotation.walkInName, walkInPhone: quotation.walkInPhone,
      items: quotation.items.map((i) => ({ productId: String(i.productId), qty: i.qty, rate: i.rate, discount: i.discount })),
      discount: round2((quotation.discount || 0)
        - quotation.items.reduce((a, i) => a + (i.discount || 0), 0)),
      extraCharges: quotation.extraCharges, payments: req.body.payments,
      assignedStaffId: quotation.assignedStaffId ? String(quotation.assignedStaffId) : undefined,
      note: `Converted from quotation ${quotation.quotationNo || quotation._id}`,
    });
    quotation.status = 'converted';
    quotation.saleId = sale._id;
    await quotation.save();
    res.status(201).json({ data: { quotation, sale } });
  }));
  crud('/quotations', M.Quotation,
    ['customerId', 'partyId', 'walkInName', 'walkInPhone', 'storeId', 'status', 'validUntil', 'note', 'assignedStaffId'], {
      read: perm('sales:read'), write: perm('sales:write'), searchFields: ['quotationNo', 'walkInName'],
      filters: ['status'],
      beforeSave: async (req, data, id) => {
        data.entryBy = req.userId;
        const items = (req.body || {}).items;
        if (items !== undefined) {
          data.items = await priceItems(req, items, req.body.priceType);
          data.subtotal = round2(data.items.reduce((a, i) => a + i.qty * i.rate, 0));
          const itemDisc = data.items.reduce((a, i) => a + i.discount, 0);
          data.discountPercent = Number(req.body.discountPercent) || 0;
          data.discount = round2(itemDisc + (Number(req.body.discount) || 0)
            + ((data.subtotal - itemDisc) * data.discountPercent) / 100);
          data.extraCharges = Array.isArray(req.body.extraCharges) ? req.body.extraCharges : [];
          data.extraChargesTotal = round2(data.extraCharges.reduce((a, c) => a + (Number(c.amount) || 0), 0));
          data.tax = round2(((data.subtotal - data.discount)
            * (Number(req.body.taxRateBps) || 0)) / 10000);
          data.total = round2(data.subtotal - data.discount + data.extraChargesTotal + data.tax);
        }
        if (!id) {
          const bizDoc = await M.Business.findByIdAndUpdate(
            req.businessId, { $inc: { quotationSeq: 1 } }, { returnDocument: 'after' },
          );
          data.quotationNo = `${(bizDoc && bizDoc.quotationPrefix) || 'QT'}-${String(bizDoc ? bizDoc.quotationSeq : 1).padStart(4, '0')}`;
        }
      },
    });
  t.post('/sales/drafts/:id/finalize', anyRole, h(async (req, res) => {
    const draft = await getDoc(req, M.SaleDraft, 'Draft');
    const payload = { ...(draft.payload || {}), ...(req.body || {}) };
    if (!payload.items || !payload.items.length) payload.items = draft.items;
    if (!payload.offlineId && draft.offlineId) payload.offlineId = draft.offlineId;
    const { sale, replay } = await createSale(req, payload);
    await M.SaleDraft.findByIdAndDelete(draft._id);
    res.status(replay ? 200 : 201).json({ data: sale });
  }));
  crud('/sales/drafts', M.SaleDraft,
    ['name', 'payload', 'customerId', 'partyId', 'storeId', 'items', 'total', 'offlineId'], {
      read: anyRole, write: anyRole, searchFields: ['name'],
      beforeSave: (req, data) => { data.entryBy = req.userId; },
    });

  /* ---------- stock: adjustments / transfers / damage / product ledger ---------- */
  async function resolveLoc(req, body) {
    let locationType = body.locationType;
    let locationId = body.locationId;
    if (body.warehouseId) { locationType = 'warehouse'; locationId = body.warehouseId; }
    if (body.storeId) { locationType = 'store'; locationId = body.storeId; }
    if (!locationId) {
      const store = await defaultStore(req.businessId);
      if (!store) throw badRequest('locationId/storeId/warehouseId is required (no default store)');
      locationType = 'store'; locationId = String(store._id);
    }
    await resolveLocation(req, locationType, locationId);
    return { locationType, locationId };
  }
  t.post('/stock/adjustments', perm('stock:write'), h(async (req, res) => {
    const body = req.body || {};
    if (!isId(body.productId)) throw badRequest('productId is required');
    const product = await M.Product.findOne({ _id: body.productId, businessId: req.businessId });
    if (!product) throw notFound('Product not found');
    let delta = body.quantityDelta !== undefined ? Number(body.quantityDelta) : Number(body.quantity);
    if (body.direction === 'out') delta = -Math.abs(delta);
    if (body.direction === 'in') delta = Math.abs(delta);
    if (!delta || Number.isNaN(delta)) throw badRequest('quantity (with direction in|out) or quantityDelta is required');
    const { locationType, locationId } = await resolveLoc(req, body);
    const level = await adjustStock({
      businessId: req.businessId, productId: product._id, locationType, locationId,
      delta, type: 'adjustment', reason: body.reason || body.note || '',
    });
    const doc = await M.StockAdjustment.create({
      businessId: req.businessId, productId: product._id, productName: product.name,
      locationType, locationId, direction: delta >= 0 ? 'in' : 'out',
      quantity: Math.abs(delta), quantityDelta: delta,
      reason: body.reason || '', note: body.note || '', entryBy: req.userId, date: body.date || undefined,
    });
    res.status(201).json({ data: { adjustment: doc, quantity: level.quantity, locationType, locationId } });
  }));
  t.get('/stock/adjustments', perm('stock:read'), h(async (req, res) => {
    const filter = { businessId: req.businessId };
    if (req.query.productId && isId(req.query.productId)) filter.productId = req.query.productId;
    const range = dateRange(req); if (range) filter.date = range;
    await listResponse(req, res, M.StockAdjustment, filter, { date: -1 });
  }));
  t.post('/stock/transfers', perm('stock:write'), h(async (req, res) => {
    const body = req.body || {};
    const { productId, fromType, fromId, toType, toId, qty } = body;
    if (!isId(productId) || !(Number(qty) > 0)) throw badRequest('productId and a positive qty are required');
    if (fromType === toType && String(fromId) === String(toId)) throw badRequest('Source and destination are the same');
    const product = await M.Product.findOne({ _id: productId, businessId: req.businessId });
    if (!product) throw notFound('Product not found');
    await resolveLocation(req, fromType, fromId);
    await resolveLocation(req, toType, toId);
    const available = await stockAt(req.businessId, productId, fromType, fromId);
    if (product.trackStock && available < Number(qty)) {
      throw new ApiError(400, 'INSUFFICIENT_STOCK', `Only ${available} available at source`);
    }
    await adjustStock({ businessId: req.businessId, productId, locationType: fromType, locationId: fromId, delta: -Number(qty), type: 'transfer', reason: 'Transfer out' });
    const dest = await adjustStock({ businessId: req.businessId, productId, locationType: toType, locationId: toId, delta: Number(qty), type: 'transfer', reason: 'Transfer in' });
    const doc = await M.StockTransfer.create({
      businessId: req.businessId, productId, productName: product.name, qty: Number(qty),
      fromType, fromId, toType, toId, note: body.note || '', entryBy: req.userId, date: body.date || undefined,
    });
    res.status(201).json({ data: { transfer: doc, quantity: dest.quantity, locationType: toType, locationId: toId } });
  }));
  t.get('/stock/transfers', perm('stock:read'), h(async (req, res) => {
    const filter = { businessId: req.businessId };
    if (req.query.productId && isId(req.query.productId)) filter.productId = req.query.productId;
    const range = dateRange(req); if (range) filter.date = range;
    await listResponse(req, res, M.StockTransfer, filter, { date: -1 });
  }));
  async function applyDamage(req, damage, nextStatus) {
    if (nextStatus === 'approved' && !damage.stockDeducted) {
      const product = await M.Product.findOne({ _id: damage.productId, businessId: req.businessId });
      if (product && product.trackStock && damage.locationId) {
        await adjustStock({
          businessId: req.businessId, productId: damage.productId,
          locationType: damage.locationType, locationId: damage.locationId,
          delta: -damage.qty, type: 'damage', reason: damage.reason || 'Damage', refId: damage._id,
        });
      }
      damage.stockDeducted = true;
      damage.approvedBy = req.userId;
    }
    if (nextStatus !== 'approved' && damage.stockDeducted && damage.locationId) {
      await adjustStock({
        businessId: req.businessId, productId: damage.productId,
        locationType: damage.locationType, locationId: damage.locationId,
        delta: damage.qty, type: 'damage', reason: 'Damage reversed', refId: damage._id,
      });
      damage.stockDeducted = false;
    }
    damage.status = nextStatus;
    await damage.save();
    return damage;
  }
  t.patch('/damage/:id/status', perm('stock:write'), h(async (req, res) => {
    const damage = await getDoc(req, M.Damage, 'Damage');
    const { status } = req.body || {};
    if (!['pending', 'approved', 'rejected'].includes(status)) throw badRequest('status must be pending|approved|rejected');
    res.json({ data: await applyDamage(req, damage, status) });
  }));
  crud('/damage', M.Damage,
    ['productId', 'qty', 'locationType', 'locationId', 'reason', 'note', 'photoUrl', 'value', 'date'], {
      required: ['productId', 'qty'], read: perm('stock:read'), write: perm('stock:write'),
      searchFields: ['productName', 'reason'], filters: ['status'],
      beforeSave: async (req, data, id) => {
        if (!id) {
          const product = await M.Product.findOne({ _id: data.productId, businessId: req.businessId });
          if (!product) throw notFound('Product not found');
          data.productName = product.name;
          if (data.value === undefined) data.value = round2((Number(data.qty) || 0) * (product.costPrice || 0));
          if (!data.locationId) {
            const loc = await resolveLoc(req, req.body || {});
            data.locationType = loc.locationType; data.locationId = loc.locationId;
          }
          data.entryBy = req.userId;
          data.status = ['approved', 'rejected'].includes((req.body || {}).status) ? req.body.status : 'pending';
        }
      },
      afterCreate: async (req, doc) => { if (doc.status === 'approved') await applyDamage(req, doc, 'approved'); },
    });
  t.get('/products/:id/ledger', perm('stock:read'), h(async (req, res) => {
    if (!isId(req.params.id)) throw notFound('Product not found');
    const product = await M.Product.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!product) throw notFound('Product not found');
    const filter = { businessId: req.businessId, productId: product._id };
    const range = dateRange(req); if (range) filter.createdAt = range;
    const movements = await M.StockMovement.find(filter).sort({ createdAt: 1 });
    const totals = await totalStockMap(req.businessId, [product._id]);
    res.json({
      data: {
        product, quantity: totals.get(String(product._id)) || 0,
        totalIn: round3(movements.filter((m) => m.quantityDelta > 0).reduce((a, m) => a + m.quantityDelta, 0)),
        totalOut: round3(-movements.filter((m) => m.quantityDelta < 0).reduce((a, m) => a + m.quantityDelta, 0)),
        entries: movements,
      },
    });
  }));
  t.get('/stock', perm('stock:read'), h(async (req, res) => {
    const filter = { businessId: req.businessId };
    if (req.query.warehouseId && isId(req.query.warehouseId)) { filter.locationType = 'warehouse'; filter.locationId = req.query.warehouseId; }
    if (req.query.storeId && isId(req.query.storeId)) { filter.locationType = 'store'; filter.locationId = req.query.storeId; }
    const levels = await M.StockLevel.find(filter);
    const products = await M.Product.find({ businessId: req.businessId });
    const byId = new Map(products.map((p) => [String(p._id), p]));
    const totals = await totalStockMap(req.businessId);
    const data = products.map((product) => ({
      product, quantity: totals.get(String(product._id)) || 0,
      stockValue: round2(Math.max(0, totals.get(String(product._id)) || 0) * (product.costPrice || 0)),
      lowStock: product.trackStock && (totals.get(String(product._id)) || 0) <= product.lowStockThreshold,
      levels: levels.filter((l) => String(l.productId) === String(product._id))
        .map((l) => ({ locationType: l.locationType, locationId: String(l.locationId), quantity: l.quantity })),
    })).filter((r) => byId.has(String(r.product._id)));
    res.json({
      data, total: data.length, page: 1, limit: data.length || 100,
      totals: { stockValue: round2(data.reduce((a, r) => a + r.stockValue, 0)) },
    });
  }));

  /* ---------- production ---------- */
  async function applyProduction(req, doc) {
    if (doc.status === 'received' && !doc.stockAdded && doc.productId && doc.outputQty > 0) {
      const loc = await resolveLoc(req, {
        storeId: doc.storeId ? String(doc.storeId) : undefined,
        warehouseId: doc.warehouseId ? String(doc.warehouseId) : undefined,
      });
      await adjustStock({
        businessId: req.businessId, productId: doc.productId,
        locationType: loc.locationType, locationId: loc.locationId,
        delta: doc.outputQty, type: 'production', reason: 'Production received', refId: doc._id,
      });
      doc.stockAdded = true;
      await doc.save();
    }
    return doc;
  }
  t.patch('/production/:id/status', perm('production:write'), h(async (req, res) => {
    const doc = await getDoc(req, M.Production, 'Production');
    const { status } = req.body || {};
    if (!['processing', 'received', 'transferred', 'cancelled'].includes(status)) {
      throw badRequest('status must be processing|received|transferred|cancelled');
    }
    doc.status = status;
    await doc.save();
    res.json({ data: await applyProduction(req, doc) });
  }));
  crud('/production', M.Production,
    ['workerId', 'workerName', 'productId', 'outputQty', 'inputItems', 'storeId', 'warehouseId',
      'status', 'charge', 'chargeType', 'note', 'reference', 'date'], {
      read: perm('production:read'), write: perm('production:write'),
      searchFields: ['workerName', 'productName', 'reference'], filters: ['status', 'workerId'],
      beforeSave: async (req, data, id) => {
        if (data.productId) {
          const product = await M.Product.findOne({ _id: data.productId, businessId: req.businessId });
          if (product) data.productName = product.name;
        }
        if (data.workerId && !data.workerName) {
          const worker = await M.Party.findOne({ _id: data.workerId, businessId: req.businessId });
          if (worker) data.workerName = worker.name;
        }
        const inputs = data.inputItems || [];
        data.totalCost = round2(inputs.reduce((a, i) => a + (Number(i.amount) || (Number(i.qty) || 0) * (Number(i.costPrice) || 0)), 0)
          + (Number(data.charge) || 0));
        if (!id) data.entryBy = req.userId;
      },
      afterCreate: async (req, doc) => { await applyProduction(req, doc); },
      afterUpdate: async (req, doc) => { await applyProduction(req, doc); },
    });

  /* ---------- invest / investors ---------- */
  async function refreshInvestor(investor) {
    const entries = await M.InvestEntry.find({ investorId: investor._id });
    investor.totalInvested = sum(entries.filter((e) => e.type === 'invest'), (e) => e.amount);
    investor.totalReturned = sum(entries.filter((e) => e.type === 'return'), (e) => e.amount);
    investor.totalProfit = sum(entries.filter((e) => e.type === 'profit'), (e) => e.amount);
    investor.balance = round2(investor.totalInvested - investor.totalReturned);
    await investor.save();
    return investor;
  }
  t.get('/investors/:id/entries', perm('invest:read'), h(async (req, res) => {
    const investor = await getDoc(req, M.Investor, 'Investor');
    const entries = await M.InvestEntry.find({ businessId: req.businessId, investorId: investor._id }).sort({ date: -1 });
    res.json({ data: entries, total: entries.length, page: 1, limit: entries.length || 100 });
  }));
  t.post('/investors/:id/entries', perm('invest:write'), h(async (req, res) => {
    const investor = await getDoc(req, M.Investor, 'Investor');
    const { type, amount } = req.body || {};
    if (!['invest', 'return', 'profit'].includes(type) || !(Number(amount) > 0)) {
      throw badRequest('type (invest|return|profit) and a positive amount are required');
    }
    const entry = await M.InvestEntry.create({
      businessId: req.businessId, investorId: investor._id, type, amount: round2(amount),
      accountId: req.body.accountId && isId(req.body.accountId) ? req.body.accountId : null,
      method: req.body.method || 'cash', reference: req.body.reference || '',
      note: req.body.note || '', entryBy: req.userId, date: req.body.date || undefined,
    });
    await recordAccountTxn(req, {
      accountId: entry.accountId, direction: type === 'invest' ? 'in' : 'out',
      amount: entry.amount, type: 'invest', refId: entry._id, reference: entry.reference,
      note: entry.note || `Invest ${type} - ${investor.name}`,
    });
    res.status(201).json({ data: { entry, investor: await refreshInvestor(investor) } });
  }));
  crud('/investors', M.Investor,
    ['name', 'phone', 'email', 'address', 'partyId', 'status', 'note', 'date'], {
      required: ['name'], read: perm('invest:read'), write: perm('invest:write'),
      searchFields: ['name', 'phone'], filters: ['status'],
    });
  t.get('/invest', perm('invest:read'), h(async (req, res) => {
    const investors = await M.Investor.find({ businessId: req.businessId });
    res.json({
      data: {
        investors,
        totals: {
          totalInvested: sum(investors, (i) => i.totalInvested),
          totalReturned: sum(investors, (i) => i.totalReturned),
          totalProfit: sum(investors, (i) => i.totalProfit),
          balance: sum(investors, (i) => i.balance),
        },
      },
    });
  }));

  /* ---------- loan ---------- */
  async function refreshLoan(loan) {
    const entries = await M.LoanEntry.find({ loanId: loan._id });
    const disbursed = sum(entries.filter((e) => e.type === 'disbursement'), (e) => e.amount);
    if (disbursed > 0) loan.principal = disbursed;
    loan.totalReturned = sum(entries.filter((e) => e.type === 'return'), (e) => e.amount);
    loan.totalProfit = sum(entries.filter((e) => ['profit', 'interest'].includes(e.type)), (e) => e.amount);
    loan.balance = round2((loan.principal || 0) - loan.totalReturned);
    if (loan.balance <= 0.005 && loan.principal > 0) loan.status = 'closed';
    else if (loan.dueDate && loan.dueDate < new Date() && loan.balance > 0) loan.status = 'overdue';
    else if (loan.status !== 'closed') loan.status = 'active';
    await loan.save();
    return loan;
  }
  t.get('/loans/:id/entries', perm('loan:read'), h(async (req, res) => {
    const loan = await getDoc(req, M.Loan, 'Loan');
    const entries = await M.LoanEntry.find({ businessId: req.businessId, loanId: loan._id }).sort({ date: -1 });
    res.json({ data: entries, total: entries.length, page: 1, limit: entries.length || 100 });
  }));
  t.post('/loans/:id/entries', perm('loan:write'), h(async (req, res) => {
    const loan = await getDoc(req, M.Loan, 'Loan');
    const { type, amount } = req.body || {};
    if (!['disbursement', 'return', 'profit', 'interest'].includes(type) || !(Number(amount) > 0)) {
      throw badRequest('type (disbursement|return|profit|interest) and a positive amount are required');
    }
    const entry = await M.LoanEntry.create({
      businessId: req.businessId, loanId: loan._id, type, amount: round2(amount),
      accountId: req.body.accountId && isId(req.body.accountId) ? req.body.accountId : null,
      method: req.body.method || 'cash', reference: req.body.reference || '',
      note: req.body.note || '', entryBy: req.userId, date: req.body.date || undefined,
    });
    // Loan given: disbursement = money out, return/profit = in. Loan taken: opposite.
    const given = loan.direction !== 'taken';
    const direction = (type === 'disbursement') === given ? 'out' : 'in';
    await recordAccountTxn(req, {
      accountId: entry.accountId, direction, amount: entry.amount, type: 'loan',
      refId: entry._id, reference: entry.reference, note: entry.note || `Loan ${type} - ${loan.name}`,
    });
    res.status(201).json({ data: { entry, loan: await refreshLoan(loan) } });
  }));
  crud('/loans', M.Loan,
    ['name', 'partyId', 'phone', 'address', 'direction', 'principal', 'profitRatePercent',
      'dueDate', 'collateral', 'status', 'note', 'date'], {
      required: ['name'], read: perm('loan:read'), write: perm('loan:write'),
      searchFields: ['name', 'phone'], filters: ['status', 'direction'],
      beforeSave: (_req, data, id) => {
        if (!id && data.principal !== undefined) data.balance = Number(data.principal) || 0;
      },
    });

  /* ---------- assets ---------- */
  function assetView(_req, asset) {
    const years = Math.max(0, (Date.now() - new Date(asset.purchaseDate || asset.createdAt)) / (365.25 * 24 * 3600 * 1000));
    const annual = (asset.purchasePrice || 0) * ((asset.depreciationRatePercent || 0) / 100);
    const accumulated = Math.min(
      round2(annual * years),
      Math.max(0, (asset.purchasePrice || 0) - (asset.salvageValue || 0)),
    );
    return {
      ...asset.toJSON(),
      accumulatedDepreciation: accumulated,
      currentValue: asset.status === 'sold' ? (asset.soldPrice || 0)
        : round2(Math.max(asset.salvageValue || 0, (asset.purchasePrice || 0) - accumulated)),
    };
  }
  crud('/asset-categories', M.AssetCategory, ['name', 'description'], { required: ['name'], read: anyRole, dateField: null });
  crud('/assets', M.Asset,
    ['name', 'category', 'categoryId', 'code', 'purchasePrice', 'purchaseDate',
      'depreciationRatePercent', 'depreciationMethod', 'salvageValue', 'soldPrice', 'soldDate',
      'status', 'location', 'note', 'accountId'], {
      required: ['name'], read: perm('assets:read'), write: perm('assets:write'),
      searchFields: ['name', 'code', 'category'], filters: ['status', 'category'], dateField: null,
      mapDoc: assetView,
      beforeSave: (_req, data) => {
        if (data.status !== undefined && !['active', 'damaged', 'sold', 'disposed'].includes(data.status)) {
          throw badRequest('status must be active|damaged|sold|disposed');
        }
      },
    });

  /* ---------- loss / profit ---------- */
  async function lossProfit(req) {
    const d = await periodData(req);
    const range = dateRange(req);
    const filter = { businessId: req.businessId };
    if (range) filter.date = range;
    const [incomes, damages] = await Promise.all([
      M.Income.find(filter),
      M.Damage.find({ ...filter, status: 'approved' }),
    ]);
    const incomeTotal = sum(incomes, (i) => i.amount);
    const damageLoss = sum(damages, (x) => x.value);
    const grossProfit = round2(d.revenue - d.cogs);
    const netProfit = round2(grossProfit + incomeTotal - d.expensesTotal - damageLoss);
    return {
      revenue: d.revenue, cogs: d.cogs, grossProfit,
      income: incomeTotal, expenses: d.expensesTotal, damageLoss,
      purchases: d.purchasesTotal, netProfit,
      isProfit: netProfit >= 0,
    };
  }
  t.get('/loss-profit', perm('reports:read'), h(async (req, res) => {
    res.json({ data: await lossProfit(req) });
  }));

  /* ---------- staff, roles & permissions, staff ledger ---------- */
  t.get('/permissions', anyRole, h(async (req, res) => {
    res.json({
      data: {
        permissions: PERMISSIONS,
        roles: {
          admin: 'All access', manager: 'All except member management / business delete',
          cashier: 'POS, view products/customers, create sale, record due payment',
          staff: 'Only granted permissions',
        },
        myRole: req.role, myPermissions: req.permissions || [],
      },
    });
  }));
  crud('/permission-groups', M.PermissionGroup, ['name', 'permissions', 'description'], {
    required: ['name'], read: perm('staff:read'), write: perm('staff:write'), dateField: null,
  });
  async function staffList(req) {
    const memberships = await M.Membership.find({ businessId: req.businessId });
    const users = await M.User.find({ _id: { $in: memberships.map((m) => m.userId) } });
    const byId = new Map(users.map((u) => [String(u._id), u]));
    return memberships.map((m) => ({
      id: String(m._id), userId: String(m.userId), role: m.role, title: m.title || '',
      storeId: m.storeId ? String(m.storeId) : null, permissions: m.permissions || [],
      permissionGroups: m.permissionGroups || [], status: m.status || 'active',
      user: byId.has(String(m.userId)) ? publicUser(byId.get(String(m.userId))) : null,
      name: byId.has(String(m.userId)) ? byId.get(String(m.userId)).name : '',
      email: byId.has(String(m.userId)) ? byId.get(String(m.userId)).email : '',
    }));
  }
  t.get('/staff', perm('staff:read'), h(async (req, res) => {
    const data = await staffList(req);
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));
  t.post('/staff', perm('staff:write'), h(async (req, res) => {
    const body = req.body || {};
    const { name, email, password, role } = body;
    const confirm = body.confirmPassword ?? body.confirm_password;
    if (!email) throw badRequest('email is required');
    if (confirm !== undefined && String(confirm) !== String(password)) {
      throw badRequest('Password and confirm password do not match');
    }
    const finalRole = role || 'staff';
    if (!['admin', 'manager', 'cashier', 'staff'].includes(finalRole)) throw badRequest('Invalid role');
    let user = await M.User.findOne({ email: String(email).toLowerCase().trim() });
    if (!user) {
      if (!name || !password) throw badRequest('name and password are required for a new staff user');
      if (String(password).length < 6) throw badRequest('Password must be at least 6 characters');
      user = await M.User.create({
        name: String(name).trim(), email: String(email).toLowerCase().trim(),
        phone: body.phone || '', passwordHash: await bcrypt.hash(String(password), 10),
      });
    }
    const existing = await M.Membership.findOne({ businessId: req.businessId, userId: user._id });
    if (existing) throw new ApiError(409, 'ALREADY_MEMBER', 'That user is already staff of this business');
    // Resolve permission groups into concrete permissions.
    let permissions = Array.isArray(body.permissions) ? body.permissions : [];
    if (Array.isArray(body.permissionGroups) && body.permissionGroups.length) {
      const groups = await M.PermissionGroup.find({
        businessId: req.businessId,
        $or: [{ name: { $in: body.permissionGroups } },
          { _id: { $in: body.permissionGroups.filter((g) => isId(g)) } }],
      });
      for (const g of groups) permissions = [...new Set([...permissions, ...(g.permissions || [])])];
    }
    const membership = await M.Membership.create({
      businessId: req.businessId, userId: user._id, role: finalRole,
      title: body.title || '', storeId: body.storeId && isId(body.storeId) ? body.storeId : null,
      permissions, permissionGroups: body.permissionGroups || [],
    });
    res.status(201).json({
      data: {
        id: String(membership._id), userId: String(user._id), role: finalRole,
        title: membership.title, storeId: membership.storeId ? String(membership.storeId) : null,
        permissions, user: publicUser(user),
      },
    });
  }));
  t.patch('/staff/:userId', perm('staff:write'), h(async (req, res) => {
    if (!isId(req.params.userId)) throw notFound('Staff not found');
    const data = pick(req.body, ['role', 'title', 'storeId', 'permissions', 'permissionGroups', 'status']);
    if (data.role !== undefined && !['admin', 'manager', 'cashier', 'staff'].includes(data.role)) {
      throw badRequest('Invalid role');
    }
    const membership = await M.Membership.findOneAndUpdate(
      { businessId: req.businessId, userId: req.params.userId }, data,
      { returnDocument: 'after', runValidators: true },
    );
    if (!membership) throw notFound('Staff not found');
    res.json({ data: membership });
  }));
  t.delete('/staff/:userId', perm('staff:write'), h(async (req, res) => {
    if (String(req.business.ownerId) === req.params.userId) throw badRequest('The business owner cannot be removed');
    if (!isId(req.params.userId)) throw notFound('Staff not found');
    const membership = await M.Membership.findOneAndDelete({
      businessId: req.businessId, userId: req.params.userId,
    });
    if (!membership) throw notFound('Staff not found');
    res.json({ data: { userId: req.params.userId, deleted: true } });
  }));
  async function staffLedger(req, userId) {
    const range = dateRange(req);
    const base = { businessId: req.businessId };
    const dated = range ? { ...base, date: range } : base;
    const [sales, purchases, dues, expenses, incomes, productions, txns] = await Promise.all([
      M.Sale.find({ ...dated, $or: [{ entryBy: userId }, { assignedStaffId: userId }] }).sort({ date: -1 }),
      M.Purchase.find({ ...dated, $or: [{ entryBy: userId }, { assignedStaffId: userId }] }).sort({ date: -1 }),
      M.PartyPayment.find({ ...dated, entryBy: userId }).sort({ date: -1 }),
      M.Expense.find({ ...dated, entryBy: userId }).sort({ date: -1 }),
      M.Income.find({ ...dated, entryBy: userId }).sort({ date: -1 }),
      M.Production.find({ ...dated, entryBy: userId }).sort({ date: -1 }),
      M.AccountTransaction.find({ ...dated, entryBy: userId }).sort({ date: -1 }),
    ]);
    const tabs = {
      sale: sales, purchase: purchases, due: dues, expense: expenses,
      income: incomes, production: productions, transaction: txns,
      invest: txns.filter((x) => x.type === 'invest'),
      loan: txns.filter((x) => x.type === 'loan'),
    };
    return {
      tabs,
      summary: {
        salesTotal: sum(sales), salesCount: sales.length,
        purchasesTotal: sum(purchases), purchasesCount: purchases.length,
        dueCollected: sum(dues, (d) => d.amount),
        expensesTotal: sum(expenses, (e) => e.amount),
        incomeTotal: sum(incomes, (i) => i.amount),
        productionCount: productions.length,
      },
    };
  }
  t.get('/staff/:userId/ledger', perm('staff:read'), h(async (req, res) => {
    if (!isId(req.params.userId)) throw notFound('Staff not found');
    const membership = await M.Membership.findOne({ businessId: req.businessId, userId: req.params.userId });
    if (!membership) throw notFound('Staff not found');
    const user = await M.User.findById(req.params.userId);
    const ledger = await staffLedger(req, req.params.userId);
    const tab = req.query.tab;
    res.json({
      data: {
        staff: { userId: req.params.userId, role: membership.role, title: membership.title,
          user: user ? publicUser(user) : null },
        summary: ledger.summary,
        tabs: tab && ledger.tabs[tab] ? { [tab]: ledger.tabs[tab] } : ledger.tabs,
      },
    });
  }));

  /* ---------- HRM ---------- */
  crud('/hrm/departments', M.Department, ['name', 'description'], { required: ['name'], read: perm('hrm:read'), write: perm('hrm:write'), dateField: null });
  crud('/hrm/designations', M.Designation, ['name', 'departmentId', 'description'], { required: ['name'], read: perm('hrm:read'), write: perm('hrm:write'), dateField: null });
  crud('/hrm/employees', M.Employee,
    ['name', 'email', 'phone', 'address', 'userId', 'departmentId', 'designationId',
      'department', 'designation', 'storeId', 'salary', 'joiningDate', 'status', 'note'], {
      required: ['name'], read: perm('hrm:read'), write: perm('hrm:write'),
      searchFields: ['name', 'phone', 'email'], filters: ['status', 'departmentId', 'designationId'], dateField: null,
    });
  t.post('/hrm/attendance/bulk', perm('hrm:write'), h(async (req, res) => {
    const rows = (req.body || {}).rows;
    if (!Array.isArray(rows) || !rows.length) throw badRequest('rows array is required');
    const created = [];
    for (const row of rows) {
      if (!isId(row.employeeId)) throw badRequest('Every row needs a valid employeeId');
      const employee = await M.Employee.findOne({ _id: row.employeeId, businessId: req.businessId });
      if (!employee) throw notFound(`Employee not found: ${row.employeeId}`);
      created.push(await M.Attendance.create({
        businessId: req.businessId, employeeId: row.employeeId,
        date: row.date || undefined, status: row.status || 'present',
        checkIn: row.checkIn || '', checkOut: row.checkOut || '', note: row.note || '',
        entryBy: req.userId,
      }));
    }
    res.status(201).json({ data: created, total: created.length });
  }));
  crud('/hrm/attendance', M.Attendance,
    ['employeeId', 'date', 'status', 'checkIn', 'checkOut', 'note'], {
      required: ['employeeId'], read: perm('hrm:read'), write: perm('hrm:write'),
      searchFields: ['status'], filters: ['employeeId', 'status'],
      beforeSave: (req, data) => { data.entryBy = req.userId; },
    });
  crud('/hrm/leave', M.Leave,
    ['employeeId', 'type', 'fromDate', 'toDate', 'days', 'reason', 'status'], {
      required: ['employeeId', 'fromDate', 'toDate'], read: perm('hrm:read'), write: perm('hrm:write'),
      searchFields: ['type', 'reason'], filters: ['employeeId', 'status'], dateField: null,
      beforeSave: (req, data) => {
        if (data.fromDate && data.toDate && data.days === undefined) {
          data.days = Math.max(1, Math.round((new Date(data.toDate) - new Date(data.fromDate)) / 86400000) + 1);
        }
        if (data.status === 'approved') data.approvedBy = req.userId;
      },
    });
  crud('/hrm/holidays', M.Holiday, ['name', 'date', 'description'], {
    required: ['name', 'date'], read: perm('hrm:read'), write: perm('hrm:write'),
  });
  crud('/hrm/payroll', M.Payroll,
    ['employeeId', 'month', 'basicSalary', 'allowances', 'overtime', 'bonus', 'deductions',
      'advanceDeduction', 'paidAmount', 'status', 'accountId', 'method', 'reference', 'note', 'date'], {
      required: ['employeeId'], read: perm('hrm:read'), write: perm('hrm:write'),
      searchFields: ['month'], filters: ['employeeId', 'month', 'status'],
      beforeSave: async (req, data, id) => {
        if (data.basicSalary === undefined && !id) {
          const employee = await M.Employee.findOne({ _id: data.employeeId, businessId: req.businessId });
          if (employee) data.basicSalary = employee.salary || 0;
        }
        const gross = (Number(data.basicSalary) || 0) + (Number(data.allowances) || 0)
          + (Number(data.overtime) || 0) + (Number(data.bonus) || 0);
        const cuts = (Number(data.deductions) || 0) + (Number(data.advanceDeduction) || 0);
        if (Object.keys(data).some((k) => ['basicSalary', 'allowances', 'overtime', 'bonus', 'deductions', 'advanceDeduction'].includes(k))) {
          data.netSalary = round2(gross - cuts);
        }
        data.entryBy = req.userId;
      },
      afterCreate: async (req, doc) => {
        const paid = doc.paidAmount || (doc.status === 'paid' ? doc.netSalary : 0);
        if (paid > 0) {
          await recordAccountTxn(req, {
            accountId: doc.accountId, direction: 'out', amount: paid, type: 'payroll',
            reference: doc.reference, refId: doc._id, note: `Payroll ${doc.month || ''}`.trim(),
          });
        }
      },
    });

  /* ---------- online shop admin ---------- */
  t.get('/online-shop', perm('online_shop:read'), h(async (req, res) => {
    const business = await M.Business.findById(req.businessId);
    const [products, orders, reviews, promos] = await Promise.all([
      M.Product.find({ businessId: req.businessId, onlineShop: { $ne: false } }),
      M.OnlineOrder.find({ businessId: req.businessId }),
      M.ShopReview.find({ businessId: req.businessId }),
      M.PromoCode.find({ businessId: req.businessId, isActive: true }),
    ]);
    res.json({
      data: {
        setup: business.onlineStore, businessName: business.name, currency: business.currency,
        stats: {
          onlineProducts: products.length, orders: orders.length,
          pendingOrders: orders.filter((o) => o.status === 'pending').length,
          revenue: sum(orders.filter((o) => o.status !== 'cancelled')),
          reviews: reviews.length, activePromos: promos.length,
        },
      },
    });
  }));
  t.patch('/online-shop', perm('online_shop:write'), h(async (req, res) => {
    const business = await M.Business.findById(req.businessId);
    const os = pick(req.body, ['enabled', 'slug', 'tagline', 'theme', 'policies', 'delivery',
      'badges', 'bannerUrls', 'customDomain', 'seo']);
    if (os.slug !== undefined) {
      os.slug = String(os.slug).toLowerCase().trim().replace(/[^a-z0-9-]/g, '-');
      if (os.slug) {
        const clash = await M.Business.findOne({ 'onlineStore.slug': os.slug, _id: { $ne: business._id } });
        if (clash) throw new ApiError(409, 'SLUG_TAKEN', 'That store slug is already in use');
      }
    }
    business.onlineStore = { ...business.onlineStore.toObject(), ...os };
    await business.save();
    res.json({ data: business.onlineStore });
  }));
  t.get('/online-shop/products', perm('online_shop:read'), h(async (req, res) => {
    const products = await M.Product.find({ businessId: req.businessId }).sort({ name: 1 });
    const totals = await totalStockMap(req.businessId, products.map((p) => p._id));
    const data = products.map((p) => ({
      ...p.toJSON(), stockQuantity: totals.get(String(p._id)) || 0,
      onlinePrice: p.onlinePrice || p.salePrice,
    }));
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));
  crud('/online-shop/promo-codes', M.PromoCode,
    ['code', 'discountPercent', 'discountAmount', 'minOrderAmount', 'maxDiscount',
      'usageLimit', 'expiresAt', 'isActive'], {
      required: ['code'], read: perm('online_shop:read'), write: perm('online_shop:write'),
      searchFields: ['code'], dateField: null,
    });
  crud('/online-shop/reviews', M.ShopReview,
    ['customerName', 'productId', 'orderId', 'rating', 'comment', 'status'], {
      required: ['customerName'], read: perm('online_shop:read'), write: perm('online_shop:write'),
      searchFields: ['customerName', 'comment'], filters: ['status', 'productId'], dateField: null,
    });
  crud('/online-shop/delivery-options', M.DeliveryOption,
    ['name', 'charge', 'freeAboveAmount', 'estimatedDays', 'areas', 'isActive'], {
      required: ['name'], read: perm('online_shop:read'), write: perm('online_shop:write'), dateField: null,
    });
  // Fraud check: honest stub — no external fraud provider is configured.
  t.post('/online-orders/:id/fraud-check', perm('online_shop:write'), h(async (req, res) => {
    const order = await getDoc(req, M.OnlineOrder, 'Online order');
    const prior = await M.OnlineOrder.countDocuments({
      businessId: req.businessId, phone: order.phone, _id: { $ne: order._id },
    });
    const cancelled = await M.OnlineOrder.countDocuments({
      businessId: req.businessId, phone: order.phone, status: 'cancelled', _id: { $ne: order._id },
    });
    order.fraudCheck = {
      status: 'not_configured', checked: false,
      note: 'No external fraud-check provider is configured; only local order history is shown.',
      localHistory: { priorOrders: prior, cancelledOrders: cancelled },
      checkedAt: new Date(),
    };
    await order.save();
    res.json({ data: { orderId: String(order._id), fraudCheck: order.fraudCheck } });
  }));

  /* ---------- settings ---------- */
  async function getSettings(req) {
    let settings = await M.BusinessSettings.findOne({ businessId: req.businessId });
    if (!settings) {
      settings = await M.BusinessSettings.create({
        businessId: req.businessId,
        currency: req.business.currency || 'PKR', language: req.business.language || 'en',
      });
    }
    return settings;
  }
  t.get('/settings', perm('settings:read'), h(async (req, res) => {
    const settings = await getSettings(req);
    res.json({
      data: {
        ...settings.toJSON(),
        business: {
          id: String(req.business._id), name: req.business.name, currency: req.business.currency,
          language: req.business.language, address: req.business.address, phone: req.business.phone,
          email: req.business.email, logoUrl: req.business.logoUrl, invoicePrefix: req.business.invoicePrefix,
        },
      },
    });
  }));
  t.patch('/settings', perm('settings:write'), h(async (req, res) => {
    const settings = await getSettings(req);
    const data = pick(req.body, ['currency', 'currencySymbol', 'language', 'theme', 'themeColor',
      'debitLabel', 'creditLabel', 'terminology', 'invoice', 'printer', 'sms', 'notifications',
      'appLockEnabled', 'lowStockThreshold', 'taxInclusiveDefault', 'dateFormat']);
    Object.assign(settings, data);
    await settings.save();
    // Keep business-level currency/language in sync.
    const bizPatch = pick(req.body, ['currency', 'language']);
    if (Object.keys(bizPatch).length) await M.Business.findByIdAndUpdate(req.businessId, bizPatch);
    res.json({ data: settings });
  }));
  t.post('/settings/app-lock', perm('settings:write'), h(async (req, res) => {
    const { pin } = req.body || {};
    if (!pin || String(pin).length < 4) throw badRequest('A PIN of at least 4 digits is required');
    const user = await M.User.findById(req.userId);
    user.appLockPinHash = await bcrypt.hash(String(pin), 10);
    await user.save();
    const settings = await getSettings(req);
    settings.appLockEnabled = true;
    await settings.save();
    res.json({ data: { appLockEnabled: true } }); // hash is never returned
  }));
  t.post('/settings/app-lock/verify', anyRole, h(async (req, res) => {
    const { pin } = req.body || {};
    const user = await M.User.findById(req.userId);
    if (!user || !user.appLockPinHash) throw badRequest('App lock PIN is not set');
    const ok = await bcrypt.compare(String(pin || ''), user.appLockPinHash);
    res.json({ data: { verified: ok } });
  }));
  t.delete('/settings/app-lock', perm('settings:write'), h(async (req, res) => {
    const user = await M.User.findById(req.userId);
    user.appLockPinHash = '';
    await user.save();
    const settings = await getSettings(req);
    settings.appLockEnabled = false;
    await settings.save();
    res.json({ data: { appLockEnabled: false } });
  }));
  crud('/settings/sms-templates', M.SmsTemplate, ['name', 'type', 'body', 'isActive'], {
    required: ['name', 'body'], read: perm('settings:read'), write: perm('settings:write'),
    searchFields: ['name', 'type'], dateField: null,
  });
  // SMS is stored/configured only — nothing is sent (no provider integrated).
  t.post('/settings/sms/send', perm('settings:write'), h(async (req, res) => {
    res.json({
      data: {
        sent: false,
        reason: 'SMS provider is not configured/integrated; configuration and templates are stored only.',
        to: (req.body || {}).to || null,
      },
    });
  }));

  /* ---------- warranty ---------- */
  crud('/warranties', M.Warranty,
    ['productId', 'customerId', 'partyId', 'serialNumber', 'warrantyNumber', 'startDate',
      'endDate', 'months', 'status', 'note'], {
      read: anyRole, write: adminManager, searchFields: ['serialNumber', 'warrantyNumber'],
      filters: ['status', 'productId'], dateField: null,
      beforeSave: (_req, data) => {
        if (data.months && !data.endDate) {
          const start = data.startDate ? new Date(data.startDate) : new Date();
          const end = new Date(start);
          end.setMonth(end.getMonth() + Number(data.months));
          data.endDate = end;
        }
      },
    });

  /* ---------- barcode label data ---------- */
  t.get('/barcode/labels', anyRole, h(async (req, res) => {
    const filter = { businessId: req.businessId };
    if (req.query.productIds) {
      const ids = String(req.query.productIds).split(',').filter((x) => isId(x.trim()));
      filter._id = { $in: ids };
    }
    if (req.query.search) {
      const rx = new RegExp(escapeRegex(req.query.search), 'i');
      filter.$or = [{ name: rx }, { code: rx }, { barcode: rx }, { sku: rx }];
    }
    const products = await M.Product.find(filter).sort({ name: 1 });
    const copies = Math.min(100, Math.max(1, parseInt(req.query.copies, 10) || 1));
    const data = products.map((p) => ({
      productId: String(p._id), name: p.name, code: p.code || p.sku || '',
      barcode: p.barcode || p.code || p.sku || String(p._id),
      price: p.salePrice, dealerPrice: p.dealerPrice, wholesalePrice: p.wholesalePrice,
      unitType: p.unitType, sellByWeight: p.sellByWeight,
      weightLabel: p.sellByWeight ? 'per kg' : null,
      businessName: req.business.name, currency: req.business.currency, copies,
    }));
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));
  t.post('/barcode/generate', adminManager, h(async (req, res) => {
    const { productId } = req.body || {};
    if (!isId(productId)) throw badRequest('productId is required');
    const product = await M.Product.findOne({ _id: productId, businessId: req.businessId });
    if (!product) throw notFound('Product not found');
    if (!product.barcode) {
      product.barcode = `AK${String(product._id).slice(-10).toUpperCase()}`;
      if (!product.code) product.code = product.barcode;
      await product.save();
    }
    res.json({
      data: {
        productId: String(product._id), name: product.name,
        code: product.code, barcode: product.barcode, price: product.salePrice,
      },
    });
  }));

  /* ---------- dashboard / home summary ---------- */
  function periodRange(req) {
    const period = req.query.period || 'monthly';
    const now = new Date();
    const startOfDay = (d) => new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
    if (period === 'custom' || req.query.from || req.query.to) {
      const range = dateRange(req) || {};
      return { period: 'custom', from: range.$gte || null, to: range.$lte || null, range };
    }
    let from;
    if (period === 'daily') from = startOfDay(now);
    else if (period === 'weekly') {
      from = startOfDay(now);
      from.setUTCDate(from.getUTCDate() - ((from.getUTCDay() + 6) % 7));
    } else if (period === 'yearly') from = new Date(Date.UTC(now.getUTCFullYear(), 0, 1));
    else from = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1)); // monthly
    return { period, from, to: now, range: { $gte: from, $lte: now } };
  }
  async function dashboard(req) {
    const { period, from, to, range } = periodRange(req);
    const dated = { businessId: req.businessId, date: range };
    const [sales, purchases, expenses, incomes, dues, low, accounts, orders, products] = await Promise.all([
      M.Sale.find(dated), M.Purchase.find(dated), M.Expense.find(dated), M.Income.find(dated),
      duesSummary(req.businessId), lowStockList(req.businessId),
      M.Account.find({ businessId: req.businessId, isActive: { $ne: false } }),
      M.OnlineOrder.find({ businessId: req.businessId }),
      M.Product.find({ businessId: req.businessId }),
    ]);
    const levels = await M.StockLevel.find({ businessId: req.businessId });
    const costById = new Map(products.map((p) => [String(p._id), p.costPrice]));
    const accountRows = await Promise.all(accounts.map((a) => accountView(req, a)));
    const lp = await lossProfit({ ...req, query: { ...req.query, from: from ? from.toISOString() : undefined, to: to ? to.toISOString() : undefined } });
    // Daily sales series inside the period (for charts).
    const byDay = new Map();
    for (const s of sales) {
      const label = new Date(s.date).toISOString().slice(0, 10);
      const row = byDay.get(label) || { label, sales: 0, orders: 0 };
      row.sales = round2(row.sales + s.total); row.orders += 1;
      byDay.set(label, row);
    }
    return {
      period, from, to, currency: req.business.currency,
      sales: { total: sum(sales), count: sales.length, due: sum(sales, (s) => s.due), paid: sum(sales, (s) => s.paid) },
      purchases: { total: sum(purchases), count: purchases.length, due: sum(purchases, (p) => p.due) },
      income: sum(incomes, (i) => i.amount), expenses: sum(expenses, (e) => e.amount),
      profit: lp,
      dues: { receivable: dues.totals.receivable, payable: dues.totals.payable },
      stock: {
        products: products.length, lowStockCount: low.length,
        stockValue: round2(levels.reduce((a, l) => a + Math.max(0, l.quantity) * (costById.get(String(l.productId)) || 0), 0)),
      },
      accounts: accountRows,
      cashBalance: round2(accountRows.reduce((a, x) => a + x.balance, 0)),
      onlineOrders: {
        total: orders.length, pending: orders.filter((o) => o.status === 'pending').length,
        revenue: sum(orders.filter((o) => o.status !== 'cancelled')),
      },
      salesTrend: [...byDay.values()].sort((a, b) => a.label.localeCompare(b.label)),
    };
  }
  t.get('/dashboard', perm('dashboard:read'), h(async (req, res) => {
    res.json({ data: await dashboard(req) });
  }));
  t.get('/home-summary', perm('dashboard:read'), h(async (req, res) => {
    res.json({ data: await dashboard(req) });
  }));

  /* ---------- reports (24+) ---------- */
  const REPORTS = ['sale', 'item-wise', 'purchase', 'loss-profit', 'stock', 'low-stock',
    'due', 'due-collection', 'supplier-due', 'transaction', 'income', 'expense', 'products',
    'sale-return', 'purchase-return', 'ledger', 'parties-ledger', 'staff-ledger', 'damage',
    'adjustment', 'transfer', 'warehouse', 'loan', 'invest', 'asset', 'tax', 'hrm',
    'production', 'online-orders'];
  t.get('/reports', perm('reports:read'), h(async (req, res) => {
    res.json({ data: REPORTS.map((name) => ({ name, path: `/api/v1/reports/${name}` })) });
  }));
  t.get('/reports/:name', perm('reports:read'), h(async (req, res) => {
    const name = req.params.name;
    if (!REPORTS.includes(name)) throw notFound(`Unknown report: ${name}`);
    const range = dateRange(req);
    const dated = { businessId: req.businessId };
    if (range) dated.date = range;
    let rows = [];
    let totals = {};
    const groupItems = (docs, priceField) => {
      const map = new Map();
      for (const doc of docs) {
        for (const item of doc.items || []) {
          const key = String(item.productId);
          const row = map.get(key) || {
            productId: key, name: item.name, qty: 0, amount: 0, orders: 0, unitType: item.unitType,
          };
          row.qty = round3(row.qty + item.qty);
          row.amount = round2(row.amount + item.amount);
          row.orders += 1;
          map.set(key, row);
        }
      }
      return [...map.values()].sort((a, b) => b.amount - a.amount);
    };
    switch (name) {
      case 'sale': {
        rows = await M.Sale.find(dated).sort({ date: -1 });
        totals = { total: sum(rows), paid: sum(rows, (r) => r.paid), due: sum(rows, (r) => r.due), count: rows.length };
        break;
      }
      case 'item-wise': {
        const sales = await M.Sale.find(dated);
        rows = groupItems(sales);
        totals = { amount: sum(rows, (r) => r.amount), qty: round3(rows.reduce((a, r) => a + r.qty, 0)) };
        break;
      }
      case 'purchase': {
        rows = await M.Purchase.find(dated).sort({ date: -1 });
        totals = { total: sum(rows), paid: sum(rows, (r) => r.paid), due: sum(rows, (r) => r.due), count: rows.length };
        break;
      }
      case 'loss-profit': {
        const lp = await lossProfit(req);
        rows = [lp]; totals = lp;
        break;
      }
      case 'stock': case 'products': {
        const products = await M.Product.find({ businessId: req.businessId }).sort({ name: 1 });
        const stockTotals = await totalStockMap(req.businessId, products.map((p) => p._id));
        rows = products.map((p) => ({
          ...p.toJSON(), quantity: stockTotals.get(String(p._id)) || 0,
          stockValue: round2(Math.max(0, stockTotals.get(String(p._id)) || 0) * (p.costPrice || 0)),
          saleValue: round2(Math.max(0, stockTotals.get(String(p._id)) || 0) * (p.salePrice || 0)),
        }));
        totals = {
          stockValue: sum(rows, (r) => r.stockValue), saleValue: sum(rows, (r) => r.saleValue),
          count: rows.length,
        };
        break;
      }
      case 'low-stock': {
        rows = await lowStockList(req.businessId);
        totals = { count: rows.length };
        break;
      }
      case 'due': {
        const dues = await duesSummary(req.businessId);
        rows = dues.receivables;
        totals = dues.totals;
        break;
      }
      case 'supplier-due': {
        const dues = await duesSummary(req.businessId);
        rows = dues.payables;
        totals = dues.totals;
        break;
      }
      case 'due-collection': {
        rows = await M.PartyPayment.find(dated).sort({ date: -1 });
        totals = { amount: sum(rows, (r) => r.amount), count: rows.length };
        break;
      }
      case 'transaction': {
        const filter = { ...dated };
        if (req.query.accountId && isId(req.query.accountId)) filter.accountId = req.query.accountId;
        if (req.query.type) filter.type = req.query.type;
        rows = await M.AccountTransaction.find(filter).sort({ date: -1 });
        totals = {
          totalIn: sum(rows.filter((r) => r.direction === 'in'), (r) => r.amount),
          totalOut: sum(rows.filter((r) => r.direction === 'out'), (r) => r.amount),
        };
        totals.net = round2(totals.totalIn - totals.totalOut);
        break;
      }
      case 'income': {
        rows = await M.Income.find(dated).sort({ date: -1 });
        totals = { amount: sum(rows, (r) => r.amount), count: rows.length };
        break;
      }
      case 'expense': {
        rows = await M.Expense.find(dated).sort({ date: -1 });
        totals = { amount: sum(rows, (r) => r.amount), count: rows.length };
        break;
      }
      case 'sale-return': case 'purchase-return': {
        rows = await M.ReturnDoc.find({ ...dated, kind: name === 'sale-return' ? 'sale' : 'purchase' }).sort({ date: -1 });
        totals = { total: sum(rows), count: rows.length };
        break;
      }
      case 'ledger': case 'parties-ledger': {
        const parties = await M.Party.find({ businessId: req.businessId });
        const customers = await M.Customer.find({ businessId: req.businessId });
        const suppliers = await M.Supplier.find({ businessId: req.businessId });
        rows = [];
        for (const party of parties) {
          const { balance } = await partyLedger(req, party);
          rows.push({ kind: 'party', type: party.type, party, balance });
        }
        for (const customer of customers) {
          const { balance } = await customerLedger(req.businessId, customer);
          rows.push({ kind: 'customer', type: 'customer', party: customer, balance });
        }
        for (const supplier of suppliers) {
          const { balance } = await supplierLedger(req.businessId, supplier);
          rows.push({ kind: 'supplier', type: 'supplier', party: supplier, balance });
        }
        totals = {
          receivable: round2(rows.filter((r) => r.balance > 0).reduce((a, r) => a + r.balance, 0)),
          payable: round2(rows.filter((r) => r.balance < 0).reduce((a, r) => a - r.balance, 0)),
        };
        break;
      }
      case 'staff-ledger': {
        const staff = await staffList(req);
        rows = [];
        for (const member of staff) {
          const ledger = await staffLedger(req, member.userId);
          rows.push({ staff: member, summary: ledger.summary });
        }
        totals = {
          salesTotal: sum(rows, (r) => r.summary.salesTotal),
          dueCollected: sum(rows, (r) => r.summary.dueCollected),
        };
        break;
      }
      case 'damage': {
        rows = await M.Damage.find(dated).sort({ date: -1 });
        totals = { value: sum(rows.filter((r) => r.status === 'approved'), (r) => r.value), count: rows.length };
        break;
      }
      case 'adjustment': {
        rows = await M.StockAdjustment.find(dated).sort({ date: -1 });
        totals = {
          totalIn: round3(rows.filter((r) => r.quantityDelta > 0).reduce((a, r) => a + r.quantityDelta, 0)),
          totalOut: round3(-rows.filter((r) => r.quantityDelta < 0).reduce((a, r) => a + r.quantityDelta, 0)),
          count: rows.length,
        };
        break;
      }
      case 'transfer': {
        rows = await M.StockTransfer.find(dated).sort({ date: -1 });
        totals = { qty: round3(rows.reduce((a, r) => a + r.qty, 0)), count: rows.length };
        break;
      }
      case 'warehouse': {
        const warehouses = await M.Warehouse.find({ businessId: req.businessId });
        const levels = await M.StockLevel.find({ businessId: req.businessId, locationType: 'warehouse' });
        const products = await M.Product.find({ businessId: req.businessId });
        const costById = new Map(products.map((p) => [String(p._id), p.costPrice]));
        rows = warehouses.map((w) => {
          const mine = levels.filter((l) => String(l.locationId) === String(w._id));
          return {
            warehouse: w, productCount: mine.length,
            totalQuantity: round3(mine.reduce((a, l) => a + l.quantity, 0)),
            stockValue: round2(mine.reduce((a, l) => a + Math.max(0, l.quantity) * (costById.get(String(l.productId)) || 0), 0)),
          };
        });
        totals = { stockValue: sum(rows, (r) => r.stockValue), count: rows.length };
        break;
      }
      case 'loan': {
        rows = await M.Loan.find({ businessId: req.businessId }).sort({ date: -1 });
        totals = {
          principal: sum(rows, (r) => r.principal), balance: sum(rows, (r) => r.balance),
          totalReturned: sum(rows, (r) => r.totalReturned), totalProfit: sum(rows, (r) => r.totalProfit),
        };
        break;
      }
      case 'invest': {
        rows = await M.Investor.find({ businessId: req.businessId }).sort({ date: -1 });
        totals = {
          totalInvested: sum(rows, (r) => r.totalInvested),
          totalReturned: sum(rows, (r) => r.totalReturned),
          totalProfit: sum(rows, (r) => r.totalProfit), balance: sum(rows, (r) => r.balance),
        };
        break;
      }
      case 'asset': {
        const assets = await M.Asset.find({ businessId: req.businessId });
        rows = assets.map((a) => assetView(req, a));
        totals = {
          purchaseValue: sum(rows, (r) => r.purchasePrice),
          currentValue: sum(rows, (r) => r.currentValue),
          accumulatedDepreciation: sum(rows, (r) => r.accumulatedDepreciation),
          count: rows.length,
        };
        break;
      }
      case 'tax': {
        const sales = await M.Sale.find(dated);
        const purchases = await M.Purchase.find(dated);
        rows = sales.map((s) => ({
          invoiceNo: s.invoiceNo, date: s.date, subtotal: s.subtotal,
          taxRateBps: s.taxRateBps, tax: s.tax, total: s.total,
        }));
        totals = {
          salesTax: sum(sales, (s) => s.tax), purchaseTax: sum(purchases, (p) => p.tax),
          netTax: round2(sum(sales, (s) => s.tax) - sum(purchases, (p) => p.tax)),
          taxableSales: sum(sales, (s) => s.subtotal - s.discount),
        };
        break;
      }
      case 'hrm': {
        const [employees, attendance, leaves, payrolls] = await Promise.all([
          M.Employee.find({ businessId: req.businessId }),
          M.Attendance.find(dated), M.Leave.find({ businessId: req.businessId }),
          M.Payroll.find(dated),
        ]);
        rows = employees.map((e) => ({
          employee: e,
          present: attendance.filter((a) => String(a.employeeId) === String(e._id) && a.status === 'present').length,
          absent: attendance.filter((a) => String(a.employeeId) === String(e._id) && a.status === 'absent').length,
          leaves: leaves.filter((l) => String(l.employeeId) === String(e._id) && l.status === 'approved').length,
          payrollTotal: sum(payrolls.filter((p) => String(p.employeeId) === String(e._id)), (p) => p.netSalary),
        }));
        totals = {
          employees: employees.length, payrollTotal: sum(payrolls, (p) => p.netSalary),
          attendanceRecords: attendance.length,
        };
        break;
      }
      case 'production': {
        rows = await M.Production.find(dated).sort({ date: -1 });
        totals = {
          outputQty: round3(rows.reduce((a, r) => a + (r.outputQty || 0), 0)),
          totalCost: sum(rows, (r) => r.totalCost), count: rows.length,
        };
        break;
      }
      case 'online-orders': {
        const filter = { businessId: req.businessId };
        if (range) filter.createdAt = range;
        rows = await M.OnlineOrder.find(filter).sort({ createdAt: -1 });
        totals = { total: sum(rows), count: rows.length };
        break;
      }
      default: throw notFound(`Unknown report: ${name}`);
    }
    res.json({
      data: {
        report: name,
        from: req.query.from || null, to: req.query.to || null,
        rows, totals,
      },
      total: rows.length, page: 1, limit: rows.length || 100,
    });
  }));

  return { partyLedger, staffLedger, lossProfit, dashboard };
}

module.exports = { registerPhase1, ensureDefaultAccount, recordAccountTxn, accountBalance, PERMISSIONS };
