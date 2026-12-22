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
const PORT = 27100 + (process.pid % 400);
const DBPATH = path.join(__dirname, '..', '..', '.data-test', String(process.pid));
const suffix = `${Date.now()}-${process.pid}`;

let mongod;
let app;
const S = {}; // shared state across sequential tests

function call(method, url, { token, biz, body } = {}) {
  let r = request(app)[method](url);
  if (token) r = r.set('Authorization', `Bearer ${token}`);
  if (biz) r = r.set('x-business-id', biz);
  if (body !== undefined) r = r.send(body);
  return r;
}
const admin = (method, url, body) => call(method, url, { token: S.adminToken, biz: S.bizId, body });

async function stockQty(productId, token = S.adminToken, biz = S.bizId) {
  const res = await call('get', '/api/v1/inventory', { token, biz });
  assert.equal(res.status, 200);
  const row = res.body.data.find((r) => r.product.id === productId);
  return row ? row.quantity : 0;
}

before(async () => {
  fs.mkdirSync(DBPATH, { recursive: true });
  const publicDir = path.join(DBPATH, 'public');
  fs.mkdirSync(publicDir, { recursive: true });
  fs.writeFileSync(path.join(publicDir, 'index.html'), '<html>flutter-app</html>');
  mongod = spawn(MONGOD, ['--dbpath', DBPATH, '--port', String(PORT), '--bind_ip', '127.0.0.1', '--quiet'],
    { stdio: 'ignore' });
  const uri = `mongodb://127.0.0.1:${PORT}/ak-nodex-test`;
  let lastErr;
  for (let i = 0; i < 50; i += 1) {
    try { await mongoose.connect(uri, { serverSelectionTimeoutMS: 1000 }); lastErr = null; break; }
    catch (err) { lastErr = err; await new Promise((r) => setTimeout(r, 300)); }
  }
  if (lastErr) throw lastErr;
  app = createApp({ publicDir });

  const reg = await call('post', '/api/v1/auth/register', {
    body: { name: 'Admin', email: `admin-${suffix}@test.pk`, password: 'secret123' },
  });
  assert.equal(reg.status, 201, JSON.stringify(reg.body));
  S.adminToken = reg.body.accessToken;
  S.adminEmail = `admin-${suffix}@test.pk`;

  const biz = await call('post', '/api/v1/businesses', {
    token: S.adminToken, body: { name: 'AK Traders Test', currency: 'PKR' },
  });
  assert.equal(biz.status, 201, JSON.stringify(biz.body));
  S.bizId = biz.body.data.business.id;
  assert.equal(biz.body.data.role, 'admin');

  const stores = await admin('get', '/api/v1/stores');
  assert.equal(stores.body.data.length, 1); // default store auto-created
  S.storeId = stores.body.data[0].id;

  const sugar = await admin('post', '/api/v1/products', {
    name: 'Sugar', sku: 'SUG-1', sellByWeight: true, salePrice: 800, costPrice: 500, lowStockThreshold: 2,
  });
  assert.equal(sugar.status, 201, JSON.stringify(sugar.body));
  assert.equal(sugar.body.data.unitType, 'kg');
  S.sugarId = sugar.body.data.id;

  const soap = await admin('post', '/api/v1/products', {
    name: 'Soap', sku: 'SOAP-1', salePrice: 150, costPrice: 90, lowStockThreshold: 5,
  });
  S.soapId = soap.body.data.id;

  for (const [productId, quantityDelta] of [[S.sugarId, 10], [S.soapId, 20]]) {
    const adj = await admin('post', '/api/v1/inventory/adjustments', {
      productId, locationType: 'store', locationId: S.storeId, quantityDelta, reason: 'opening',
    });
    assert.equal(adj.status, 201, JSON.stringify(adj.body));
  }

  const customer = await admin('post', '/api/v1/customers', {
    name: 'Ali Raza', phone: '923001234567', openingBalance: 100,
  });
  S.customerId = customer.body.data.id;
  const supplier = await admin('post', '/api/v1/suppliers', { name: 'Wholesale Co', openingBalance: 0 });
  S.supplierId = supplier.body.data.id;
});

