'use strict';
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');
const mongoose = require('mongoose');
const request = require('supertest');
const { createApp } = require('../src/app');

const MONGOD = process.env.MONGOD_BIN
  || path.join(os.homedir(), '.cache/mongodb-binaries/mongod-x64-ubuntu-7.0.24');
const PORT = 27500 + (process.pid % 400);
const DBPATH = path.join(__dirname, '..', '..', '.data-test', `phase1-${process.pid}`);
const suffix = `${Date.now()}-${process.pid}`;
let mongod;
let app;
const S = {};

function call(method, url, { token, biz, body } = {}) {
  let r = request(app)[method](url);
  if (token) r = r.set('Authorization', `Bearer ${token}`);
  if (biz) r = r.set('x-business-id', biz);
  if (body !== undefined) r = r.send(body);
  return r;
}
const admin = (method, url, body) => call(method, url, { token: S.token, biz: S.bizId, body });
const ok = (res, status = 200) => {
  assert.equal(res.status, status, JSON.stringify(res.body));
  return res.body.data;
};

before(async () => {
  fs.mkdirSync(DBPATH, { recursive: true });
  mongod = spawn(MONGOD, ['--dbpath', DBPATH, '--port', String(PORT), '--bind_ip', '127.0.0.1', '--quiet'],
    { stdio: 'ignore' });
  const uri = `mongodb://127.0.0.1:${PORT}/ak-phase1-test`;
  let lastErr;
  for (let i = 0; i < 50; i += 1) {
    try { await mongoose.connect(uri, { serverSelectionTimeoutMS: 1000 }); lastErr = null; break; }
    catch (err) { lastErr = err; await new Promise((r) => setTimeout(r, 300)); }
  }
  if (lastErr) throw lastErr;
  app = createApp({ publicDir: DBPATH });

  // confirm-password mismatch rejected, matching accepted
  const bad = await call('post', '/api/v1/auth/register', {
    body: { name: 'A', email: `a-${suffix}@t.pk`, password: 'secret123', confirmPassword: 'nope123' },
  });
  assert.equal(bad.status, 400);
  const reg = await call('post', '/api/v1/auth/register', {
    body: { name: 'Admin', email: `admin-${suffix}@t.pk`, password: 'secret123', confirmPassword: 'secret123' },
  });
  assert.equal(reg.status, 201, JSON.stringify(reg.body));
  S.token = reg.body.accessToken;
  S.adminId = reg.body.user.id;
  const biz = await call('post', '/api/v1/businesses', { token: S.token, body: { name: 'AK Traders' } });
  S.bizId = biz.body.data.business.id;
  assert.equal(biz.body.data.business.currency, 'PKR');
  const stores = ok(await admin('get', '/api/v1/stores'));
  S.storeId = stores[0].id;
  // second business for isolation checks
  const biz2 = await call('post', '/api/v1/businesses', { token: S.token, body: { name: 'Other Biz' } });
  S.biz2Id = biz2.body.data.business.id;
});

after(async () => {
  await mongoose.disconnect();
  if (mongod) mongod.kill('SIGTERM');
  await new Promise((r) => setTimeout(r, 300));
  fs.rmSync(DBPATH, { recursive: true, force: true });
});

