'use strict';
const path = require('path');
const fs = require('fs');
const crypto = require('crypto');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');

const M = require('./models');
const {
  ApiError, badRequest, unauthorized, forbidden, notFound, h,
  round2, round3, weightLabel, pick, listResponse, escapeRegex, dateRange, receiptText,
} = require('./helpers');

const ACCESS_SECRET = process.env.JWT_ACCESS_SECRET || 'dev-access-secret-change-me';
const REFRESH_SECRET = process.env.JWT_REFRESH_SECRET || 'dev-refresh-secret-change-me';
const ROLES = ['admin', 'manager', 'cashier', 'staff'];
const { registerPhase1, ensureDefaultAccount, recordAccountTxn } = require('./phase1');
const PAYMENT_METHODS = ['cash', 'card', 'bank', 'wallet', 'mobile_money', 'due'];
const isId = (v) => typeof v === 'string' && mongoose.isValidObjectId(v);

/* ---------------- auth helpers ---------------- */

const publicUser = (u) => ({ id: String(u._id), name: u.name, email: u.email, createdAt: u.createdAt });
const sha256 = (s) => crypto.createHash('sha256').update(s).digest('hex');

async function issueTokens(user) {
  const accessToken = jwt.sign({ sub: String(user._id), type: 'access' }, ACCESS_SECRET, { expiresIn: '15m' });
  const refreshToken = jwt.sign(
    { sub: String(user._id), type: 'refresh', jti: crypto.randomUUID() },
    REFRESH_SECRET, { expiresIn: '30d' },
  );
  await M.RefreshToken.create({
    userId: user._id, tokenHash: sha256(refreshToken),
    expiresAt: new Date(Date.now() + 30 * 24 * 3600 * 1000),
  });
  return { user: publicUser(user), accessToken, refreshToken };
}

function requireAuth(req, _res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return next(unauthorized('Missing access token'));
  try {
    const payload = jwt.verify(token, ACCESS_SECRET);
    if (payload.type !== 'access') throw new Error('wrong type');
    req.userId = payload.sub;
    next();
  } catch {
    next(unauthorized('Invalid or expired access token'));
  }
}

/* ---------------- tenant / RBAC ---------------- */

// Business-scoped routes require x-business-id and a membership for the caller.
const requireTenant = h(async (req, _res, next) => {
  const businessId = req.headers['x-business-id'];
  if (!businessId || !isId(businessId)) throw badRequest('x-business-id header is required');
  const [business, membership] = await Promise.all([
    M.Business.findById(businessId),
    M.Membership.findOne({ businessId, userId: req.userId }),
  ]);
  if (!business) throw notFound('Business not found');
  if (!membership) throw forbidden('You are not a member of this business');
  req.business = business;
  req.businessId = business._id;
  req.role = membership.role;
  req.membership = membership;
  req.permissions = membership.permissions || [];
  next();
});

const requireRole = (...roles) => (req, _res, next) =>
  (roles.includes(req.role) || (req.permissions || []).includes('*'))
    ? next() : next(forbidden(`Requires role: ${roles.join(' or ')}`));
const requirePermission = (perm) => (req, _res, next) => {
  const perms = req.permissions || [];
  const ok = ['admin', 'manager'].includes(req.role) || perms.includes('*')
    || perms.includes(perm) || perms.includes(perm.split(':')[0]);
  return ok ? next() : next(forbidden(`Requires permission: ${perm}`));
};
const adminManager = requireRole('admin', 'manager');
const anyRole = requireRole(...ROLES);

/* ---------------- stock helpers ---------------- */

async function adjustStock({ businessId, productId, locationType, locationId, delta, type, reason = '', refId = null }) {
  const level = await M.StockLevel.findOneAndUpdate(
    { businessId, productId, locationType, locationId },
    { $inc: { quantity: delta }, $setOnInsert: { businessId, productId, locationType, locationId } },
    { upsert: true, returnDocument: 'after' },
  );
  level.quantity = round3(level.quantity);
  await level.save();
  await M.StockMovement.create({
    businessId, productId, locationType, locationId,
    quantityDelta: round3(delta), balanceAfter: level.quantity, type, reason, refId,
  });
  return level;
}

async function stockAt(businessId, productId, locationType, locationId) {
  const level = await M.StockLevel.findOne({ businessId, productId, locationType, locationId });
  return level ? level.quantity : 0;
}

async function totalStockMap(businessId, productIds) {
  const filter = { businessId };
  if (productIds) filter.productId = { $in: productIds };
  const rows = await M.StockLevel.aggregate([
    { $match: filter },
    { $group: { _id: '$productId', quantity: { $sum: '$quantity' } } },
  ]);
  const map = new Map(rows.map((r) => [String(r._id), round3(r.quantity)]));
  return map;
}

async function lowStockList(businessId) {
  const products = await M.Product.find({ businessId, trackStock: true });
  const totals = await totalStockMap(businessId, products.map((p) => p._id));
  return products
    .map((product) => ({ product, quantity: totals.get(String(product._id)) || 0, threshold: product.lowStockThreshold }))
    .filter((r) => r.quantity <= r.threshold);
}

async function defaultStore(businessId) {
  return (await M.Store.findOne({ businessId, isDefault: true })) || M.Store.findOne({ businessId });
}

/* ---------------- party ledgers (derived) ---------------- */

async function customerLedger(businessId, customer) {
  const [sales, payments, returns] = await Promise.all([
    M.Sale.find({ businessId, customerId: customer._id }).sort({ date: 1 }),
    M.PartyPayment.find({ businessId, partyType: 'customer', partyId: customer._id }).sort({ date: 1 }),
    M.ReturnDoc.find({ businessId, kind: 'sale', partyId: customer._id }).sort({ date: 1 }),
  ]);
  const raw = [];
  if (customer.openingBalance) {
    raw.push({ date: customer.createdAt, seq: 0, type: 'opening', description: 'Opening balance', debit: round2(customer.openingBalance), credit: 0, refId: null });
  }
  for (const s of sales) {
    raw.push({ date: s.date, seq: 1, type: 'sale', description: `Sale ${s.invoiceNo}`, debit: s.total, credit: 0, refId: String(s._id) });
    const paidAtSale = round2(s.payments.filter((p) => p.method !== 'due').reduce((a, p) => a + p.amount, 0));
    if (paidAtSale > 0) {
      raw.push({ date: s.date, seq: 2, type: 'payment', description: `Paid at sale ${s.invoiceNo}`, debit: 0, credit: Math.min(paidAtSale, s.total), refId: String(s._id) });
    }
  }
  for (const p of payments) {
    raw.push({ date: p.date, seq: 3, type: 'payment', description: p.note || `Due payment (${p.method})`, debit: 0, credit: p.amount, refId: String(p._id) });
  }
  for (const r of returns) {
    raw.push({ date: r.date, seq: 4, type: 'return', description: `Sale return${r.reason ? ': ' + r.reason : ''}`, debit: 0, credit: r.total, refId: String(r._id) });
  }
  raw.sort((a, b) => new Date(a.date) - new Date(b.date) || a.seq - b.seq);
  let balance = 0;
  const entries = raw.map(({ seq, ...e }) => {
    balance = round2(balance + e.debit - e.credit);
    return { ...e, balance };
  });
  return { balance, entries };
}

async function supplierLedger(businessId, supplier) {
  const [purchases, payments, returns] = await Promise.all([
    M.Purchase.find({ businessId, supplierId: supplier._id }).sort({ date: 1 }),
    M.PartyPayment.find({ businessId, partyType: 'supplier', partyId: supplier._id }).sort({ date: 1 }),
    M.ReturnDoc.find({ businessId, kind: 'purchase', partyId: supplier._id }).sort({ date: 1 }),
  ]);
  const raw = [];
  if (supplier.openingBalance) {
    raw.push({ date: supplier.createdAt, seq: 0, type: 'opening', description: 'Opening balance', debit: 0, credit: round2(supplier.openingBalance), refId: null });
  }
  for (const p of purchases) {
    raw.push({ date: p.date, seq: 1, type: 'purchase', description: 'Purchase', debit: 0, credit: p.total, refId: String(p._id) });
    const paidAtPurchase = round2(p.payments.filter((x) => x.method !== 'due').reduce((a, x) => a + x.amount, 0));
    if (paidAtPurchase > 0) {
      raw.push({ date: p.date, seq: 2, type: 'payment', description: 'Paid at purchase', debit: Math.min(paidAtPurchase, p.total), credit: 0, refId: String(p._id) });
    }
  }
  for (const p of payments) {
    raw.push({ date: p.date, seq: 3, type: 'payment', description: p.note || `Payment (${p.method})`, debit: p.amount, credit: 0, refId: String(p._id) });
  }
  for (const r of returns) {
    raw.push({ date: r.date, seq: 4, type: 'return', description: `Purchase return${r.reason ? ': ' + r.reason : ''}`, debit: r.total, credit: 0, refId: String(r._id) });
  }
  raw.sort((a, b) => new Date(a.date) - new Date(b.date) || a.seq - b.seq);
  let balance = 0; // amount we owe the supplier
  const entries = raw.map(({ seq, ...e }) => {
    balance = round2(balance + e.credit - e.debit);
    return { ...e, balance };
  });
  return { balance, entries };
}

async function duesSummary(businessId) {
  const [customers, suppliers] = await Promise.all([
    M.Customer.find({ businessId }), M.Supplier.find({ businessId }),
  ]);
  const receivables = [];
  for (const customer of customers) {
    const { balance } = await customerLedger(businessId, customer);
    if (balance > 0.005) receivables.push({ customer, balance });
  }
  const payables = [];
  for (const supplier of suppliers) {
    const { balance } = await supplierLedger(businessId, supplier);
    if (balance > 0.005) payables.push({ supplier, balance });
  }
  receivables.sort((a, b) => b.balance - a.balance);
  payables.sort((a, b) => b.balance - a.balance);
  return {
    receivables, payables,
    totals: {
      receivable: round2(receivables.reduce((a, r) => a + r.balance, 0)),
      payable: round2(payables.reduce((a, r) => a + r.balance, 0)),
    },
  };
}