after(async () => {
  await mongoose.disconnect();
  if (mongod) mongod.kill('SIGTERM');
  await new Promise((r) => setTimeout(r, 300));
  fs.rmSync(DBPATH, { recursive: true, force: true });
});

test('health, SPA fallback, and API 404 shape', async () => {
  const health = await call('get', '/health');
  assert.deepEqual(health.body, { ok: true });
  const spa = await call('get', '/some/flutter/route');
  assert.equal(spa.status, 200);
  assert.match(spa.text, /flutter-app/);
  const api404 = await admin('get', '/api/v1/nope');
  assert.equal(api404.status, 404);
  assert.equal(api404.body.error.code, 'NOT_FOUND');
});

test('auth: register, login, me, refresh rotation (old token single-use)', async () => {
  const email = `user2-${suffix}@test.pk`;
  const reg = await call('post', '/api/v1/auth/register', { body: { name: 'Two', email, password: 'secret123' } });
  assert.equal(reg.status, 201);
  assert.ok(reg.body.accessToken && reg.body.refreshToken);
  assert.equal(reg.body.user.email, email);

  const dup = await call('post', '/api/v1/auth/register', { body: { name: 'Two', email, password: 'secret123' } });
  assert.equal(dup.status, 409);

  const badLogin = await call('post', '/api/v1/auth/login', { body: { email, password: 'wrong-pass' } });
  assert.equal(badLogin.status, 401);

  const login = await call('post', '/api/v1/auth/login', { body: { email, password: 'secret123' } });
  assert.equal(login.status, 200);

  const me = await call('get', '/api/v1/auth/me', { token: login.body.accessToken });
  assert.equal(me.body.user.email, email);

  const refreshed = await call('post', '/api/v1/auth/refresh', { body: { refreshToken: login.body.refreshToken } });
  assert.equal(refreshed.status, 200);
  assert.notEqual(refreshed.body.refreshToken, login.body.refreshToken);

  const reuse = await call('post', '/api/v1/auth/refresh', { body: { refreshToken: login.body.refreshToken } });
  assert.equal(reuse.status, 401);

  const logout = await call('post', '/api/v1/auth/logout', { body: { refreshToken: refreshed.body.refreshToken } });
  assert.equal(logout.status, 200);
  const afterLogout = await call('post', '/api/v1/auth/refresh', { body: { refreshToken: refreshed.body.refreshToken } });
  assert.equal(afterLogout.status, 401);
});

test('tenant isolation: other business data is inaccessible', async () => {
  const email = `outsider-${suffix}@test.pk`;
  const reg = await call('post', '/api/v1/auth/register', { body: { name: 'Out', email, password: 'secret123' } });
  const token = reg.body.accessToken;
  const biz = await call('post', '/api/v1/businesses', { token, body: { name: 'Other Biz' } });
  const otherBiz = biz.body.data.business.id;

  const list = await call('get', '/api/v1/products', { token, biz: otherBiz });
  assert.equal(list.status, 200);
  assert.equal(list.body.total, 0);

  const crossRead = await call('get', `/api/v1/products/${S.sugarId}`, { token, biz: otherBiz });
  assert.equal(crossRead.status, 404);

  const notMember = await call('get', '/api/v1/products', { token, biz: S.bizId });
  assert.equal(notMember.status, 403);

  const noHeader = await call('get', '/api/v1/products', { token });
  assert.equal(noHeader.status, 400);

  const noToken = await call('get', '/api/v1/products', { biz: S.bizId });
  assert.equal(noToken.status, 401);
});