test('catalog extras: subcategory, unit conversion, tax rate/group, rich product + service', async () => {
  const cat = ok(await admin('post', '/api/v1/categories', { name: 'Grocery' }), 201);
  const sub = ok(await admin('post', '/api/v1/subcategories', { name: 'Rice', parentId: cat.id }), 201);
  assert.equal(sub.parentId, cat.id);
  const kg = ok(await admin('post', '/api/v1/units', { name: 'Kilogram', shortName: 'kg', isWeight: true }), 201);
  const gram = ok(await admin('post', '/api/v1/units', {
    name: 'Gram', shortName: 'g', baseUnitId: kg.id, conversionFactor: 0.001, isWeight: true,
  }), 201);
  assert.equal(gram.conversionFactor, 0.001);
  const tax = ok(await admin('post', '/api/v1/tax-rates', { name: 'GST', ratePercent: 18 }), 201);
  assert.equal(tax.rateBps, 1800);
  const tax2 = ok(await admin('post', '/api/v1/tax-rates', { name: 'WHT', ratePercent: 2 }), 201);
  const group = ok(await admin('post', '/api/v1/tax-groups', { name: 'Combined', taxRateIds: [tax.id, tax2.id] }), 201);
  assert.equal(group.totalRatePercent, 20);

  const rice = ok(await admin('post', '/api/v1/products', {
    name: 'Basmati Rice', code: 'RICE-1', categoryId: cat.id, subcategoryId: sub.id, unitId: kg.id,
    sellByWeight: true, purchasePrice: 300, salePrice: 400, dealerPrice: 370, wholesalePrice: 350,
    taxRateId: tax.id, taxType: 'exclusive', isFeatured: true, onlineShop: true,
    rack: 'A1', row: '2', position: 'top', lowStockThreshold: 5,
    manufactureDate: '2026-01-01', expireDate: '2027-01-01', description: 'Premium',
    variants: [{ name: '25kg bag', sku: 'RICE-25', salePrice: 9500, costPrice: 7500 }],
  }), 201);
  assert.equal(rice.costPrice, 300); // purchasePrice mirrored
  assert.equal(rice.barcode, 'RICE-1');
  assert.equal(rice.marginPercent, 25);
  S.riceId = rice.id;
  const service = ok(await admin('post', '/api/v1/products', {
    name: 'Grinding', type: 'service', salePrice: 500, durationMinutes: 30, perHourRate: 1000,
  }), 201);
  assert.equal(service.trackStock, false);
  S.serviceId = service.id;
  ok(await admin('post', '/api/v1/inventory/adjustments', {
    productId: S.riceId, locationType: 'store', locationId: S.storeId, quantityDelta: 100, reason: 'opening',
  }), 201);
});

test('parties: all types, opening/advance, assigned staff, artisan charge, ledger + payment', async () => {
  for (const type of ['customer', 'supplier', 'wholesaler', 'dealer', 'worker', 'others']) {
    const p = ok(await admin('post', '/api/v1/parties', { name: `Party ${type}`, type, phone: '0300' }), 201);
    assert.equal(p.type, type);
    if (type === 'dealer') S.dealerId = p.id;
    if (type === 'worker') S.workerId = p.id;
  }
  const badType = await admin('post', '/api/v1/parties', { name: 'X', type: 'alien' });
  assert.equal(badType.status, 400);
  const dealer = ok(await admin('patch', `/api/v1/parties/${S.dealerId}`, {
    openingBalance: 1000, advanceBalance: 200, assignedStaffId: S.adminId,
  }));
  assert.equal(dealer.openingBalance, 1000);
  const worker = ok(await admin('patch', `/api/v1/parties/${S.workerId}`, {
    artisanChargeType: 'per_kg', chargeRate: 50,
  }));
  assert.equal(worker.artisanChargeType, 'per_kg');
  const ledger = ok(await admin('get', `/api/v1/parties/${S.dealerId}/ledger`));
  assert.equal(ledger.balance, 800); // 1000 opening - 200 advance
  const pay = ok(await admin('post', `/api/v1/parties/${S.dealerId}/payments`, { amount: 300, method: 'cash' }), 201);
  assert.equal(pay.balance, 500);
  const dealers = ok(await admin('get', '/api/v1/parties?type=dealer'));
  assert.equal(dealers.length, 1);
  // tenant isolation: party invisible in other business
  const other = await call('get', '/api/v1/parties', { token: S.token, biz: S.biz2Id });
  assert.equal(other.body.data.length, 0);
});