/* ---------------- generic CRUD ---------------- */

function cleanBody(body, fields) {
  const out = pick(body, fields);
  for (const [k, v] of Object.entries(out)) {
    if (v === '' && /Id$/.test(k)) out[k] = null;
    if (v !== null && /Id$/.test(k) && v !== undefined && !isId(v)) throw badRequest(`${k} must be a valid id`);
  }
  return out;
}

function registerCrud(router, pathName, Model, fields, opts = {}) {
  const readRoles = opts.readRoles || anyRole;
  const writeRoles = opts.writeRoles || adminManager;
  const searchFields = opts.searchFields || ['name'];

  router.get(pathName, readRoles, h(async (req, res) => {
    const filter = { businessId: req.businessId };
    const search = req.query.search || req.query.q;
    if (search) {
      const rx = new RegExp(escapeRegex(search), 'i');
      filter.$or = searchFields.map((f) => ({ [f]: rx }));
    }
    if (opts.listFilter) Object.assign(filter, await opts.listFilter(req));
    await listResponse(req, res, Model, filter);
  }));

  router.post(pathName, writeRoles, h(async (req, res) => {
    const data = cleanBody(req.body, fields);
    for (const f of opts.required || []) {
      if (data[f] === undefined || data[f] === null || data[f] === '') throw badRequest(`${f} is required`);
    }
    if (opts.beforeSave) await opts.beforeSave(req, data);
    const doc = await Model.create({ ...data, businessId: req.businessId });
    if (opts.afterCreate) await opts.afterCreate(req, doc);
    res.status(201).json({ data: doc });
  }));

  router.get(`${pathName}/:id`, readRoles, h(async (req, res) => {
    if (!isId(req.params.id)) throw notFound();
    const doc = await Model.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!doc) throw notFound();
    res.json({ data: doc });
  }));

  router.patch(`${pathName}/:id`, writeRoles, h(async (req, res) => {
    if (!isId(req.params.id)) throw notFound();
    const data = cleanBody(req.body, fields);
    if (opts.beforeSave) await opts.beforeSave(req, data);
    const doc = await Model.findOneAndUpdate(
      { _id: req.params.id, businessId: req.businessId }, data, { returnDocument: 'after', runValidators: true },
    );
    if (!doc) throw notFound();
    if (opts.afterUpdate) await opts.afterUpdate(req, doc);
    res.json({ data: doc });
  }));

  router.delete(`${pathName}/:id`, writeRoles, h(async (req, res) => {
    if (!isId(req.params.id)) throw notFound();
    const doc = await Model.findOneAndDelete({ _id: req.params.id, businessId: req.businessId });
    if (!doc) throw notFound();
    res.json({ data: { id: String(doc._id), deleted: true } });
  }));
}

/* ---------------- app ---------------- */