test('RBAC: cashier can sell and view, cannot manage catalog/expenses/members', async () => {
  const email = `cashier-${suffix}@test.pk`;
  const reg = await call('post', '/api/v1/auth/register', { body: { name: 'Cash', email, password: 'secret123' } });
  S.cashierToken = reg.body.accessToken;
  const add = await call('post', `/api/v1/businesses/${S.bizId}/members`, {
    token: S.adminToken, body: { email, role: 'cashier' },
  });
  assert.equal(add.status, 201, JSON.stringify(add.body));
  const cashier = (m, u, b) => call(m, u, { token: S.cashierToken, biz: S.bizId, body: b });

  assert.equal((await cashier('get', '/api/v1/products')).status, 200);
  assert.equal((await cashier('get', '/api/v1/customers')).status, 200);
  assert.equal((await cashier('post', '/api/v1/products', { name: 'Nope' })).status, 403);
  assert.equal((await cashier('post', '/api/v1/expenses', { title: 'x', amount: 1 })).status, 403);
  assert.equal((await cashier('get', '/api/v1/reports/summary')).status, 403);
  assert.equal((await cashier('post', '/api/v1/purchases', { items: [] })).status, 403);
  assert.equal((await call('post', `/api/v1/businesses/${S.bizId}/members`, {
    token: S.cashierToken, body: { email: S.adminEmail, role: 'admin' },
  })).status, 403);

  const sale = await cashier('post', '/api/v1/sales', {
    storeId: S.storeId, items: [{ productId: S.soapId, qty: 1 }],
    payments: [{ method: 'cash', amount: 150 }],
  });
  assert.equal(sale.status, 201, JSON.stringify(sale.body));
  assert.equal(await stockQty(S.soapId), 19);
});

test('KG checkout math, stock deduction, and thermal receipt', async () => {
  const sale = await admin('post', '/api/v1/sales', {
    storeId: S.storeId, items: [{ productId: S.sugarId, qty: 0.25 }],
    payments: [{ method: 'cash', amount: 200 }],
  });
  assert.equal(sale.status, 201, JSON.stringify(sale.body));
  assert.equal(sale.body.data.total, 200); // 0.25 kg * Rs 800/kg
  assert.equal(sale.body.data.items[0].qty, 0.25);
  assert.equal(sale.body.data.due, 0);
  S.kgSaleId = sale.body.data.id;
  assert.equal(await stockQty(S.sugarId), 9.75);

  const receipt = await admin('get', `/api/v1/sales/${S.kgSaleId}/receipt`);
  assert.equal(receipt.status, 200);
  const r = receipt.body.data.receipt;
  assert.equal(r.items[0].weightLabel, '250 g');
  assert.equal(r.items[0].rate, 800);
  assert.equal(r.total, 200);
  assert.ok(r.invoiceNo.startsWith('INV-'));
  assert.match(r.text, /250 g @ 800\.00/);
  assert.match(r.text, /TOTAL/);
  for (const lineText of r.text.split('\n')) assert.ok(lineText.length <= 32, `line too wide: "${lineText}"`);

  const over = await admin('post', '/api/v1/sales', {
    storeId: S.storeId, items: [{ productId: S.sugarId, qty: 999 }],
    payments: [{ method: 'cash', amount: 1 }],
  });
  assert.equal(over.status, 400);
  assert.equal(over.body.error.code, 'INSUFFICIENT_STOCK');
});

test('offlineId idempotency: replay returns original, stock deducted once', async () => {
  const payload = {
    storeId: S.storeId, items: [{ productId: S.soapId, qty: 2 }],
    payments: [{ method: 'cash', amount: 300 }], offlineId: `offline-${suffix}`,
  };
  const first = await admin('post', '/api/v1/sales', payload);
  assert.equal(first.status, 201);
  const replay = await admin('post', '/api/v1/sales', payload);
  assert.equal(replay.status, 200);
  assert.equal(replay.body.data.id, first.body.data.id);
  assert.equal(await stockQty(S.soapId), 17); // 19 - 2, not 15
});