test('accounts: default cash seeded, bank/mobile/card, transfer, transactions tabs', async () => {
  const accounts = ok(await admin('get', '/api/v1/accounts'));
  const cash = accounts.find((a) => a.isDefault);
  assert.ok(cash, 'default cash account');
  S.cashId = cash.id;
  const bank = ok(await admin('post', '/api/v1/accounts', {
    name: 'Meezan', type: 'bank', accountNumber: '123', openingBalance: 10000,
  }), 201);
  assert.equal(bank.balance, 10000);
  S.bankId = bank.id;
  ok(await admin('post', '/api/v1/accounts', { name: 'JazzCash', type: 'mobile_money' }), 201);
  ok(await admin('post', '/api/v1/accounts', { name: 'Card Machine', type: 'card' }), 201);
  const transfer = ok(await admin('post', '/api/v1/accounts/transfer', {
    fromAccountId: S.bankId, toAccountId: S.cashId, amount: 2000, note: 'float',
  }), 201);
  assert.equal(transfer.from.balance, 8000);
  assert.ok(transfer.to.balance >= 2000);
  const tabs = ok(await admin('get', '/api/v1/transactions?tab=transfer'));
  assert.equal(tabs.length, 2);
  const all = await admin('get', '/api/v1/transactions?tab=all');
  assert.ok(all.body.totals.totalIn > 0);
  assert.ok(all.body.tabs.includes('sale'));
});

test('sale: dealer price, discount %, extra charges, split payment to accounts, walk-in, draft, quotation', async () => {
  // 2.5kg rice at dealer 370 = 925; 10% discount = 92.5; extra 50 => 882.5
  const sale = ok(await admin('post', '/api/v1/sales', {
    partyId: S.dealerId, priceType: 'dealer',
    items: [{ productId: S.riceId, qty: 2.5 }],
    discountPercent: 10, extraCharges: [{ title: 'Delivery', amount: 50 }],
    payments: [
      { method: 'cash', amount: 500, accountId: S.cashId },
      { method: 'bank', amount: 382.5, accountId: S.bankId },
    ],
    assignedStaffId: S.adminId,
  }), 201);
  assert.equal(sale.total, 882.5);
  assert.equal(sale.due, 0);
  assert.ok(sale.invoiceNo.startsWith('INV-'));
  S.saleId = sale.id;
  const saleTxns = ok(await admin('get', '/api/v1/transactions?tab=sale'));
  assert.equal(saleTxns.length, 2);
  // walk-in due rejected, walk-in paid ok
  const dueWalkIn = await admin('post', '/api/v1/sales', {
    walkInName: 'Guest', items: [{ productId: S.serviceId, qty: 1 }],
    payments: [{ method: 'due', amount: 500 }],
  });
  assert.equal(dueWalkIn.status, 400);
  const walkIn = ok(await admin('post', '/api/v1/sales', {
    walkInName: 'Guest', walkInPhone: '0311', items: [{ productId: S.serviceId, qty: 1 }],
  }), 201);
  assert.equal(walkIn.walkInName, 'Guest');
  // draft -> finalize
  const draft = ok(await admin('post', '/api/v1/sales/drafts', {
    name: 'Counter draft', items: [{ productId: S.riceId, qty: 1 }],
    payload: { items: [{ productId: S.riceId, qty: 1 }], offlineId: `draft-${suffix}` },
  }), 201);
  const drafts = ok(await admin('get', '/api/v1/sales/drafts'));
  assert.equal(drafts.length, 1);
  const finalized = ok(await admin('post', `/api/v1/sales/drafts/${draft.id}/finalize`, {}), 201);
  assert.equal(finalized.total, 400);
  // quotation -> convert
  const quote = ok(await admin('post', '/api/v1/quotations', {
    partyId: S.dealerId, items: [{ productId: S.riceId, qty: 10 }], discountPercent: 5,
  }), 201);
  assert.ok(quote.quotationNo.startsWith('QT-'));
  assert.equal(quote.total, 3800);
  const converted = ok(await admin('post', `/api/v1/quotations/${quote.id}/convert`, {
    payments: [{ method: 'due', amount: 3800 }],
  }), 201);
  assert.equal(converted.sale.total, 3800);
  assert.equal(converted.sale.due, 3800);
  assert.equal(converted.quotation.status, 'converted');
  // due list includes dealer party balance: 500 + 3800
  const dueList = ok(await admin('get', '/api/v1/due-list'));
  const dealerRow = dueList.parties.find((r) => r.party.id === S.dealerId);
  assert.equal(dealerRow.balance, 4300);
  const collection = ok(await admin('post', '/api/v1/due-collection', {
    partyType: 'party', partyId: S.dealerId, amount: 800, accountId: S.cashId, reference: 'RCPT-1',
  }), 201);
  assert.equal(collection.balance, 3500);
  const collections = ok(await admin('get', '/api/v1/due-collection'));
  assert.ok(collections.length >= 2);
});