function createApp(options = {}) {
  const app = express();
  app.disable('x-powered-by');
  // CSP off: the Flutter web build needs inline scripts / wasm.
  app.use(helmet({ contentSecurityPolicy: false, crossOriginEmbedderPolicy: false }));
  app.use(cors());
  app.use(express.json({ limit: '2mb' }));

  app.get('/health', (_req, res) => res.json({ ok: true }));

  const api = express.Router();
  app.use('/api/v1', api);

  /* ----- auth ----- */
  api.post('/auth/register', h(async (req, res) => {
    const { name, email, password } = req.body || {};
    const confirmPassword = (req.body || {}).confirmPassword ?? (req.body || {}).confirm_password;
    if (!name || !email || !password) throw badRequest('name, email and password are required');
    if (confirmPassword !== undefined && String(confirmPassword) !== String(password)) {
      throw badRequest('Password and confirm password do not match');
    }
    if (String(password).length < 6) throw badRequest('Password must be at least 6 characters');
    const normalized = String(email).toLowerCase().trim();
    if (await M.User.findOne({ email: normalized })) {
      throw new ApiError(409, 'EMAIL_TAKEN', 'An account with this email already exists');
    }
    const user = await M.User.create({
      name: String(name).trim(), email: normalized, phone: (req.body || {}).phone || '',
      passwordHash: await bcrypt.hash(String(password), 10),
    });
    res.status(201).json(await issueTokens(user));
  }));

  api.post('/auth/login', h(async (req, res) => {
    const { email, password } = req.body || {};
    if (!email || !password) throw badRequest('email and password are required');
    const user = await M.User.findOne({ email: String(email).toLowerCase().trim() });
    if (!user || !(await bcrypt.compare(String(password), user.passwordHash))) {
      throw unauthorized('Invalid email or password');
    }
    res.json(await issueTokens(user));
  }));

  api.post('/auth/refresh', h(async (req, res) => {
    const { refreshToken } = req.body || {};
    if (!refreshToken) throw badRequest('refreshToken is required');
    let payload;
    try {
      payload = jwt.verify(refreshToken, REFRESH_SECRET);
      if (payload.type !== 'refresh') throw new Error('wrong type');
    } catch { throw unauthorized('Invalid or expired refresh token'); }
    const stored = await M.RefreshToken.findOne({ tokenHash: sha256(refreshToken) });
    if (!stored || stored.revokedAt || stored.expiresAt < new Date()) {
      throw unauthorized('Refresh token has been revoked or expired');
    }
    stored.revokedAt = new Date(); // rotation: old token is single-use
    await stored.save();
    const user = await M.User.findById(payload.sub);
    if (!user) throw unauthorized('User no longer exists');
    res.json(await issueTokens(user));
  }));

  api.post('/auth/logout', h(async (req, res) => {
    const { refreshToken } = req.body || {};
    if (refreshToken) {
      await M.RefreshToken.updateOne(
        { tokenHash: sha256(refreshToken), revokedAt: null }, { revokedAt: new Date() },
      );
    }
    res.json({ data: { loggedOut: true } });
  }));

  api.get('/auth/me', requireAuth, h(async (req, res) => {
    const user = await M.User.findById(req.userId);
    if (!user) throw unauthorized();
    res.json({ user: publicUser(user) });
  }));

  api.patch('/auth/profile', requireAuth, h(async (req, res) => {
    const data = pick(req.body, ['name', 'phone', 'avatarUrl', 'notificationPrefs']);
    const user = await M.User.findByIdAndUpdate(req.userId, data, { returnDocument: 'after', runValidators: true });
    if (!user) throw unauthorized();
    res.json({ user: publicUser(user) });
  }));

  api.post('/auth/change-password', requireAuth, h(async (req, res) => {
    const { currentPassword, newPassword } = req.body || {};
    const confirm = (req.body || {}).confirmPassword ?? (req.body || {}).confirm_password;
    if (!currentPassword || !newPassword) throw badRequest('currentPassword and newPassword are required');
    if (confirm !== undefined && String(confirm) !== String(newPassword)) throw badRequest('Password and confirm password do not match');
    if (String(newPassword).length < 6) throw badRequest('Password must be at least 6 characters');
    const user = await M.User.findById(req.userId);
    if (!user || !(await bcrypt.compare(String(currentPassword), user.passwordHash))) throw unauthorized('Current password is incorrect');
    user.passwordHash = await bcrypt.hash(String(newPassword), 10);
    await user.save();
    await M.RefreshToken.updateMany({ userId: user._id, revokedAt: null }, { revokedAt: new Date() });
    res.json({ data: { changed: true } });
  }));

  /* ----- businesses & members (membership checked per :id, no tenant header) ----- */
  const businessMember = (roles) => h(async (req, _res, next) => {
    if (!isId(req.params.id)) throw notFound('Business not found');
    const [business, membership] = await Promise.all([
      M.Business.findById(req.params.id),
      M.Membership.findOne({ businessId: req.params.id, userId: req.userId }),
    ]);
    if (!business) throw notFound('Business not found');
    if (!membership) throw forbidden('You are not a member of this business');
    if (roles && !roles.includes(membership.role)) throw forbidden(`Requires role: ${roles.join(' or ')}`);
    req.business = business;
    req.role = membership.role;
    next();
  });

  api.post('/businesses', requireAuth, h(async (req, res) => {
    const { name, currency, language } = req.body || {};
    if (!name) throw badRequest('name is required');
    const business = await M.Business.create({
      name: String(name).trim(), ownerId: req.userId,
      currency: currency || 'PKR', language: language || 'en',
      ...pick(req.body, ['address', 'phone', 'email', 'logoUrl', 'ownerName', 'city', 'country', 'invoicePrefix', 'taxRateBps']),
    });
    await M.Membership.create({ businessId: business._id, userId: req.userId, role: 'admin', title: 'Owner', permissions: ['*'] });
    await M.Store.create({ businessId: business._id, name: 'Main Store', isDefault: true });
    await ensureDefaultAccount(business._id);
    res.status(201).json({ data: { business, role: 'admin' } });
  }));

  api.get('/businesses', requireAuth, h(async (req, res) => {
    const memberships = await M.Membership.find({ userId: req.userId });
    const businesses = await M.Business.find({ _id: { $in: memberships.map((m) => m.businessId) } });
    const byId = new Map(businesses.map((b) => [String(b._id), b]));
    const data = memberships
      .filter((m) => byId.has(String(m.businessId)))
      .map((m) => ({ business: byId.get(String(m.businessId)), role: m.role }));
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));

  api.get('/businesses/:id', requireAuth, businessMember(), h(async (req, res) => {
    res.json({ data: { business: req.business, role: req.role } });
  }));

  api.patch('/businesses/:id', requireAuth, businessMember(['admin', 'manager']), h(async (req, res) => {
    const data = pick(req.body, ['name', 'currency', 'language', 'taxRateBps', 'invoicePrefix', 'purchaseInvoicePrefix', 'quotationPrefix', 'address', 'phone', 'email', 'logoUrl', 'ownerName', 'city', 'country']);
    if (req.body.onlineStore && typeof req.body.onlineStore === 'object') {
      const os = pick(req.body.onlineStore, ['enabled', 'slug', 'tagline']);
      if (os.slug !== undefined) {
        os.slug = String(os.slug).toLowerCase().trim().replace(/[^a-z0-9-]/g, '-');
        if (os.slug) {
          const clash = await M.Business.findOne({ 'onlineStore.slug': os.slug, _id: { $ne: req.business._id } });
          if (clash) throw new ApiError(409, 'SLUG_TAKEN', 'That store slug is already in use');
        }
      }
      data.onlineStore = { ...req.business.onlineStore.toObject(), ...os };
    }
    const business = await M.Business.findByIdAndUpdate(req.business._id, data, { returnDocument: 'after', runValidators: true });
    res.json({ data: business });
  }));

  api.delete('/businesses/:id', requireAuth, businessMember(['admin']), h(async (req, res) => {
    const businessId = req.business._id;
    const scoped = Object.values(M).filter(
      (Model) => Model && Model.schema && Model.schema.path && Model.schema.path('businessId'),
    );
    for (const Model of scoped) await Model.deleteMany({ businessId });
    await M.Business.findByIdAndDelete(businessId);
    res.json({ data: { id: String(req.business._id), deleted: true } });
  }));

  api.get('/businesses/:id/members', requireAuth, businessMember(['admin', 'manager']), h(async (req, res) => {
    const memberships = await M.Membership.find({ businessId: req.business._id });
    const users = await M.User.find({ _id: { $in: memberships.map((m) => m.userId) } });
    const byId = new Map(users.map((u) => [String(u._id), u]));
    const data = memberships.map((m) => ({
      id: String(m._id), userId: String(m.userId), role: m.role, title: m.title || '',
      storeId: m.storeId ? String(m.storeId) : null, permissions: m.permissions || [],
      permissionGroups: m.permissionGroups || [], status: m.status || 'active',
      user: byId.has(String(m.userId)) ? publicUser(byId.get(String(m.userId))) : null,
    }));
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));

  api.post('/businesses/:id/members', requireAuth, businessMember(['admin']), h(async (req, res) => {
    const { email, role } = req.body || {};
    if (!email || !ROLES.includes(role)) throw badRequest('email and a valid role (admin|manager|cashier|staff) are required');
    const user = await M.User.findOne({ email: String(email).toLowerCase().trim() });
    if (!user) throw notFound('No registered user with that email');
    const existing = await M.Membership.findOne({ businessId: req.business._id, userId: user._id });
    if (existing) throw new ApiError(409, 'ALREADY_MEMBER', 'That user is already a member');
    const membership = await M.Membership.create({ businessId: req.business._id, userId: user._id, role, ...pick(req.body, ['title', 'storeId', 'permissions', 'permissionGroups']) });
    res.status(201).json({ data: { id: String(membership._id), userId: String(user._id), role, user: publicUser(user) } });
  }));

  api.patch('/businesses/:id/members/:userId', requireAuth, businessMember(['admin']), h(async (req, res) => {
    const { role } = req.body || {};
    if (role !== undefined && !ROLES.includes(role)) throw badRequest('A valid role is required');
    if (!isId(req.params.userId)) throw notFound('Member not found');
    const membership = await M.Membership.findOneAndUpdate(
      { businessId: req.business._id, userId: req.params.userId },
      pick(req.body, ['role', 'title', 'storeId', 'permissions', 'permissionGroups', 'status']),
      { returnDocument: 'after', runValidators: true },
    );
    if (!membership) throw notFound('Member not found');
    res.json({ data: { userId: String(membership.userId), role: membership.role } });
  }));

  api.delete('/businesses/:id/members/:userId', requireAuth, businessMember(['admin']), h(async (req, res) => {
    if (String(req.business.ownerId) === req.params.userId) throw badRequest('The business owner cannot be removed');
    if (!isId(req.params.userId)) throw notFound('Member not found');
    const membership = await M.Membership.findOneAndDelete({ businessId: req.business._id, userId: req.params.userId });
    if (!membership) throw notFound('Member not found');
    res.json({ data: { userId: req.params.userId, deleted: true } });
  }));

  /* ----- everything below is tenant-scoped ----- */
  const t = express.Router();
  // Public online-store routes are registered on `api` below and must bypass auth/tenant.
  t.use((req, res, next) => {
    if (req.path.startsWith('/public/')) return next();
    requireAuth(req, res, (err) => (err ? next(err) : requireTenant(req, res, next)));
  });
  api.use(t);

  registerCrud(t, '/stores', M.Store, ['name', 'address', 'phone', 'isDefault'], {
    required: ['name'],
    afterCreate: async (req, doc) => {
      if (doc.isDefault) {
        await M.Store.updateMany({ businessId: req.businessId, _id: { $ne: doc._id } }, { isDefault: false });
      }
    },
    afterUpdate: async (req, doc) => {
      if (doc.isDefault) {
        await M.Store.updateMany({ businessId: req.businessId, _id: { $ne: doc._id } }, { isDefault: false });
      }
    },
  });
  registerCrud(t, '/warehouses', M.Warehouse, ['name', 'address', 'phone'], { required: ['name'] });
  registerCrud(t, '/categories', M.Category, ['name', 'parentId', 'description', 'imageUrl', 'isActive'], { required: ['name'] });
  registerCrud(t, '/subcategories', M.Category, ['name', 'parentId', 'description', 'imageUrl', 'isActive'], { required: ['name', 'parentId'] });
  registerCrud(t, '/brands', M.Brand, ['name', 'description', 'imageUrl', 'isActive'], { required: ['name'] });
  registerCrud(t, '/units', M.Unit, ['name', 'shortName', 'baseUnitId', 'conversionFactor', 'isWeight', 'conversions'], { required: ['name'] });

  /* ----- products ----- */
  const productFields = ['name', 'sku', 'barcode', 'code', 'type', 'categoryId', 'subcategoryId', 'brandId', 'unitId', 'sellByWeight',
    'unitType', 'salePrice', 'costPrice', 'purchasePrice', 'dealerPrice', 'wholesalePrice', 'onlinePrice',
    'taxRateBps', 'taxRateId', 'taxGroupId', 'taxType', 'trackStock', 'lowStockThreshold',
    'imageUrl', 'variants', 'batch', 'serialNumber', 'trackSerial', 'serialNumbers', 'isFeatured',
    'onlineShop', 'isActive', 'rack', 'row', 'position', 'manufactureDate', 'expireDate',
    'marginPercent', 'description', 'warrantyMonths', 'warrantyNumber', 'durationMinutes', 'perHourRate', 'warehouseId'];
  const normalizeProduct = (_req, data) => {
    if (data.sellByWeight === true) data.unitType = 'kg';
    if (data.unitType === 'kg') data.sellByWeight = true;
    if (data.purchasePrice !== undefined && data.costPrice === undefined) data.costPrice = data.purchasePrice;
    if (data.costPrice !== undefined && data.purchasePrice === undefined) data.purchasePrice = data.costPrice;
    if (data.code && !data.barcode) data.barcode = data.code;
    if (data.barcode && !data.code) data.code = data.barcode;
    if (data.type === 'service') data.trackStock = false;
    if (data.salePrice > 0 && data.costPrice !== undefined) {
      data.marginPercent = Math.round(((data.salePrice - data.costPrice) / data.salePrice) * 10000) / 100;
    }
    for (const f of ['salePrice', 'costPrice', 'purchasePrice', 'dealerPrice', 'wholesalePrice', 'lowStockThreshold']) {
      if (data[f] !== undefined && (Number.isNaN(Number(data[f])) || Number(data[f]) < 0)) {
        throw badRequest(`${f} must be a non-negative number`);
      }
    }
  };

  t.get('/products/export', adminManager, h(async (req, res) => {
    const data = await M.Product.find({ businessId: req.businessId }).sort({ name: 1 });
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));

  t.post('/products/import', adminManager, h(async (req, res) => {
    const rows = req.body && req.body.rows;
    if (!Array.isArray(rows) || !rows.length) throw badRequest('rows array is required');
    const created = [];
    const errors = [];
    for (let i = 0; i < rows.length; i += 1) {
      const row = rows[i] || {};
      try {
        if (!row.name) throw new Error('name is required');
        const data = cleanBody(row, productFields);
        normalizeProduct(req, data);
        const product = await M.Product.create({ ...data, businessId: req.businessId });
        const opening = Number(row.openingStock) || 0;
        if (opening) {
          const store = (row.storeId && isId(row.storeId)
            ? await M.Store.findOne({ _id: row.storeId, businessId: req.businessId })
            : null) || (await defaultStore(req.businessId));
          if (store) {
            await adjustStock({
              businessId: req.businessId, productId: product._id, locationType: 'store',
              locationId: store._id, delta: opening, type: 'import', reason: 'Opening stock (import)',
            });
          }
        }
        created.push(product);
      } catch (err) {
        errors.push({ row: i, message: err.message });
      }
    }
    res.status(201).json({ data: { created: created.length, products: created, errors } });
  }));

  // Product list supports search/category/lowStock, so it is registered before generic CRUD.
  t.get('/products', anyRole, h(async (req, res) => {
    const filter = { businessId: req.businessId };
    if (req.query.categoryId && isId(req.query.categoryId)) filter.categoryId = req.query.categoryId;
    if (req.query.subcategoryId && isId(req.query.subcategoryId)) filter.subcategoryId = req.query.subcategoryId;
    if (req.query.brandId && isId(req.query.brandId)) filter.brandId = req.query.brandId;
    if (req.query.type) filter.type = req.query.type;
    if (req.query.featured === 'true') filter.isFeatured = true;
    if (req.query.onlineShop === 'true') filter.onlineShop = true;
    if (req.query.search) {
      const rx = new RegExp(escapeRegex(req.query.search), 'i');
      filter.$or = [{ name: rx }, { sku: rx }, { barcode: rx }, { code: rx }];
    }
    let products = await M.Product.find(filter).sort({ createdAt: -1 });
    const totals = await totalStockMap(req.businessId, products.map((p) => p._id));
    let data = products.map((p) => ({ ...p.toJSON(), stockQuantity: totals.get(String(p._id)) || 0 }));
    if (req.query.lowStock === 'true') {
      data = data.filter((p) => p.trackStock && p.stockQuantity <= p.lowStockThreshold);
    }
    const page = Math.max(1, parseInt(req.query.page, 10) || 1);
    const limit = Math.min(500, Math.max(1, parseInt(req.query.limit, 10) || 100));
    res.json({ data: data.slice((page - 1) * limit, page * limit), total: data.length, page, limit });
  }));

  registerCrud(t, '/products', M.Product, productFields, {
    required: ['name'], beforeSave: normalizeProduct, searchFields: ['name', 'sku', 'barcode'],
  });

  /* ----- inventory ----- */
  t.get('/inventory', anyRole, h(async (req, res) => {
    const filter = { businessId: req.businessId };
    if (req.query.storeId && isId(req.query.storeId)) { filter.locationType = 'store'; filter.locationId = req.query.storeId; }
    if (req.query.warehouseId && isId(req.query.warehouseId)) { filter.locationType = 'warehouse'; filter.locationId = req.query.warehouseId; }
    if (req.query.locationId && isId(req.query.locationId)) filter.locationId = req.query.locationId;
    const levels = await M.StockLevel.find(filter);
    const products = await M.Product.find({ _id: { $in: levels.map((l) => l.productId) }, businessId: req.businessId });
    const byId = new Map(products.map((p) => [String(p._id), p]));
    const data = levels
      .filter((l) => byId.has(String(l.productId)))
      .map((l) => ({
        product: byId.get(String(l.productId)), quantity: l.quantity,
        locationType: l.locationType, locationId: String(l.locationId),
      }));
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));

  t.get('/inventory/low-stock', anyRole, h(async (req, res) => {
    const data = await lowStockList(req.businessId);
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));

  t.get('/inventory/movements', adminManager, h(async (req, res) => {
    const filter = { businessId: req.businessId };
    if (req.query.productId && isId(req.query.productId)) filter.productId = req.query.productId;
    await listResponse(req, res, M.StockMovement, filter);
  }));

  async function resolveLocation(req, locationType, locationId) {
    if (!['store', 'warehouse'].includes(locationType) || !isId(locationId)) {
      throw badRequest('locationType (store|warehouse) and a valid locationId are required');
    }
    const Model = locationType === 'store' ? M.Store : M.Warehouse;
    const doc = await Model.findOne({ _id: locationId, businessId: req.businessId });
    if (!doc) throw notFound(`${locationType} not found`);
    return doc;
  }

  t.post('/inventory/adjustments', adminManager, h(async (req, res) => {
    const { productId, locationType, locationId, quantityDelta, reason } = req.body || {};
    if (!isId(productId)) throw badRequest('productId is required');
    if (quantityDelta === undefined || Number.isNaN(Number(quantityDelta)) || Number(quantityDelta) === 0) {
      throw badRequest('quantityDelta must be a non-zero number');
    }
    const product = await M.Product.findOne({ _id: productId, businessId: req.businessId });
    if (!product) throw notFound('Product not found');
    await resolveLocation(req, locationType, locationId);
    const level = await adjustStock({
      businessId: req.businessId, productId, locationType, locationId,
      delta: Number(quantityDelta), type: 'adjustment', reason: reason || '',
    });
    res.status(201).json({ data: { product, quantity: level.quantity, locationType, locationId } });
  }));

  t.post('/inventory/transfers', adminManager, h(async (req, res) => {
    const { productId, fromType, fromId, toType, toId, qty } = req.body || {};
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
    res.status(201).json({ data: { product, quantity: dest.quantity, locationType: toType, locationId: toId } });
  }));

  /* ----- parties ----- */
  registerCrud(t, '/customers', M.Customer,
    ['name', 'phone', 'email', 'address', 'companyName', 'city', 'nid', 'imageUrl', 'creditLimit', 'openingBalance', 'advanceBalance', 'assignedStaffId', 'artisanChargeType', 'chargeRate', 'note', 'isActive'],
    { required: ['name'], searchFields: ['name', 'phone', 'email'] });
  registerCrud(t, '/suppliers', M.Supplier,
    ['name', 'phone', 'email', 'address', 'companyName', 'city', 'nid', 'imageUrl', 'openingBalance', 'advanceBalance', 'assignedStaffId', 'artisanChargeType', 'chargeRate', 'note', 'isActive'],
    { required: ['name'], readRoles: adminManager, searchFields: ['name', 'phone', 'email'] });

  async function getParty(req, kind) {
    const Model = kind === 'customer' ? M.Customer : M.Supplier;
    if (!isId(req.params.id)) throw notFound(`${kind} not found`);
    const party = await Model.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!party) throw notFound(`${kind} not found`);
    return party;
  }

  t.get('/customers/:id/ledger', anyRole, h(async (req, res) => {
    const customer = await getParty(req, 'customer');
    res.json({ data: { customer, ...(await customerLedger(req.businessId, customer)) } });
  }));
  t.get('/suppliers/:id/ledger', adminManager, h(async (req, res) => {
    const supplier = await getParty(req, 'supplier');
    res.json({ data: { supplier, ...(await supplierLedger(req.businessId, supplier)) } });
  }));

  // Cashiers may record due (baki) payments from customers.
  t.post('/customers/:id/payments', anyRole, h(async (req, res) => {
    const customer = await getParty(req, 'customer');
    const { amount, method, note } = req.body || {};
    if (!(Number(amount) > 0)) throw badRequest('A positive amount is required');
    const payment = await M.PartyPayment.create({
      businessId: req.businessId, partyType: 'customer', partyId: customer._id,
      amount: round2(amount), method: method || 'cash', note: note || '',
      accountId: req.body.accountId && isId(req.body.accountId) ? req.body.accountId : null,
      reference: req.body.reference || '', entryBy: req.userId,
      kind: req.body.kind || 'collection', date: req.body.date || undefined,
    });
    await recordAccountTxn(req, { accountId: payment.accountId, direction: 'in', amount: payment.amount,
      type: 'due_collection', refId: payment._id, partyId: customer._id, reference: payment.reference,
      note: note || `Due collection from ${customer.name}` });
    const { balance } = await customerLedger(req.businessId, customer);
    res.status(201).json({ data: { payment, balance } });
  }));
  t.post('/suppliers/:id/payments', adminManager, h(async (req, res) => {
    const supplier = await getParty(req, 'supplier');
    const { amount, method, note } = req.body || {};
    if (!(Number(amount) > 0)) throw badRequest('A positive amount is required');
    const payment = await M.PartyPayment.create({
      businessId: req.businessId, partyType: 'supplier', partyId: supplier._id,
      amount: round2(amount), method: method || 'cash', note: note || '',
      accountId: req.body.accountId && isId(req.body.accountId) ? req.body.accountId : null,
      reference: req.body.reference || '', entryBy: req.userId, date: req.body.date || undefined,
    });
    await recordAccountTxn(req, { accountId: payment.accountId, direction: 'out', amount: payment.amount,
      type: 'supplier_payment', refId: payment._id, partyId: supplier._id, reference: payment.reference,
      note: note || `Payment to ${supplier.name}` });
    const { balance } = await supplierLedger(req.businessId, supplier);
    res.status(201).json({ data: { payment, balance } });
  }));

  t.get('/dues', adminManager, h(async (req, res) => {
    res.json({ data: await duesSummary(req.businessId) });
  }));

  t.post('/customers/:id/remind', anyRole, h(async (req, res) => {
    const customer = await getParty(req, 'customer');
    const { balance } = await customerLedger(req.businessId, customer);
    const message = `Assalam-o-Alaikum ${customer.name}, aap ke ${req.business.name} par Rs ${balance.toFixed(2)} baki hain. Baraye meharbani adaigi kar dein. Shukriya!`;
    const digits = String(customer.phone || '').replace(/\D/g, '');
    const waLink = digits ? `https://wa.me/${digits}?text=${encodeURIComponent(message)}` : null;
    res.json({ data: { reminder: { channel: 'whatsapp', message, waLink, balance } } });
  }));

  /* ----- sales / POS ----- */

  function normalizePayments(payments, total) {
    let list = Array.isArray(payments) && payments.length
      ? payments.map((p) => {
          if (!PAYMENT_METHODS.includes(p.method)) throw badRequest(`Invalid payment method: ${p.method}`);
          if (!(Number(p.amount) >= 0)) throw badRequest('Payment amount must be non-negative');
          return { method: p.method, amount: round2(p.amount), accountId: p.accountId && isId(p.accountId) ? p.accountId : null, reference: p.reference || '' };
        })
      : [{ method: 'cash', amount: total }];
    const tendered = round2(list.filter((p) => p.method !== 'due').reduce((a, p) => a + p.amount, 0));
    const paid = Math.min(tendered, total);
    const change = round2(Math.max(0, tendered - total));
    if (change > 0) {
      // Trim the recorded payments to the bill total; the excess is change handed back.
      let excess = change;
      for (let i = list.length - 1; i >= 0 && excess > 0; i -= 1) {
        if (list[i].method === 'due') continue;
        const cut = Math.min(list[i].amount, excess);
        list[i].amount = round2(list[i].amount - cut);
        excess = round2(excess - cut);
      }
      list = list.filter((p) => p.amount > 0 || p.method === 'due');
    }
    return { payments: list, paid: round2(paid), due: round2(Math.max(0, total - paid)), change };
  }

  async function loadProducts(req, items) {
    if (!Array.isArray(items) || !items.length) throw badRequest('items array is required');
    const ids = items.map((i) => i.productId);
    if (ids.some((id) => !isId(id))) throw badRequest('Every item needs a valid productId');
    const products = await M.Product.find({ _id: { $in: ids }, businessId: req.businessId });
    const byId = new Map(products.map((p) => [String(p._id), p]));
    for (const item of items) {
      if (!byId.has(String(item.productId))) throw notFound(`Product not found: ${item.productId}`);
      if (!(Number(item.qty) > 0)) throw badRequest('Item qty must be positive');
    }
    return byId;
  }

  async function assertStock(req, items, byId, locationType, locationId) {
    const wanted = new Map();
    for (const item of items) {
      const product = byId.get(String(item.productId));
      if (!product.trackStock) continue;
      wanted.set(String(item.productId), round3((wanted.get(String(item.productId)) || 0) + Number(item.qty)));
    }
    for (const [productId, qty] of wanted) {
      const available = locationId ? await stockAt(req.businessId, productId, locationType, locationId) : 0;
      if (available < qty - 1e-9) {
        const product = byId.get(productId);
        throw new ApiError(400, 'INSUFFICIENT_STOCK',
          `Insufficient stock for ${product.name}: ${available} available, ${qty} requested`);
      }
    }
  }

  async function createSale(req, body) {
    body = body || {};
    // Offline-sync idempotency: a replayed sale returns the original, no double deduction.
    if (body.offlineId) {
      const existing = await M.Sale.findOne({ businessId: req.businessId, offlineId: String(body.offlineId) });
      if (existing) return { sale: existing, replay: true };
    }
    const byId = await loadProducts(req, body.items);
    let store = null;
    if (body.storeId) {
      if (!isId(body.storeId)) throw badRequest('storeId must be a valid id');
      store = await M.Store.findOne({ _id: body.storeId, businessId: req.businessId });
      if (!store) throw notFound('Store not found');
    } else {
      store = await defaultStore(req.businessId);
    }
    let customer = null;
    if (body.customerId) {
      if (!isId(body.customerId)) throw badRequest('customerId must be a valid id');
      customer = await M.Customer.findOne({ _id: body.customerId, businessId: req.businessId });
      if (!customer) throw notFound('Customer not found');
    }
    let party = null;
    if (body.partyId) {
      if (!isId(body.partyId)) throw badRequest('partyId must be a valid id');
      party = await M.Party.findOne({ _id: body.partyId, businessId: req.businessId });
      if (!party) throw notFound('Party not found');
    }
    const priceType = ['sale', 'dealer', 'wholesale', 'online'].includes(body.priceType) ? body.priceType : 'sale';

    const items = body.items.map((item) => {
      const product = byId.get(String(item.productId));
      const qty = round3(item.qty);
      const priceByType = { sale: product.salePrice, dealer: product.dealerPrice || product.salePrice,
        wholesale: product.wholesalePrice || product.salePrice, online: product.onlinePrice || product.salePrice };
      const rate = item.rate !== undefined ? Number(item.rate) : priceByType[priceType];
      if (!(rate >= 0)) throw badRequest('Item rate must be non-negative');
      const discount = round2((item.discount || 0) + (qty * rate * (Number(item.discountPercent) || 0)) / 100);
      // salePrice is per KG for sell-by-weight products, so qty(kg) * rate just works.
      const amount = round2(qty * rate - discount);
      return {
        productId: product._id, name: product.name, qty,
        unitType: product.sellByWeight ? 'kg' : product.unitType,
        sellByWeight: product.sellByWeight,
        rate, costPrice: product.costPrice, discount,
        discountPercent: Number(item.discountPercent) || 0,
        variantId: item.variantId || '', serialNumber: item.serialNumber || '', amount,
      };
    });
    const subtotal = round2(items.reduce((a, i) => a + i.qty * i.rate, 0));
    const itemDiscounts = round2(items.reduce((a, i) => a + i.discount, 0));
    const discountPercent = Number(body.discountPercent) || 0;
    const discountAmount = round2((Number(body.discountAmount ?? body.discount) || 0)
      + ((subtotal - itemDiscounts) * discountPercent) / 100);
    const discount = round2(itemDiscounts + discountAmount);
    if (discount > subtotal) throw badRequest('Discount exceeds subtotal');
    const extraCharges = Array.isArray(body.extraCharges)
      ? body.extraCharges.map((c) => ({ title: String(c.title || 'Extra'), amount: round2(c.amount || 0) })) : [];
    const extraChargesTotal = round2(extraCharges.reduce((a, c) => a + c.amount, 0)
      + (Number(body.extraChargesTotal) || 0));
    const taxRateBps = body.taxRateBps !== undefined ? Number(body.taxRateBps)
      : (body.taxRatePercent !== undefined ? Number(body.taxRatePercent) * 100 : (req.business.taxRateBps || 0));
    const taxInclusive = body.taxInclusive === true || body.taxType === 'inclusive';
    const taxable = subtotal - discount + extraChargesTotal;
    const tax = taxInclusive
      ? round2(taxable - taxable / (1 + taxRateBps / 10000))
      : round2((taxable * taxRateBps) / 10000);
    const total = round2(taxInclusive ? taxable : taxable + tax);
    if (store) await assertStock(req, body.items, byId, 'store', store._id);
    else if (items.some((i) => byId.get(String(i.productId)).trackStock)) {
      throw badRequest('No store exists to deduct stock from; create a store first');
    }

    const { payments, paid, due, change } = normalizePayments(body.payments, total);
    if (due > 0 && !customer && !party) throw badRequest('A customer or party is required for a due (baki) sale');

    const business = await M.Business.findByIdAndUpdate(
      req.businessId, { $inc: { invoiceSeq: 1 } }, { returnDocument: 'after' },
    );
    const invoiceNo = `${business.invoicePrefix || 'INV'}-${String(business.invoiceSeq).padStart(4, '0')}`;

    let sale;
    try {
      sale = await M.Sale.create({
        businessId: req.businessId, storeId: store ? store._id : null,
        customerId: customer ? customer._id : null, partyId: party ? party._id : null,
        walkInName: body.walkInName || '', walkInPhone: body.walkInPhone || '',
        invoiceNo, items, subtotal, discount, discountPercent, discountAmount,
        extraCharges, extraChargesTotal, tax, taxRateBps, total, paid, due, change, payments,
        assignedStaffId: body.assignedStaffId && isId(body.assignedStaffId) ? body.assignedStaffId : null,
        entryBy: req.userId, priceType,
        dueDate: body.dueDate || null, date: body.date || undefined,
        note: body.note || '', offlineId: body.offlineId ? String(body.offlineId) : undefined,
      });
    } catch (err) {
      if (err.code === 11000 && body.offlineId) { // concurrent replay of same offline sale
        const existing = await M.Sale.findOne({ businessId: req.businessId, offlineId: String(body.offlineId) });
        if (existing) return { sale: existing, replay: true };
      }
      throw err;
    }
    if (store) {
      for (const item of items) {
        if (!byId.get(String(item.productId)).trackStock) continue;
        await adjustStock({
          businessId: req.businessId, productId: item.productId, locationType: 'store',
          locationId: store._id, delta: -item.qty, type: 'sale', reason: invoiceNo, refId: sale._id,
        });
      }
    }
    for (const pay of payments) {
      if (pay.method !== 'due' && pay.amount > 0) {
        await recordAccountTxn(req, {
          accountId: pay.accountId, direction: 'in', amount: pay.amount, type: 'sale',
          reference: invoiceNo, refId: sale._id, partyId: sale.customerId || sale.partyId,
          note: `Sale ${invoiceNo} (${pay.method})`,
        });
      }
    }
    return { sale };
  }

  t.post('/sales', anyRole, h(async (req, res) => {
    const { sale, replay } = await createSale(req, req.body);
    res.status(replay ? 200 : 201).json({ data: sale });
  }));

  t.get('/sales', anyRole, h(async (req, res) => {
    const filter = { businessId: req.businessId };
    const range = dateRange(req);
    if (range) filter.date = range;
    if (req.query.customerId && isId(req.query.customerId)) filter.customerId = req.query.customerId;
    if (req.query.storeId && isId(req.query.storeId)) filter.storeId = req.query.storeId;
    if (req.query.partyId && isId(req.query.partyId)) filter.partyId = req.query.partyId;
    if (req.query.status) filter.status = req.query.status;
    if (req.query.search) filter.invoiceNo = new RegExp(escapeRegex(req.query.search), 'i');
    await listResponse(req, res, M.Sale, filter, { date: -1 });
  }));

  async function getSale(req) {
    if (!isId(req.params.id)) throw notFound('Sale not found');
    const sale = await M.Sale.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!sale) throw notFound('Sale not found');
    return sale;
  }

  t.get('/sales/:id', anyRole, h(async (req, res, next) => {
    if (req.params.id === 'drafts') return next(); // /sales/drafts registered in phase1
    res.json({ data: await getSale(req) });
  }));

  t.get('/sales/:id/receipt', anyRole, h(async (req, res) => {
    const sale = await getSale(req);
    const customer = sale.customerId ? await M.Customer.findById(sale.customerId) : null;
    const items = sale.items.map((i) => ({
      name: i.name, qty: i.qty, unitType: i.unitType, rate: i.rate, amount: i.amount,
      weightLabel: i.unitType === 'kg' ? weightLabel(i.qty) : null,
    }));
    const business = {
      id: String(req.business._id), name: req.business.name,
      address: req.business.address, phone: req.business.phone, currency: req.business.currency,
    };
    const receipt = {
      business, invoiceNo: sale.invoiceNo, date: sale.date, items,
      subtotal: sale.subtotal, tax: sale.tax, discount: sale.discount,
      total: sale.total, paid: sale.paid, due: sale.due,
      customerName: customer ? customer.name : null,
    };
    receipt.text = receiptText({ ...receipt, customerName: receipt.customerName });
    res.json({ data: { receipt } });
  }));

  async function processReturn(req, kind) {
    const isSale = kind === 'sale';
    const Model = isSale ? M.Sale : M.Purchase;
    if (!isId(req.params.id)) throw notFound(`${kind} not found`);
    const doc = await Model.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!doc) throw notFound(`${kind} not found`);
    const { items, reason } = req.body || {};
    if (!Array.isArray(items) || !items.length) throw badRequest('items array is required');
    const prior = await M.ReturnDoc.find({ businessId: req.businessId, kind, refId: doc._id });
    const returnedSoFar = new Map();
    for (const r of prior) {
      for (const i of r.items) {
        returnedSoFar.set(String(i.productId), round3((returnedSoFar.get(String(i.productId)) || 0) + i.qty));
      }
    }
    const returnItems = items.map((item) => {
      const line = doc.items.find((i) => String(i.productId) === String(item.productId));
      if (!line) throw badRequest(`Product ${item.productId} was not part of this ${kind}`);
      const qty = round3(item.qty);
      if (!(qty > 0)) throw badRequest('Return qty must be positive');
      const already = returnedSoFar.get(String(item.productId)) || 0;
      if (qty > round3(line.qty - already) + 1e-9) {
        throw badRequest(`Cannot return ${qty} of ${line.name}; only ${round3(line.qty - already)} remaining`);
      }
      const rate = isSale ? line.rate : line.costPrice;
      // Refund proportionally to what was actually charged (after line discount).
      const unitAmount = line.qty ? line.amount / line.qty : rate;
      return {
        productId: line.productId, name: line.name, qty, rate,
        costPrice: line.costPrice, amount: round2(unitAmount * qty),
      };
    });
    const total = round2(returnItems.reduce((a, i) => a + i.amount, 0));
    const returnDoc = await M.ReturnDoc.create({
      businessId: req.businessId, kind, refId: doc._id,
      partyId: isSale ? doc.customerId : doc.supplierId,
      items: returnItems, total, reason: reason || '',
    });
    const locationType = isSale ? 'store' : doc.locationType;
    const locationId = isSale ? doc.storeId : doc.locationId;
    if (locationId) {
      for (const item of returnItems) {
        const product = await M.Product.findOne({ _id: item.productId, businessId: req.businessId });
        if (product && !product.trackStock) continue;
        await adjustStock({
          businessId: req.businessId, productId: item.productId, locationType, locationId,
          delta: isSale ? item.qty : -item.qty, type: 'return',
          reason: `${kind} return${reason ? ': ' + reason : ''}`, refId: returnDoc._id,
        });
      }
    }
    doc.returnedTotal = round2((doc.returnedTotal || 0) + total);
    if (isSale) {
      doc.status = doc.returnedTotal >= doc.total - 0.005 ? 'returned' : 'partially_returned';
    }
    await doc.save();
    return { returnDoc, doc };
  }

  t.post('/sales/:id/return', adminManager, h(async (req, res) => {
    const { returnDoc, doc } = await processReturn(req, 'sale');
    res.status(201).json({ data: { return: returnDoc, sale: doc } });
  }));

  /* ----- purchases & purchase orders ----- */

  async function createPurchase(req, { supplierId, locationType, locationId, items, payments, note, purchaseOrderId, partyId, discount, discountPercent, extraCharges, taxRateBps, assignedStaffId, dueDate, date }) {
    const byId = await loadProducts(req, items);
    const lines = items.map((item) => {
      const product = byId.get(String(item.productId));
      const qty = round3(item.qty);
      const costPrice = item.costPrice !== undefined ? Number(item.costPrice) : product.costPrice;
      if (!(costPrice >= 0)) throw badRequest('costPrice must be non-negative');
      return {
        productId: product._id, name: product.name, qty,
        unitType: product.sellByWeight ? 'kg' : product.unitType,
        sellByWeight: product.sellByWeight, costPrice, amount: round2(qty * costPrice),
      };
    });
    const subtotal = round2(lines.reduce((a, i) => a + i.amount, 0));
    const charges = Array.isArray(extraCharges)
      ? extraCharges.map((c) => ({ title: String(c.title || 'Extra'), amount: round2(c.amount || 0) })) : [];
    const extraChargesTotal = round2(charges.reduce((a, c) => a + c.amount, 0));
    const discountTotal = round2((Number(discount) || 0) + (subtotal * (Number(discountPercent) || 0)) / 100);
    const tax = round2(((subtotal - discountTotal) * (Number(taxRateBps) || 0)) / 10000);
    const total = round2(subtotal - discountTotal + extraChargesTotal + tax);
    const norm = normalizePayments(payments, total);
    const bizDoc = await M.Business.findByIdAndUpdate(
      req.businessId, { $inc: { purchaseInvoiceSeq: 1 } }, { returnDocument: 'after' },
    );
    const invoiceNo = `${(bizDoc && bizDoc.purchaseInvoicePrefix) || 'PUR'}-${String(bizDoc ? bizDoc.purchaseInvoiceSeq : 1).padStart(4, '0')}`;
    const purchase = await M.Purchase.create({
      businessId: req.businessId, supplierId: supplierId || null, partyId: partyId || null, invoiceNo,
      locationType, locationId,
      storeId: locationType === 'store' ? locationId : null,
      warehouseId: locationType === 'warehouse' ? locationId : null,
      items: lines, subtotal, discount: discountTotal, discountPercent: Number(discountPercent) || 0,
      extraCharges: charges, extraChargesTotal, tax, total, paid: norm.paid, due: norm.due,
      assignedStaffId: assignedStaffId && isId(assignedStaffId) ? assignedStaffId : null,
      entryBy: req.userId, dueDate: dueDate || null, date: date || undefined,
      payments: norm.payments, note: note || '', purchaseOrderId: purchaseOrderId || null,
    });
    for (const pay of norm.payments) {
      if (pay.method !== 'due' && pay.amount > 0) {
        await recordAccountTxn(req, { accountId: pay.accountId, direction: 'out', amount: pay.amount,
          type: 'purchase', reference: invoiceNo, refId: purchase._id,
          partyId: supplierId || partyId || null, note: `Purchase ${invoiceNo} (${pay.method})` });
      }
    }
    for (const line of lines) {
      if (!byId.get(String(line.productId)).trackStock) continue;
      await adjustStock({
        businessId: req.businessId, productId: line.productId, locationType, locationId,
        delta: line.qty, type: 'purchase', reason: 'Purchase', refId: purchase._id,
      });
    }
    return purchase;
  }

  t.post('/purchases', adminManager, h(async (req, res) => {
    const body = req.body || {};
    let locationType; let locationId;
    if (body.warehouseId) { locationType = 'warehouse'; locationId = body.warehouseId; }
    else if (body.storeId) { locationType = 'store'; locationId = body.storeId; }
    else {
      const store = await defaultStore(req.businessId);
      if (!store) throw badRequest('storeId or warehouseId is required (no default store exists)');
      locationType = 'store'; locationId = store._id;
    }
    await resolveLocation(req, locationType, locationId);
    let supplierId = null;
    if (body.supplierId) {
      if (!isId(body.supplierId)) throw badRequest('supplierId must be a valid id');
      const supplier = await M.Supplier.findOne({ _id: body.supplierId, businessId: req.businessId });
      if (!supplier) throw notFound('Supplier not found');
      supplierId = supplier._id;
    }
    let partyId = null;
    if (body.partyId) {
      if (!isId(body.partyId)) throw badRequest('partyId must be a valid id');
      const party = await M.Party.findOne({ _id: body.partyId, businessId: req.businessId });
      if (!party) throw notFound('Party not found');
      partyId = party._id;
    }
    const purchase = await createPurchase(req, {
      supplierId, partyId, locationType, locationId, items: body.items,
      payments: body.payments, note: body.note, discount: body.discount,
      discountPercent: body.discountPercent, extraCharges: body.extraCharges,
      taxRateBps: body.taxRateBps, assignedStaffId: body.assignedStaffId,
      dueDate: body.dueDate, date: body.date,
    });
    res.status(201).json({ data: purchase });
  }));

  t.get('/purchases', adminManager, h(async (req, res) => {
    const filter = { businessId: req.businessId };
    const range = dateRange(req);
    if (range) filter.date = range;
    if (req.query.supplierId && isId(req.query.supplierId)) filter.supplierId = req.query.supplierId;
    await listResponse(req, res, M.Purchase, filter, { date: -1 });
  }));

  t.get('/purchases/:id', adminManager, h(async (req, res) => {
    if (!isId(req.params.id)) throw notFound('Purchase not found');
    const purchase = await M.Purchase.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!purchase) throw notFound('Purchase not found');
    res.json({ data: purchase });
  }));

  t.post('/purchases/:id/return', adminManager, h(async (req, res) => {
    const { returnDoc, doc } = await processReturn(req, 'purchase');
    res.status(201).json({ data: { return: returnDoc, purchase: doc } });
  }));

  const poFields = ['supplierId', 'items', 'status', 'expectedDate', 'note'];
  const normalizePo = async (req, data) => {
    if (data.items !== undefined) {
      const byId = await loadProducts(req, data.items);
      data.items = data.items.map((item) => {
        const product = byId.get(String(item.productId));
        const qty = round3(item.qty);
        const costPrice = item.costPrice !== undefined ? Number(item.costPrice) : product.costPrice;
        return {
          productId: product._id, name: product.name, qty,
          unitType: product.sellByWeight ? 'kg' : product.unitType,
          sellByWeight: product.sellByWeight, costPrice, amount: round2(qty * costPrice),
        };
      });
      data.total = round2(data.items.reduce((a, i) => a + i.amount, 0));
    }
  };
  // Receive must be registered before generic CRUD's PATCH /:id would swallow nothing
  // (different path shape), but keep it explicit and first for clarity.
  t.post('/purchase-orders/:id/receive', adminManager, h(async (req, res) => {
    if (!isId(req.params.id)) throw notFound('Purchase order not found');
    const po = await M.PurchaseOrder.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!po) throw notFound('Purchase order not found');
    if (po.status === 'received') throw badRequest('Purchase order has already been received');
    if (po.status === 'cancelled') throw badRequest('A cancelled purchase order cannot be received');
    let locationType = 'store'; let locationId = (req.body || {}).storeId;
    if ((req.body || {}).warehouseId) { locationType = 'warehouse'; locationId = req.body.warehouseId; }
    if (!locationId) {
      const store = await defaultStore(req.businessId);
      if (!store) throw badRequest('storeId is required (no default store exists)');
      locationId = store._id;
    }
    await resolveLocation(req, locationType, locationId);
    const purchase = await createPurchase(req, {
      supplierId: po.supplierId, locationType, locationId,
      items: po.items.map((i) => ({ productId: String(i.productId), qty: i.qty, costPrice: i.costPrice })),
      payments: (req.body || {}).payments || [{ method: 'due', amount: po.total }],
      note: `Received from purchase order ${po._id}`, purchaseOrderId: po._id,
    });
    po.status = 'received';
    po.purchaseId = purchase._id;
    await po.save();
    res.status(201).json({ data: { purchaseOrder: po, purchase } });
  }));
  registerCrud(t, '/purchase-orders', M.PurchaseOrder, poFields, {
    readRoles: adminManager, beforeSave: normalizePo,
  });

  /* ----- expenses ----- */
  registerCrud(t, '/expenses', M.Expense,
    ['title', 'category', 'categoryId', 'amount', 'date', 'method', 'note', 'purpose', 'accountId', 'reference'], {
      required: ['title', 'amount'], readRoles: adminManager, searchFields: ['title', 'category'],
      beforeSave: (req, data) => { data.entryBy = req.userId; },
      afterCreate: async (req, doc) => {
        await recordAccountTxn(req, { accountId: doc.accountId, direction: 'out', amount: doc.amount,
          type: 'expense', category: doc.category, reference: doc.reference, refId: doc._id,
          note: doc.title, date: doc.date });
      },
    });

  /* ----- reports ----- */

  async function periodData(req) {
    const range = dateRange(req);
    const saleFilter = { businessId: req.businessId };
    const purchaseFilter = { businessId: req.businessId };
    const expenseFilter = { businessId: req.businessId };
    const returnFilter = { businessId: req.businessId };
    if (range) {
      saleFilter.date = range; purchaseFilter.date = range;
      expenseFilter.date = range; returnFilter.date = range;
    }
    const [sales, purchases, expenses, returns] = await Promise.all([
      M.Sale.find(saleFilter), M.Purchase.find(purchaseFilter),
      M.Expense.find(expenseFilter), M.ReturnDoc.find(returnFilter),
    ]);
    const saleReturns = returns.filter((r) => r.kind === 'sale');
    const purchaseReturns = returns.filter((r) => r.kind === 'purchase');
    const revenue = round2(sales.reduce((a, s) => a + s.total, 0) - saleReturns.reduce((a, r) => a + r.total, 0));
    const cogs = round2(
      sales.reduce((a, s) => a + s.items.reduce((x, i) => x + i.qty * (i.costPrice || 0), 0), 0)
      - saleReturns.reduce((a, r) => a + r.items.reduce((x, i) => x + i.qty * (i.costPrice || 0), 0), 0),
    );
    return {
      sales, purchases, expenses, saleReturns, purchaseReturns, revenue, cogs,
      purchasesTotal: round2(purchases.reduce((a, p) => a + p.total, 0) - purchaseReturns.reduce((a, r) => a + r.total, 0)),
      expensesTotal: round2(expenses.reduce((a, e) => a + e.amount, 0)),
    };
  }

  t.get('/reports/summary', adminManager, h(async (req, res) => {
    const d = await periodData(req);
    const [dues, levels] = await Promise.all([
      duesSummary(req.businessId),
      M.StockLevel.find({ businessId: req.businessId }),
    ]);
    const products = await M.Product.find({ businessId: req.businessId });
    const costById = new Map(products.map((p) => [String(p._id), p.costPrice]));
    const stockValue = round2(levels.reduce(
      (a, l) => a + Math.max(0, l.quantity) * (costById.get(String(l.productId)) || 0), 0,
    ));
    const grossProfit = round2(d.revenue - d.cogs);
    res.json({
      data: {
        sales: d.revenue, purchases: d.purchasesTotal, expenses: d.expensesTotal,
        grossProfit, netProfit: round2(grossProfit - d.expensesTotal),
        duesReceivable: dues.totals.receivable, duesPayable: dues.totals.payable,
        stockValue,
      },
    });
  }));

  t.get('/reports/profit-loss', adminManager, h(async (req, res) => {
    const d = await periodData(req);
    const grossProfit = round2(d.revenue - d.cogs);
    res.json({
      data: {
        revenue: d.revenue, cogs: d.cogs, grossProfit,
        expenses: d.expensesTotal, netProfit: round2(grossProfit - d.expensesTotal),
      },
    });
  }));

  t.get('/reports/sales-trend', adminManager, h(async (req, res) => {
    const period = ['daily', 'weekly', 'monthly', 'yearly'].includes(req.query.period)
      ? req.query.period : 'daily';
    const range = dateRange(req);
    const filter = { businessId: req.businessId };
    if (range) filter.date = range;
    else {
      const days = { daily: 30, weekly: 84, monthly: 365, yearly: 1825 }[period];
      filter.date = { $gte: new Date(Date.now() - days * 24 * 3600 * 1000) };
    }
    const sales = await M.Sale.find(filter).sort({ date: 1 });
    const buckets = new Map();
    for (const sale of sales) {
      const d = new Date(sale.date);
      let label;
      if (period === 'daily') label = d.toISOString().slice(0, 10);
      else if (period === 'monthly') label = d.toISOString().slice(0, 7);
      else if (period === 'yearly') label = String(d.getUTCFullYear());
      else {
        const monday = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
        monday.setUTCDate(monday.getUTCDate() - ((monday.getUTCDay() + 6) % 7));
        label = monday.toISOString().slice(0, 10); // week starting (Monday)
      }
      const bucket = buckets.get(label) || { label, sales: 0, orders: 0 };
      bucket.sales = round2(bucket.sales + sale.total);
      bucket.orders += 1;
      buckets.set(label, bucket);
    }
    const data = [...buckets.values()].sort((a, b) => a.label.localeCompare(b.label));
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));

  t.get('/reports/top-products', adminManager, h(async (req, res) => {
    const d = await periodData(req);
    const byProduct = new Map();
    for (const sale of d.sales) {
      for (const item of sale.items) {
        const key = String(item.productId);
        const row = byProduct.get(key) || {
          productId: key, name: item.name, qty: 0, revenue: 0, orders: 0,
        };
        row.qty = round3(row.qty + item.qty);
        row.revenue = round2(row.revenue + item.amount);
        row.orders += 1;
        byProduct.set(key, row);
      }
    }
    const data = [...byProduct.values()].sort((a, b) => b.revenue - a.revenue).slice(0, 20);
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));

  t.get('/reports/low-stock', adminManager, h(async (req, res) => {
    const data = await lowStockList(req.businessId);
    res.json({ data, total: data.length, page: 1, limit: data.length || 100 });
  }));

  /* ----- insights (rule-based, labelled honestly) ----- */
  t.get('/insights', adminManager, h(async (req, res) => {
    const now = Date.now();
    const dayMs = 24 * 3600 * 1000;
    const sales = await M.Sale.find({
      businessId: req.businessId, date: { $gte: new Date(now - 28 * dayMs) },
    });
    const last28 = sales.reduce((a, s) => a + s.total, 0);
    const last7 = sales.filter((s) => s.date >= new Date(now - 7 * dayMs)).reduce((a, s) => a + s.total, 0);
    const prior7 = sales
      .filter((s) => s.date >= new Date(now - 14 * dayMs) && s.date < new Date(now - 7 * dayMs))
      .reduce((a, s) => a + s.total, 0);
    const forecast = {
      next7DaysSales: round2((last28 / 28) * 7),
      basis: 'Rule-based estimate (not ML): average daily sales over the last 28 days, projected over 7 days.',
    };
    const growth = {
      salesChangePct: prior7 > 0 ? round2(((last7 - prior7) / prior7) * 100) : (last7 > 0 ? 100 : 0),
      period: 'last 7 days vs previous 7 days',
    };

    const low = await lowStockList(req.businessId);
    const soldQty28 = new Map();
    for (const sale of sales) {
      for (const item of sale.items) {
        soldQty28.set(String(item.productId), (soldQty28.get(String(item.productId)) || 0) + item.qty);
      }
    }
    const restock = low.map(({ product, quantity, threshold }) => {
      const dailyUse = (soldQty28.get(String(product._id)) || 0) / 28;
      const suggestedQty = round3(Math.max(threshold * 2 - quantity, dailyUse * 14 - quantity, threshold || 1, 0));
      return {
        product, quantity, suggestedQty,
        reason: dailyUse > 0
          ? `Stock ${quantity} at/below threshold ${threshold}; sells ~${round3(dailyUse)}/day (28-day average), suggested covers ~2 weeks.`
          : `Stock ${quantity} at/below threshold ${threshold}; no sales in last 28 days, suggested tops up to twice the threshold.`,
      };
    });

    const perf = new Map();
    for (const sale of sales) {
      for (const item of sale.items) {
        const key = String(item.productId);
        const row = perf.get(key) || { productId: key, name: item.name, qtySold: 0, revenue: 0, profit: 0 };
        row.qtySold = round3(row.qtySold + item.qty);
        row.revenue = round2(row.revenue + item.amount);
        row.profit = round2(row.profit + item.amount - item.qty * (item.costPrice || 0));
        perf.set(key, row);
      }
    }
    const productPerformance = [...perf.values()].sort((a, b) => b.revenue - a.revenue).slice(0, 10);

    const byCustomer = new Map();
    for (const sale of sales) {
      if (!sale.customerId) continue;
      const key = String(sale.customerId);
      const row = byCustomer.get(key) || { customerId: key, orders: 0, totalSpent: 0, lastOrderAt: null };
      row.orders += 1;
      row.totalSpent = round2(row.totalSpent + sale.total);
      if (!row.lastOrderAt || sale.date > row.lastOrderAt) row.lastOrderAt = sale.date;
      byCustomer.set(key, row);
    }
    const customers = await M.Customer.find({ _id: { $in: [...byCustomer.keys()] }, businessId: req.businessId });
    const nameById = new Map(customers.map((c) => [String(c._id), c.name]));
    const customerTrends = [...byCustomer.values()]
      .map((r) => ({ ...r, name: nameById.get(r.customerId) || 'Unknown' }))
      .sort((a, b) => b.totalSpent - a.totalSpent).slice(0, 10);

    res.json({ data: { forecast, restock, productPerformance, customerTrends, growth } });
  }));

  /* ----- online store ----- */

  async function storeBySlug(slug) {
    const business = await M.Business.findOne({
      'onlineStore.slug': String(slug).toLowerCase(), 'onlineStore.enabled': true,
    });
    if (!business) throw notFound('Store not found');
    return business;
  }

  api.get('/public/store/:slug', h(async (req, res) => {
    const business = await storeBySlug(req.params.slug);
    const products = await M.Product.find({ businessId: business._id, onlineShop: { $ne: false }, isActive: { $ne: false } }).sort({ name: 1 });
    const totals = await totalStockMap(business._id, products.map((p) => p._id));
    res.json({
      data: {
        business: {
          id: String(business._id), name: business.name, currency: business.currency,
          slug: business.onlineStore.slug, tagline: business.onlineStore.tagline,
        },
        products: products.map((p) => ({
          id: String(p._id), name: p.name, salePrice: p.onlinePrice || p.salePrice,
          description: p.description, isFeatured: p.isFeatured, categoryId: p.categoryId ? String(p.categoryId) : null,
          sellByWeight: p.sellByWeight, unitType: p.unitType, imageUrl: p.imageUrl,
          inStock: !p.trackStock || (totals.get(String(p._id)) || 0) > 0,
        })),
      },
    });
  }));

  api.post('/public/store/:slug/orders', h(async (req, res) => {
    const business = await storeBySlug(req.params.slug);
    const { customerName, phone, address, items } = req.body || {};
    if (!customerName || !phone) throw badRequest('customerName and phone are required');
    // Reuse tenant-shaped helpers by faking the business scope on req.
    req.businessId = business._id;
    const byId = await loadProducts(req, items);
    const lines = items.map((item) => {
      const product = byId.get(String(item.productId));
      const qty = round3(item.qty);
      return {
        productId: product._id, name: product.name, qty,
        unitType: product.sellByWeight ? 'kg' : product.unitType,
        rate: product.salePrice, amount: round2(qty * product.salePrice),
      };
    });
    const subtotal = round2(lines.reduce((a, i) => a + i.amount, 0));
    let discount = 0; let promoCode = '';
    if (req.body.promoCode) {
      const promo = await M.PromoCode.findOne({
        businessId: business._id, code: String(req.body.promoCode).toUpperCase(), isActive: true,
      });
      if (!promo) throw badRequest('Invalid promo code');
      if (promo.expiresAt && promo.expiresAt < new Date()) throw badRequest('Promo code has expired');
      if (promo.usageLimit && promo.usedCount >= promo.usageLimit) throw badRequest('Promo code usage limit reached');
      if (subtotal < (promo.minOrderAmount || 0)) throw badRequest('Order amount is below the promo minimum');
      discount = round2(promo.discountAmount || (subtotal * (promo.discountPercent || 0)) / 100);
      if (promo.maxDiscount) discount = Math.min(discount, promo.maxDiscount);
      promoCode = promo.code;
      promo.usedCount += 1; await promo.save();
    }
    const deliveryCharge = round2(Number(req.body.deliveryCharge) || 0);
    const order = await M.OnlineOrder.create({
      businessId: business._id, customerName: String(customerName).trim(),
      phone: String(phone), address: address || '', items: lines,
      subtotal, discount, deliveryCharge, promoCode,
      customerEmail: req.body.customerEmail || '', city: req.body.city || '', note: req.body.note || '',
      total: round2(subtotal - discount + deliveryCharge),
      paymentMethod: req.body.paymentMethod || 'cod', status: 'pending',
    });
    res.status(201).json({ data: order });
  }));

  t.get('/online-orders', adminManager, h(async (req, res) => {
    const filter = { businessId: req.businessId };
    if (req.query.status) filter.status = req.query.status;
    await listResponse(req, res, M.OnlineOrder, filter);
  }));

  t.patch('/online-orders/:id', adminManager, h(async (req, res) => {
    if (!isId(req.params.id)) throw notFound('Online order not found');
    const { status } = req.body || {};
    if (status !== undefined && !['pending', 'confirmed', 'delivered', 'cancelled', 'shipped', 'returned'].includes(status)) {
      throw badRequest('A valid status is required');
    }
    const order = await M.OnlineOrder.findOne({ _id: req.params.id, businessId: req.businessId });
    if (!order) throw notFound('Online order not found');
    if (status === 'confirmed' && !order.stockDeducted) {
      const store = (req.body.storeId && isId(req.body.storeId)
        ? await M.Store.findOne({ _id: req.body.storeId, businessId: req.businessId })
        : null) || (await defaultStore(req.businessId));
      if (!store) throw badRequest('No store exists to deduct stock from');
      const byId = await loadProducts(req, order.items.map((i) => ({ productId: String(i.productId), qty: i.qty })));
      await assertStock(req, order.items, byId, 'store', store._id);
      for (const item of order.items) {
        if (!byId.get(String(item.productId)).trackStock) continue;
        await adjustStock({
          businessId: req.businessId, productId: item.productId, locationType: 'store',
          locationId: store._id, delta: -item.qty, type: 'online-order',
          reason: `Online order ${order._id}`, refId: order._id,
        });
      }
      order.storeId = store._id;
      order.stockDeducted = true;
    }
    if (status === 'cancelled' && order.stockDeducted && order.storeId) {
      for (const item of order.items) {
        const product = await M.Product.findOne({ _id: item.productId, businessId: req.businessId });
        if (product && !product.trackStock) continue;
        await adjustStock({
          businessId: req.businessId, productId: item.productId, locationType: 'store',
          locationId: order.storeId, delta: item.qty, type: 'online-order',
          reason: `Online order cancelled ${order._id}`, refId: order._id,
        });
      }
      order.stockDeducted = false;
    }
    if (status !== undefined) order.status = status;
    for (const f of ['paymentStatus', 'trackingNo', 'note', 'deliveryCharge']) {
      if (req.body[f] !== undefined) order[f] = req.body[f];
    }
    await order.save();
    res.json({ data: order });
  }));

  /* ----- notifications (generated from low stock + dues) ----- */

  async function syncNotifications(businessId) {
    const [low, dues] = await Promise.all([lowStockList(businessId), duesSummary(businessId)]);
    const wanted = new Map();
    for (const { product, quantity, threshold } of low) {
      wanted.set(`low_stock:${product._id}`, {
        type: 'low_stock', refId: product._id,
        title: 'Low stock',
        message: `${product.name} is low: ${quantity} ${product.unitType === 'kg' ? 'kg' : 'units'} left (threshold ${threshold}).`,
      });
    }
    for (const { customer, balance } of dues.receivables) {
      wanted.set(`customer_due:${customer._id}`, {
        type: 'customer_due', refId: customer._id,
        title: 'Customer due (baki)',
        message: `${customer.name} owes Rs ${balance.toFixed(2)}.`,
      });
    }
    for (const { supplier, balance } of dues.payables) {
      wanted.set(`supplier_due:${supplier._id}`, {
        type: 'supplier_due', refId: supplier._id,
        title: 'Supplier payable',
        message: `You owe ${supplier.name} Rs ${balance.toFixed(2)}.`,
      });
    }
    for (const [dedupeKey, fields] of wanted) {
      await M.Notification.findOneAndUpdate(
        { businessId, dedupeKey },
        { $set: { ...fields, businessId, dedupeKey }, $setOnInsert: { read: false } },
        { upsert: true },
      );
    }
    await M.Notification.deleteMany({ businessId, dedupeKey: { $nin: [...wanted.keys()] } });
  }

  t.get('/notifications', anyRole, h(async (req, res) => {
    await syncNotifications(req.businessId);
    const filter = { businessId: req.businessId };
    if (req.query.unread === 'true') filter.read = false;
    await listResponse(req, res, M.Notification, filter);
  }));

  t.patch('/notifications/:id/read', anyRole, h(async (req, res) => {
    if (!isId(req.params.id)) throw notFound('Notification not found');
    const notification = await M.Notification.findOneAndUpdate(
      { _id: req.params.id, businessId: req.businessId }, { read: true }, { returnDocument: 'after' },
    );
    if (!notification) throw notFound('Notification not found');
    res.json({ data: notification });
  }));

  /* ----- Phase 1 modules (parties/accounts/HRM/reports/shop/settings/...) ----- */
  registerPhase1(t, {
    M, adminManager, anyRole, requireRole, requirePermission, isId,
    adjustStock, stockAt, totalStockMap, lowStockList, defaultStore, resolveLocation,
    loadProducts, assertStock, createSale, createPurchase, duesSummary,
    customerLedger, supplierLedger, periodData, publicUser,
  });

  /* ----- static Flutter web build + SPA fallback ----- */
  const publicDir = options.publicDir || path.join(__dirname, '..', 'public');
  if (fs.existsSync(publicDir)) app.use(express.static(publicDir));
  app.use((req, res, next) => {
    if (req.method !== 'GET' || req.path.startsWith('/api/') || req.path === '/health') return next();
    const indexFile = path.join(publicDir, 'index.html');
    if (fs.existsSync(indexFile)) return res.sendFile(indexFile, { dotfiles: 'allow' });
    return next();
  });

  /* ----- 404 + error handling ----- */
  app.use((_req, _res, next) => next(notFound('Route not found')));
  // eslint-disable-next-line no-unused-vars
  app.use((err, _req, res, _next) => {
    if (err instanceof ApiError) {
      return res.status(err.status).json({ error: { code: err.code, message: err.message, details: err.details } });
    }
    if (err.name === 'ValidationError') {
      return res.status(400).json({ error: { code: 'VALIDATION_ERROR', message: err.message } });
    }
    if (err.code === 11000) {
      return res.status(409).json({ error: { code: 'DUPLICATE', message: 'A record with these unique fields already exists' } });
    }
    if (err.type === 'entity.parse.failed') {
      return res.status(400).json({ error: { code: 'VALIDATION_ERROR', message: 'Request body is not valid JSON' } });
    }
    console.error(err);
    return res.status(500).json({ error: { code: 'INTERNAL_ERROR', message: 'Something went wrong' } });
  });

  return app;
}

module.exports = { createApp };