test('due sale -> customer ledger -> due payment -> dues + reminder', async () => {
  const sale = await admin('post', '/api/v1/sales', {
    storeId: S.storeId, customerId: S.customerId,
    items: [{ productId: S.sugarId, qty: 1 }],
    payments: [{ method: 'due', amount: 800 }],
  });
  assert.equal(sale.status, 201, JSON.stringify(sale.body));
  assert.equal(sale.body.data.due, 800);
  assert.equal(await stockQty(S.sugarId), 8.75);

  let ledger = await admin('get', `/api/v1/customers/${S.customerId}/ledger`);
  assert.equal(ledger.body.data.balance, 900); // 100 opening + 800 due
  assert.ok(ledger.body.data.entries.length >= 2);

  // Cashier may collect baki.
  const pay = await call('post', `/api/v1/customers/${S.customerId}/payments`, {
    token: S.cashierToken, biz: S.bizId, body: { amount: 300, method: 'cash' },
  });
  assert.equal(pay.status, 201, JSON.stringify(pay.body));
  assert.equal(pay.body.data.balance, 600);

  ledger = await admin('get', `/api/v1/customers/${S.customerId}/ledger`);
  assert.equal(ledger.body.data.balance, 600);
  const last = ledger.body.data.entries[ledger.body.data.entries.length - 1];
  assert.equal(last.balance, 600);

  const dues = await admin('get', '/api/v1/dues');
  const row = dues.body.data.receivables.find((r) => r.customer.id === S.customerId);
  assert.equal(row.balance, 600);
  assert.ok(dues.body.data.totals.receivable >= 600);

  const remind = await admin('post', `/api/v1/customers/${S.customerId}/remind`, {});
  assert.equal(remind.body.data.reminder.channel, 'whatsapp');
  assert.match(remind.body.data.reminder.waLink, /^https:\/\/wa\.me\/923001234567\?text=/);
  assert.match(remind.body.data.reminder.message, /600\.00/);

  const noCustomerDue = await admin('post', '/api/v1/sales', {
    storeId: S.storeId, items: [{ productId: S.soapId, qty: 1 }],
    payments: [{ method: 'due', amount: 150 }],
  });
  assert.equal(noCustomerDue.status, 400);
});

test('sale return restocks and adjusts totals', async () => {
  const ret = await admin('post', `/api/v1/sales/${S.kgSaleId}/return`, {
    items: [{ productId: S.sugarId, qty: 0.25 }], reason: 'customer changed mind',
  });
  assert.equal(ret.status, 201, JSON.stringify(ret.body));
  assert.equal(ret.body.data.return.total, 200);
  assert.equal(ret.body.data.sale.status, 'returned');
  assert.equal(await stockQty(S.sugarId), 9); // 8.75 + 0.25

  const tooMuch = await admin('post', `/api/v1/sales/${S.kgSaleId}/return`, {
    items: [{ productId: S.sugarId, qty: 0.25 }],
  });
  assert.equal(tooMuch.status, 400);
});

test('purchase, supplier ledger, PO receive', async () => {
  const purchase = await admin('post', '/api/v1/purchases', {
    supplierId: S.supplierId, storeId: S.storeId,
    items: [{ productId: S.soapId, qty: 10, costPrice: 80 }],
    payments: [{ method: 'cash', amount: 400 }, { method: 'due', amount: 400 }],
  });
  assert.equal(purchase.status, 201, JSON.stringify(purchase.body));
  assert.equal(purchase.body.data.total, 800);
  assert.equal(purchase.body.data.due, 400);
  assert.equal(await stockQty(S.soapId), 27);

  let ledger = await admin('get', `/api/v1/suppliers/${S.supplierId}/ledger`);
  assert.equal(ledger.body.data.balance, 400);
  const pay = await admin('post', `/api/v1/suppliers/${S.supplierId}/payments`, { amount: 100, method: 'bank' });
  assert.equal(pay.body.data.balance, 300);

  const po = await admin('post', '/api/v1/purchase-orders', {
    supplierId: S.supplierId, status: 'sent',
    items: [{ productId: S.sugarId, qty: 5, costPrice: 480 }],
  });
  assert.equal(po.status, 201, JSON.stringify(po.body));
  assert.equal(po.body.data.total, 2400);
  const received = await admin('post', `/api/v1/purchase-orders/${po.body.data.id}/receive`, { storeId: S.storeId });
  assert.equal(received.status, 201, JSON.stringify(received.body));
  assert.equal(received.body.data.purchaseOrder.status, 'received');
  assert.equal(await stockQty(S.sugarId), 14); // 9 + 5
  ledger = await admin('get', `/api/v1/suppliers/${S.supplierId}/ledger`);
  assert.equal(ledger.body.data.balance, 2700); // 300 + 2400 unpaid PO purchase

  const again = await admin('post', `/api/v1/purchase-orders/${po.body.data.id}/receive`, { storeId: S.storeId });
  assert.equal(again.status, 400);
});