test('purchase with invoice no/discount/extra + returns still work', async () => {
  const purchase = ok(await admin('post', '/api/v1/purchases', {
    partyId: S.workerId, storeId: S.storeId,
    items: [{ productId: S.riceId, qty: 50, costPrice: 300 }],
    discount: 500, extraCharges: [{ title: 'Freight', amount: 1000 }],
    payments: [{ method: 'bank', amount: 10000, accountId: S.bankId }, { method: 'due', amount: 5500 }],
  }), 201);
  assert.ok(purchase.invoiceNo.startsWith('PUR-'));
  assert.equal(purchase.total, 15500);
  assert.equal(purchase.due, 5500);
  const ret = ok(await admin('post', `/api/v1/purchases/${purchase.id}/return`, {
    items: [{ productId: S.riceId, qty: 5 }], reason: 'wet',
  }), 201);
  assert.equal(ret.return.total, 1500);
});

test('stock: warehouse, adjustment in/out docs, transfer doc, damage approve/reject, product ledger, low stock', async () => {
  const wh = ok(await admin('post', '/api/v1/warehouses', { name: 'Godown' }), 201);
  S.whId = wh.id;
  const adjIn = ok(await admin('post', '/api/v1/stock/adjustments', {
    productId: S.riceId, warehouseId: wh.id, quantity: 20, direction: 'in', reason: 'opening',
  }), 201);
  assert.equal(adjIn.quantity, 20);
  const adjOut = ok(await admin('post', '/api/v1/stock/adjustments', {
    productId: S.riceId, warehouseId: wh.id, quantity: 5, direction: 'out', reason: 'shrinkage',
  }), 201);
  assert.equal(adjOut.quantity, 15);
  const transfer = ok(await admin('post', '/api/v1/stock/transfers', {
    productId: S.riceId, fromType: 'warehouse', fromId: wh.id, toType: 'store', toId: S.storeId, qty: 10,
  }), 201);
  assert.ok(transfer.transfer.id);
  const adjustments = ok(await admin('get', '/api/v1/stock/adjustments'));
  assert.equal(adjustments.length, 2);
  // damage pending does not deduct; approve deducts; reject restores
  const before = ok(await admin('get', `/api/v1/products/${S.riceId}/ledger`));
  const damage = ok(await admin('post', '/api/v1/damage', {
    productId: S.riceId, qty: 3, storeId: S.storeId, reason: 'water',
  }), 201);
  assert.equal(damage.status, 'pending');
  assert.equal(damage.value, 900);
  let ledger = ok(await admin('get', `/api/v1/products/${S.riceId}/ledger`));
  assert.equal(ledger.quantity, before.quantity);
  const approved = ok(await admin('patch', `/api/v1/damage/${damage.id}/status`, { status: 'approved' }));
  assert.equal(approved.stockDeducted, true);
  ledger = ok(await admin('get', `/api/v1/products/${S.riceId}/ledger`));
  assert.equal(ledger.quantity, round3qty(before.quantity - 3));
  assert.ok(ledger.totalIn > 0 && ledger.totalOut > 0);
  ok(await admin('patch', `/api/v1/damage/${damage.id}/status`, { status: 'rejected' }));
  ledger = ok(await admin('get', `/api/v1/products/${S.riceId}/ledger`));
  assert.equal(ledger.quantity, before.quantity);
  const stock = ok(await admin('get', '/api/v1/stock'));
  assert.ok(stock.find((r) => r.product.id === S.riceId));
  function round3qty(n) { return Math.round(n * 1000) / 1000; }
});

test('income/expense with categories, entryBy, reference, account; loss-profit', async () => {
  const icat = ok(await admin('post', '/api/v1/income-categories', { name: 'Other Income' }), 201);
  const ecat = ok(await admin('post', '/api/v1/expense-categories', { name: 'Rent' }), 201);
  const income = ok(await admin('post', '/api/v1/income', {
    title: 'Scrap sale', categoryId: icat.id, category: 'Other Income', amount: 2000,
    method: 'cash', accountId: S.cashId, reference: 'INC-1', purpose: 'scrap',
  }), 201);
  assert.equal(income.entryBy, S.adminId);
  const expense = ok(await admin('post', '/api/v1/expenses', {
    title: 'Shop rent', categoryId: ecat.id, category: 'Rent', amount: 1500,
    method: 'bank', accountId: S.bankId, reference: 'EXP-1',
  }), 201);
  assert.equal(expense.entryBy, S.adminId);
  const lp = ok(await admin('get', '/api/v1/loss-profit'));
  assert.equal(lp.income, 2000);
  assert.equal(lp.expenses, 1500);
  assert.ok('netProfit' in lp && 'grossProfit' in lp);
});

test('production, invest, loan, assets', async () => {
  const prod = ok(await admin('post', '/api/v1/production', {
    workerId: S.workerId, productId: S.riceId, outputQty: 10, storeId: S.storeId,
    status: 'processing', charge: 500, chargeType: 'per_kg',
    inputItems: [{ name: 'Paddy', qty: 12, costPrice: 200, amount: 2400 }],
  }), 201);
  assert.equal(prod.totalCost, 2900);
  assert.equal(prod.workerName, 'Party worker');
  const beforeQty = ok(await admin('get', `/api/v1/products/${S.riceId}/ledger`)).quantity;
  const received = ok(await admin('patch', `/api/v1/production/${prod.id}/status`, { status: 'received' }));
  assert.equal(received.stockAdded, true);
  const afterQty = ok(await admin('get', `/api/v1/products/${S.riceId}/ledger`)).quantity;
  assert.equal(afterQty, beforeQty + 10);
  ok(await admin('patch', `/api/v1/production/${prod.id}/status`, { status: 'transferred' }));

  const investor = ok(await admin('post', '/api/v1/investors', { name: 'Investor One', phone: '0300' }), 201);
  let r = ok(await admin('post', `/api/v1/investors/${investor.id}/entries`, { type: 'invest', amount: 100000, accountId: S.bankId }), 201);
  assert.equal(r.investor.balance, 100000);
  r = ok(await admin('post', `/api/v1/investors/${investor.id}/entries`, { type: 'profit', amount: 5000 }), 201);
  assert.equal(r.investor.totalProfit, 5000);
  r = ok(await admin('post', `/api/v1/investors/${investor.id}/entries`, { type: 'return', amount: 40000 }), 201);
  assert.equal(r.investor.balance, 60000);
  const investSummary = ok(await admin('get', '/api/v1/invest'));
  assert.equal(investSummary.totals.totalInvested, 100000);

  const loan = ok(await admin('post', '/api/v1/loans', {
    name: 'Borrower', direction: 'given', principal: 50000, profitRatePercent: 10, collateral: 'bike papers',
  }), 201);
  assert.equal(loan.balance, 50000);
  let lr = ok(await admin('post', `/api/v1/loans/${loan.id}/entries`, { type: 'return', amount: 20000 }), 201);
  assert.equal(lr.loan.balance, 30000);
  lr = ok(await admin('post', `/api/v1/loans/${loan.id}/entries`, { type: 'profit', amount: 3000 }), 201);
  assert.equal(lr.loan.totalProfit, 3000);
  lr = ok(await admin('post', `/api/v1/loans/${loan.id}/entries`, { type: 'return', amount: 30000 }), 201);
  assert.equal(lr.loan.status, 'closed');

  const acat = ok(await admin('post', '/api/v1/asset-categories', { name: 'Machinery' }), 201);
  const asset = ok(await admin('post', '/api/v1/assets', {
    name: 'Grinder', categoryId: acat.id, category: 'Machinery', purchasePrice: 120000,
    purchaseDate: new Date(Date.now() - 365 * 24 * 3600 * 1000).toISOString(),
    depreciationRatePercent: 10, status: 'active',
  }), 201);
  assert.ok(asset.accumulatedDepreciation > 11000 && asset.accumulatedDepreciation < 13000, JSON.stringify(asset));
  assert.ok(asset.currentValue < 120000);
  const sold = ok(await admin('patch', `/api/v1/assets/${asset.id}`, { status: 'sold', soldPrice: 90000 }));
  assert.equal(sold.currentValue, 90000);
});