test('catalog/inventory extras: categories, import/export, transfer, movements, low-stock', async () => {
  const cat = await admin('post', '/api/v1/categories', { name: 'Grocery' });
  assert.equal(cat.status, 201);
  assert.equal((await admin('post', '/api/v1/brands', { name: 'BrandX' })).status, 201);
  assert.equal((await admin('post', '/api/v1/units', { name: 'Kilogram', shortName: 'kg' })).status, 201);
  const wh = await admin('post', '/api/v1/warehouses', { name: 'Godown 1' });
  assert.equal(wh.status, 201);

  const transfer = await admin('post', '/api/v1/inventory/transfers', {
    productId: S.soapId, fromType: 'store', fromId: S.storeId,
    toType: 'warehouse', toId: wh.body.data.id, qty: 3,
  });
  assert.equal(transfer.status, 201, JSON.stringify(transfer.body));
  assert.equal(transfer.body.data.quantity, 3);

  const movements = await admin('get', `/api/v1/inventory/movements?productId=${S.soapId}`);
  assert.ok(movements.body.data.length >= 3);
  assert.ok(movements.body.data.some((m) => m.type === 'transfer'));

  const imp = await admin('post', '/api/v1/products/import', {
    rows: [
      { name: 'Rice', sku: 'RICE-1', sellByWeight: true, salePrice: 350, costPrice: 300, openingStock: 4, storeId: S.storeId },
      { sku: 'NO-NAME' },
    ],
  });
  assert.equal(imp.status, 201);
  assert.equal(imp.body.data.created, 1);
  assert.equal(imp.body.data.errors.length, 1);
  S.riceId = imp.body.data.products[0].id;
  assert.equal(await stockQty(S.riceId), 4);

  const exp = await admin('get', '/api/v1/products/export');
  assert.ok(exp.body.data.some((p) => p.sku === 'RICE-1'));

  const search = await admin('get', '/api/v1/products?search=sug');
  assert.ok(search.body.data.some((p) => p.id === S.sugarId));
  assert.equal(search.body.data[0].stockQuantity !== undefined, true);

  const lowProduct = await admin('post', '/api/v1/products', {
    name: 'Tea', salePrice: 500, costPrice: 400, lowStockThreshold: 10,
  });
  await admin('post', '/api/v1/inventory/adjustments', {
    productId: lowProduct.body.data.id, locationType: 'store', locationId: S.storeId, quantityDelta: 1,
  });
  const low = await admin('get', '/api/v1/inventory/low-stock');
  assert.ok(low.body.data.some((r) => r.product.id === lowProduct.body.data.id && r.quantity === 1));
  const lowFilter = await admin('get', '/api/v1/products?lowStock=true');
  assert.ok(lowFilter.body.data.some((p) => p.id === lowProduct.body.data.id));
});

test('reports summary / P&L / trend / top-products (exact, fresh business)', async () => {
  const email = `reports-${suffix}@test.pk`;
  const reg = await call('post', '/api/v1/auth/register', { body: { name: 'Rep', email, password: 'secret123' } });
  const token = reg.body.accessToken;
  const biz = await call('post', '/api/v1/businesses', { token, body: { name: 'Report Biz' } });
  const bizId = biz.body.data.business.id;
  const a = (m, u, b) => call(m, u, { token, biz: bizId, body: b });
  const stores = await a('get', '/api/v1/stores');
  const storeId = stores.body.data[0].id;
  const prod = await a('post', '/api/v1/products', {
    name: 'Atta', sellByWeight: true, salePrice: 1000, costPrice: 600, lowStockThreshold: 1,
  });
  await a('post', '/api/v1/inventory/adjustments', {
    productId: prod.body.data.id, locationType: 'store', locationId: storeId, quantityDelta: 10,
  });
  const sale = await a('post', '/api/v1/sales', {
    storeId, items: [{ productId: prod.body.data.id, qty: 2 }],
    payments: [{ method: 'cash', amount: 2000 }],
  });
  assert.equal(sale.body.data.total, 2000);
  await a('post', '/api/v1/expenses', { title: 'Rent', category: 'rent', amount: 500 });

  const summary = await a('get', '/api/v1/reports/summary');
  assert.deepEqual(
    (({ sales, purchases, expenses, grossProfit, netProfit, duesReceivable, duesPayable, stockValue }) =>
      ({ sales, purchases, expenses, grossProfit, netProfit, duesReceivable, duesPayable, stockValue }))(summary.body.data),
    { sales: 2000, purchases: 0, expenses: 500, grossProfit: 800, netProfit: 300, duesReceivable: 0, duesPayable: 0, stockValue: 4800 },
  );
  const pl = await a('get', '/api/v1/reports/profit-loss');
  assert.deepEqual(pl.body.data, { revenue: 2000, cogs: 1200, grossProfit: 800, expenses: 500, netProfit: 300 });
  const trend = await a('get', '/api/v1/reports/sales-trend?period=daily');
  assert.equal(trend.body.data.length, 1);
  assert.equal(trend.body.data[0].sales, 2000);
  assert.equal(trend.body.data[0].orders, 1);
  const top = await a('get', '/api/v1/reports/top-products');
  assert.equal(top.body.data[0].name, 'Atta');
  assert.equal(top.body.data[0].qty, 2);
});