test('staff: create with password+permissions, permission group, ledger tabs, staff role enforcement', async () => {
  const group = ok(await admin('post', '/api/v1/permission-groups', {
    name: 'Counter', permissions: ['sales:read', 'sales:write', 'products:read'],
  }), 201);
  assert.ok(group.id);
  const staff = ok(await admin('post', '/api/v1/staff', {
    name: 'Counter Guy', email: `staff-${suffix}@t.pk`, password: 'staff123', confirmPassword: 'staff123',
    role: 'staff', title: 'Cashier', storeId: S.storeId, permissionGroups: ['Counter'],
    permissions: ['due:write'],
  }), 201);
  assert.ok(staff.permissions.includes('sales:write'));
  assert.ok(staff.permissions.includes('due:write'));
  S.staffId = staff.userId;
  const ledger = ok(await admin('get', `/api/v1/staff/${S.adminId}/ledger`));
  assert.ok(ledger.summary.salesTotal > 0);
  assert.ok(ledger.tabs.sale.length >= 1);
  assert.ok('due' in ledger.tabs && 'expense' in ledger.tabs);
  const perms = ok(await admin('get', '/api/v1/permissions'));
  assert.ok(perms.permissions.includes('reports:read'));
  // staff login: can read sales (granted), cannot read accounts (not granted)
  const login = await call('post', '/api/v1/auth/login', {
    body: { email: `staff-${suffix}@t.pk`, password: 'staff123' },
  });
  const staffToken = login.body.accessToken;
  const salesRes = await call('get', '/api/v1/sales', { token: staffToken, biz: S.bizId });
  assert.equal(salesRes.status, 200);
  const accountsRes = await call('get', '/api/v1/accounts', { token: staffToken, biz: S.bizId });
  assert.equal(accountsRes.status, 403);
  const staffList = ok(await admin('get', '/api/v1/staff'));
  assert.equal(staffList.length, 2);
});

test('HRM: department/designation/employee/attendance/leave/holiday/payroll', async () => {
  const dept = ok(await admin('post', '/api/v1/hrm/departments', { name: 'Sales' }), 201);
  const desig = ok(await admin('post', '/api/v1/hrm/designations', { name: 'Salesman', departmentId: dept.id }), 201);
  const emp = ok(await admin('post', '/api/v1/hrm/employees', {
    name: 'Employee One', departmentId: dept.id, designationId: desig.id, salary: 60000, storeId: S.storeId,
  }), 201);
  S.empId = emp.id;
  const bulk = ok(await admin('post', '/api/v1/hrm/attendance/bulk', {
    rows: [{ employeeId: emp.id, status: 'present', checkIn: '09:00' }],
  }), 201);
  assert.equal(bulk.length, 1);
  const leave = ok(await admin('post', '/api/v1/hrm/leave', {
    employeeId: emp.id, type: 'casual', fromDate: '2026-12-25', toDate: '2026-12-27', reason: 'family',
  }), 201);
  assert.equal(leave.days, 3);
  ok(await admin('patch', `/api/v1/hrm/leave/${leave.id}`, { status: 'approved' }));
  ok(await admin('post', '/api/v1/hrm/holidays', { name: 'Quaid Day', date: '2026-12-25' }), 201);
  const payroll = ok(await admin('post', '/api/v1/hrm/payroll', {
    employeeId: emp.id, month: '2026-12', allowances: 5000, overtime: 2000,
    deductions: 1000, advanceDeduction: 3000, status: 'paid', accountId: S.bankId,
  }), 201);
  assert.equal(payroll.basicSalary, 60000);
  assert.equal(payroll.netSalary, 63000);
  const payrollTxns = ok(await admin('get', '/api/v1/transactions?tab=payroll'));
  assert.equal(payrollTxns.length, 1);
  assert.equal(payrollTxns[0].amount, 63000);
});

test('online shop: setup/theme/policies/promo/delivery/reviews/badges, promo order, fraud stub honest', async () => {
  const setup = ok(await admin('patch', '/api/v1/online-shop', {
    enabled: true, slug: `ak-${suffix}`.toLowerCase().replace(/[^a-z0-9-]/g, '-'),
    tagline: 'Fresh', theme: { primary: '#008AE8' },
    policies: { return: '7 days', privacy: '...' }, badges: ['trusted'],
    delivery: { flatCharge: 200 },
  }));
  assert.equal(setup.enabled, true);
  S.slug = setup.slug;
  ok(await admin('post', '/api/v1/online-shop/promo-codes', {
    code: 'EID10', discountPercent: 10, maxDiscount: 500,
  }), 201);
  ok(await admin('post', '/api/v1/online-shop/delivery-options', { name: 'City', charge: 200, estimatedDays: '1-2' }), 201);
  const review = ok(await admin('post', '/api/v1/online-shop/reviews', {
    customerName: 'Buyer', productId: S.riceId, rating: 5, comment: 'Great', status: 'approved',
  }), 201);
  assert.equal(review.rating, 5);
  const shop = ok(await admin('get', '/api/v1/online-shop'));
  assert.ok(shop.stats.onlineProducts >= 1);
  const order = ok(await call('post', `/api/v1/public/store/${S.slug}/orders`, {
    body: {
      customerName: 'Online Buyer', phone: '0300999', address: 'Street 1',
      items: [{ productId: S.riceId, qty: 2 }], promoCode: 'EID10', deliveryCharge: 200,
    },
  }), 201);
  assert.equal(order.subtotal, 800);
  assert.equal(order.discount, 80);
  assert.equal(order.total, 920);
  const fraud = ok(await admin('post', `/api/v1/online-orders/${order.id}/fraud-check`, {}));
  assert.equal(fraud.fraudCheck.checked, false);
  assert.equal(fraud.fraudCheck.status, 'not_configured');
  assert.ok('localHistory' in fraud.fraudCheck);
});

test('settings: defaults PKR, labels, invoice, SMS stored not sent, app lock PIN hash never returned', async () => {
  const settings = ok(await admin('get', '/api/v1/settings'));
  assert.equal(settings.currency, 'PKR');
  const patched = ok(await admin('patch', '/api/v1/settings', {
    language: 'ur', theme: 'dark', debitLabel: 'Udhaar', creditLabel: 'Jama',
    invoice: { footer: 'Shukriya', paperSize: '80mm' },
    sms: { enabled: true, provider: 'stored-only', senderId: 'AKTRADERS' },
    notifications: { lowStock: true, dueReminder: false },
  }));
  assert.equal(patched.debitLabel, 'Udhaar');
  assert.equal(patched.sms.provider, 'stored-only');
  const template = ok(await admin('post', '/api/v1/settings/sms-templates', {
    name: 'Due reminder', type: 'due', body: 'Dear {name}, due {amount}',
  }), 201);
  assert.ok(template.id);
  const sms = ok(await admin('post', '/api/v1/settings/sms/send', { to: '0300', body: 'hi' }));
  assert.equal(sms.sent, false);
  const lock = ok(await admin('post', '/api/v1/settings/app-lock', { pin: '1234' }));
  assert.equal(lock.appLockEnabled, true);
  assert.ok(!JSON.stringify(lock).includes('1234'));
  const verify = ok(await admin('post', '/api/v1/settings/app-lock/verify', { pin: '1234' }));
  assert.equal(verify.verified, true);
  const verifyBad = ok(await admin('post', '/api/v1/settings/app-lock/verify', { pin: '9999' }));
  assert.equal(verifyBad.verified, false);
});