test('insights shape with honest rule-based labelling', async () => {
  const res = await admin('get', '/api/v1/insights');
  assert.equal(res.status, 200, JSON.stringify(res.body));
  const d = res.body.data;
  assert.equal(typeof d.forecast.next7DaysSales, 'number');
  assert.match(d.forecast.basis, /Rule-based/);
  assert.ok(Array.isArray(d.restock));
  assert.ok(d.restock.some((r) => r.product.name === 'Tea' && r.suggestedQty > 0 && r.reason));
  assert.ok(Array.isArray(d.productPerformance) && d.productPerformance.length > 0);
  assert.ok(Array.isArray(d.customerTrends));
  assert.equal(typeof d.growth.salesChangePct, 'number');
  assert.ok(d.growth.period);
});

test('online store: public catalogue, COD order, confirm decrements, cancel restocks', async () => {
  const slug = `ak-test-${suffix}`.toLowerCase().replace(/[^a-z0-9-]/g, '-');
  const patch = await call('patch', `/api/v1/businesses/${S.bizId}`, {
    token: S.adminToken,
    body: { onlineStore: { enabled: true, slug, tagline: 'Fresh daily' } },
  });
  assert.equal(patch.status, 200, JSON.stringify(patch.body));
  assert.equal(patch.body.data.onlineStore.slug, slug);

  const pub = await call('get', `/api/v1/public/store/${slug}`);
  assert.equal(pub.status, 200, JSON.stringify(pub.body));
  const sugar = pub.body.data.products.find((p) => p.id === S.sugarId);
  assert.equal(sugar.inStock, true);
  assert.equal(sugar.sellByWeight, true);
  assert.equal((await call('get', '/api/v1/public/store/does-not-exist')).status, 404);

  const order = await call('post', `/api/v1/public/store/${slug}/orders`, {
    body: {
      customerName: 'Web Buyer', phone: '03009998877', address: 'Street 1',
      items: [{ productId: S.sugarId, qty: 0.5 }],
    },
  });
  assert.equal(order.status, 201, JSON.stringify(order.body));
  assert.equal(order.body.data.total, 400);
  assert.equal(order.body.data.status, 'pending');
  assert.equal(await stockQty(S.sugarId), 14); // not deducted until confirm

  const list = await admin('get', '/api/v1/online-orders?status=pending');
  assert.ok(list.body.data.some((o) => o.id === order.body.data.id));

  const confirm = await admin('patch', `/api/v1/online-orders/${order.body.data.id}`, { status: 'confirmed' });
  assert.equal(confirm.status, 200, JSON.stringify(confirm.body));
  assert.equal(await stockQty(S.sugarId), 13.5);

  const cancel = await admin('patch', `/api/v1/online-orders/${order.body.data.id}`, { status: 'cancelled' });
  assert.equal(cancel.status, 200);
  assert.equal(await stockQty(S.sugarId), 14);
});

test('notifications generated from low stock and dues; mark read', async () => {
  const res = await admin('get', '/api/v1/notifications');
  assert.equal(res.status, 200, JSON.stringify(res.body));
  assert.ok(res.body.data.some((n) => n.type === 'low_stock'));
  assert.ok(res.body.data.some((n) => n.type === 'customer_due'));
  const first = res.body.data[0];
  const read = await admin('patch', `/api/v1/notifications/${first.id}/read`, {});
  assert.equal(read.status, 200);
  assert.equal(read.body.data.read, true);
});