test('barcode labels + generate, warranty', async () => {
  const labels = ok(await admin('get', `/api/v1/barcode/labels?productIds=${S.riceId}&copies=2`));
  assert.equal(labels.length, 1);
  assert.equal(labels[0].barcode, 'RICE-1');
  assert.equal(labels[0].copies, 2);
  const generated = ok(await admin('post', '/api/v1/barcode/generate', { productId: S.serviceId }));
  assert.ok(generated.barcode.startsWith('AK'));
  const warranty = ok(await admin('post', '/api/v1/warranties', {
    productId: S.riceId, serialNumber: 'SN-1', months: 12,
  }), 201);
  assert.ok(warranty.endDate > warranty.startDate);
});

test('dashboard periods + all 24 reports with date filters', async () => {
  for (const period of ['daily', 'weekly', 'monthly', 'yearly']) {
    const dash = ok(await admin('get', `/api/v1/dashboard?period=${period}`));
    assert.equal(dash.period, period);
    assert.ok(dash.sales.total > 0, period);
    assert.ok('cashBalance' in dash && 'salesTrend' in dash);
  }
  const custom = ok(await admin('get', '/api/v1/home-summary?period=custom&from=2020-01-01&to=2030-01-01'));
  assert.equal(custom.period, 'custom');
  const catalog = ok(await admin('get', '/api/v1/reports'));
  assert.ok(catalog.length >= 24, `reports: ${catalog.length}`);
  const names = catalog.map((r) => r.name);
  for (const required of ['sale', 'item-wise', 'purchase', 'loss-profit', 'stock', 'low-stock',
    'due', 'due-collection', 'supplier-due', 'transaction', 'income', 'expense', 'products',
    'sale-return', 'purchase-return', 'ledger', 'parties-ledger', 'staff-ledger', 'damage',
    'adjustment', 'transfer', 'warehouse', 'loan', 'invest', 'asset', 'tax', 'hrm']) {
    assert.ok(names.includes(required), `missing report ${required}`);
  }
  for (const name of names) {
    if (name === 'low-stock') continue; // legacy endpoint shape
    const res = await admin('get', `/api/v1/reports/${name}?from=2020-01-01&to=2030-01-01`);
    assert.equal(res.status, 200, `${name}: ${JSON.stringify(res.body)}`);
    assert.equal(res.body.data.report, name);
    assert.ok(Array.isArray(res.body.data.rows), name);
    assert.ok(res.body.data.totals && typeof res.body.data.totals === 'object', name);
  }
  const itemWise = ok(await admin('get', '/api/v1/reports/item-wise'));
  assert.ok(itemWise.rows.find((r) => r.productId === S.riceId));
  const unknown = await admin('get', '/api/v1/reports/nope');
  assert.equal(unknown.status, 404);
});

test('multi-business: same user, isolated data, no subscription fields anywhere', async () => {
  const businesses = ok(await call('get', '/api/v1/businesses', { token: S.token }));
  assert.equal(businesses.length, 2);
  const otherDash = ok(await call('get', '/api/v1/dashboard', { token: S.token, biz: S.biz2Id }));
  assert.equal(otherDash.sales.total, 0);
  const settings = ok(await admin('get', '/api/v1/settings'));
  const blob = JSON.stringify(settings).toLowerCase();
  assert.ok(!blob.includes('subscription') && !blob.includes('referral'));
});
