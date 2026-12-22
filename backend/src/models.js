'use strict';
const mongoose = require('mongoose');
const { Schema } = mongoose;

const opts = {
  timestamps: true,
  toJSON: {
    virtuals: true,
    transform(_doc, ret) {
      ret.id = String(ret._id);
      delete ret._id;
      delete ret.__v;
      delete ret.passwordHash;
      delete ret.appLockPinHash;
      return ret;
    },
  },
};

const oid = (ref) => ({ type: Schema.Types.ObjectId, ref, default: null });
const reqOid = (ref) => ({ type: Schema.Types.ObjectId, ref, required: true });
const str = { type: String, trim: true, default: '' };
const num = { type: Number, default: 0 };

const User = mongoose.model('User', new Schema({
  name: { type: String, required: true, trim: true },
  email: { type: String, required: true, unique: true, lowercase: true, trim: true, index: true },
  passwordHash: { type: String, required: true },
  phone: str, avatarUrl: str,
  appLockPinHash: { type: String, default: '' },
  notificationPrefs: { type: Schema.Types.Mixed, default: {} },
}, opts));

const RefreshToken = mongoose.model('RefreshToken', new Schema({
  userId: reqOid('User'),
  tokenHash: { type: String, required: true, unique: true, index: true },
  expiresAt: { type: Date, required: true },
  revokedAt: { type: Date, default: null },
}, opts));

const Business = mongoose.model('Business', new Schema({
  name: { type: String, required: true, trim: true },
  ownerId: reqOid('User'),
  currency: { type: String, default: 'PKR' },
  language: { type: String, default: 'en' },
  taxRateBps: num,
  invoicePrefix: { type: String, default: 'INV' },
  invoiceSeq: num,
  address: str,
  phone: str, email: str, logoUrl: str, ownerName: str, city: str, country: { type: String, default: 'Pakistan' },
  purchaseInvoicePrefix: { type: String, default: 'PUR' }, purchaseInvoiceSeq: num,
  quotationPrefix: { type: String, default: 'QT' }, quotationSeq: num,
  onlineStore: {
    enabled: { type: Boolean, default: false },
    slug: { type: String, trim: true, lowercase: true, default: '' },
    tagline: str,
    theme: { type: Schema.Types.Mixed, default: {} },
    policies: { type: Schema.Types.Mixed, default: {} },
    delivery: { type: Schema.Types.Mixed, default: {} },
    badges: { type: [String], default: [] },
    bannerUrls: { type: [String], default: [] },
    customDomain: str, seo: { type: Schema.Types.Mixed, default: {} },
  },
}, opts));
Business.schema.index({ 'onlineStore.slug': 1 }, { sparse: true });

const Membership = mongoose.model('Membership', new Schema({
  businessId: reqOid('Business'),
  userId: reqOid('User'),
  role: { type: String, enum: ['admin', 'manager', 'cashier', 'staff'], required: true },
  title: str, storeId: oid('Store'),
  permissions: { type: [String], default: [] },
  permissionGroups: { type: [String], default: [] },
  status: { type: String, enum: ['active', 'inactive'], default: 'active' },
}, opts));
Membership.schema.index({ businessId: 1, userId: 1 }, { unique: true });
Membership.schema.index({ userId: 1 });

const Store = mongoose.model('Store', new Schema({
  businessId: reqOid('Business'), name: { type: String, required: true, trim: true },
  address: str, phone: str, isDefault: { type: Boolean, default: false },
}, opts));

const Warehouse = mongoose.model('Warehouse', new Schema({
  businessId: reqOid('Business'), name: { type: String, required: true, trim: true },
  address: str, phone: str,
}, opts));

const Category = mongoose.model('Category', new Schema({
  businessId: reqOid('Business'), name: { type: String, required: true, trim: true },
  parentId: oid('Category'), description: str, imageUrl: str,
  isActive: { type: Boolean, default: true },
}, opts));

const Brand = mongoose.model('Brand', new Schema({
  businessId: reqOid('Business'), name: { type: String, required: true, trim: true },
  description: str, imageUrl: str, isActive: { type: Boolean, default: true },
}, opts));

const Unit = mongoose.model('Unit', new Schema({
  businessId: reqOid('Business'), name: { type: String, required: true, trim: true }, shortName: str,
  baseUnitId: oid('Unit'), conversionFactor: { type: Number, default: 1 },
  isWeight: { type: Boolean, default: false }, // e.g. KG / gram / maund conversions
  conversions: [new Schema({
    unitId: oid('Unit'), unitName: str, factor: { type: Number, default: 1 },
    purchasePrice: num, salePrice: num,
  }, { _id: true })],
}, opts));

const variantSchema = new Schema({
  name: { type: String, trim: true, default: '' }, sku: str, barcode: str,
  size: str, color: str, weight: num,
  salePrice: num, costPrice: num, dealerPrice: num, wholesalePrice: num, stock: num,
}, { _id: true });

const Product = mongoose.model('Product', new Schema({
  businessId: reqOid('Business'),
  name: { type: String, required: true, trim: true },
  sku: str, barcode: str,
  categoryId: oid('Category'), brandId: oid('Brand'), unitId: oid('Unit'),
  sellByWeight: { type: Boolean, default: false },
  unitType: { type: String, enum: ['kg', 'unit'], default: 'unit' },
  salePrice: num, // per KG when sellByWeight
  costPrice: num, // per KG when sellByWeight
  taxRateBps: num,
  trackStock: { type: Boolean, default: true },
  lowStockThreshold: num,
  imageUrl: str,
  variants: [variantSchema],
  batch: { batchNo: str, expiryDate: { type: Date, default: null } },
  code: str, // product code (Nodex label); sku kept for compatibility
  type: { type: String, enum: ['product', 'service'], default: 'product' },
  purchasePrice: num, dealerPrice: num, wholesalePrice: num, onlinePrice: num,
  subcategoryId: oid('Category'),
  taxRateId: oid('TaxRate'), taxGroupId: oid('TaxGroup'),
  taxType: { type: String, enum: ['exclusive', 'inclusive', 'none'], default: 'exclusive' },
  serialNumber: str, trackSerial: { type: Boolean, default: false },
  serialNumbers: { type: [String], default: [] },
  isFeatured: { type: Boolean, default: false },
  onlineShop: { type: Boolean, default: true },
  isActive: { type: Boolean, default: true },
  rack: str, row: str, position: str,
  manufactureDate: { type: Date, default: null }, expireDate: { type: Date, default: null },
  marginPercent: num, description: str, warrantyMonths: num, warrantyNumber: str,
  durationMinutes: num, perHourRate: num, // services
  warehouseId: oid('Warehouse'),
}, opts));
Product.schema.index({ businessId: 1, sku: 1 });
Product.schema.index({ businessId: 1, barcode: 1 });

const StockLevel = mongoose.model('StockLevel', new Schema({
  businessId: reqOid('Business'),
  productId: reqOid('Product'),
  locationType: { type: String, enum: ['store', 'warehouse'], required: true },
  locationId: { type: Schema.Types.ObjectId, required: true },
  quantity: num, // decimal; KG for weight products
}, opts));
StockLevel.schema.index({ businessId: 1, productId: 1, locationType: 1, locationId: 1 }, { unique: true });

const StockMovement = mongoose.model('StockMovement', new Schema({
  businessId: reqOid('Business'),
  productId: reqOid('Product'),
  locationType: { type: String, enum: ['store', 'warehouse'], required: true },
  locationId: { type: Schema.Types.ObjectId, required: true },
  quantityDelta: { type: Number, required: true },
  balanceAfter: num,
  type: { type: String, default: 'adjustment' }, // sale|purchase|return|adjustment|transfer|online-order|import
  reason: str,
  refId: { type: Schema.Types.ObjectId, default: null },
  entryBy: oid('User'),
}, opts));
StockMovement.schema.index({ businessId: 1, productId: 1, createdAt: -1 });

const partyFields = {
  name: { type: String, required: true, trim: true },
  phone: str, email: str, address: str, companyName: str, city: str, nid: str, imageUrl: str,
  openingBalance: num, // customer: amount owed to us; supplier: amount we owe
  advanceBalance: num, assignedStaffId: oid('User'),
  artisanChargeType: str, chargeRate: num, // worker/artisan charge type + rate
  note: str, isActive: { type: Boolean, default: true },
};
const Customer = mongoose.model('Customer', new Schema({
  businessId: reqOid('Business'), ...partyFields, creditLimit: num,
}, opts));
const Supplier = mongoose.model('Supplier', new Schema({
  businessId: reqOid('Business'), ...partyFields,
}, opts));

const PartyPayment = mongoose.model('PartyPayment', new Schema({
  businessId: reqOid('Business'),
  partyType: { type: String, enum: ['customer', 'supplier', 'party'], required: true },
  partyId: { type: Schema.Types.ObjectId, required: true },
  amount: { type: Number, required: true },
  method: { type: String, default: 'cash' },
  note: str,
  date: { type: Date, default: Date.now },
  accountId: oid('Account'), reference: str, entryBy: oid('User'),
  kind: { type: String, enum: ['payment', 'advance', 'collection', 'refund'], default: 'payment' },
}, opts));
PartyPayment.schema.index({ businessId: 1, partyType: 1, partyId: 1, date: 1 });

const paymentSchema = new Schema({
  method: { type: String, enum: ['cash', 'card', 'bank', 'wallet', 'mobile_money', 'due'], default: 'cash' },
  amount: num, accountId: oid('Account'), reference: str,
}, { _id: false });
const extraChargeSchema = new Schema({ title: str, amount: num }, { _id: false });

const saleItemSchema = new Schema({
  productId: reqOid('Product'),
  name: str,
  qty: { type: Number, required: true }, // decimal KG for weight products
  unitType: { type: String, enum: ['kg', 'unit'], default: 'unit' },
  sellByWeight: { type: Boolean, default: false },
  rate: num, // sale price per KG / per unit at time of sale
  costPrice: num,
  discount: num, discountPercent: num, taxAmount: num, variantId: str, serialNumber: str,
  amount: num,
}, { _id: false });

const Sale = mongoose.model('Sale', new Schema({
  businessId: reqOid('Business'),
  storeId: oid('Store'),
  customerId: oid('Customer'),
  invoiceNo: { type: String, required: true },
  items: [saleItemSchema],
  subtotal: num, discount: num, tax: num, taxRateBps: num,
  total: num, paid: num, due: num, change: num,
  payments: [paymentSchema],
  note: str,
  offlineId: { type: String, default: null },
  status: { type: String, enum: ['completed', 'partially_returned', 'returned', 'draft', 'cancelled'], default: 'completed' },
  partyId: oid('Party'), walkInName: str, walkInPhone: str,
  discountPercent: num, discountAmount: num,
  extraCharges: [extraChargeSchema], extraChargesTotal: num,
  assignedStaffId: oid('User'), entryBy: oid('User'), priceType: { type: String, default: 'sale' },
  dueDate: { type: Date, default: null }, storeName: str,
  returnedTotal: num,
  date: { type: Date, default: Date.now },
}, opts));
// Partial (not sparse): sales without an offlineId must not collide on null.
Sale.schema.index(
  { businessId: 1, offlineId: 1 },
  { unique: true, partialFilterExpression: { offlineId: { $type: 'string' } } },
);
Sale.schema.index({ businessId: 1, date: -1 });
Sale.schema.index({ businessId: 1, customerId: 1 });

const purchaseItemSchema = new Schema({
  productId: reqOid('Product'), name: str,
  qty: { type: Number, required: true },
  unitType: { type: String, enum: ['kg', 'unit'], default: 'unit' },
  sellByWeight: { type: Boolean, default: false },
  costPrice: num, amount: num,
}, { _id: false });

const Purchase = mongoose.model('Purchase', new Schema({
  businessId: reqOid('Business'),
  supplierId: oid('Supplier'),
  locationType: { type: String, enum: ['store', 'warehouse'], default: 'store' },
  locationId: { type: Schema.Types.ObjectId, default: null },
  storeId: oid('Store'), warehouseId: oid('Warehouse'),
  items: [purchaseItemSchema],
  subtotal: num, total: num, paid: num, due: num,
  payments: [paymentSchema],
  note: str,
  purchaseOrderId: oid('PurchaseOrder'),
  returnedTotal: num, invoiceNo: str, partyId: oid('Party'),
  discount: num, discountPercent: num, extraCharges: [extraChargeSchema], extraChargesTotal: num,
  tax: num, assignedStaffId: oid('User'), entryBy: oid('User'),
  dueDate: { type: Date, default: null },
  date: { type: Date, default: Date.now },
}, opts));
Purchase.schema.index({ businessId: 1, date: -1 });
Purchase.schema.index({ businessId: 1, supplierId: 1 });

const PurchaseOrder = mongoose.model('PurchaseOrder', new Schema({
  businessId: reqOid('Business'),
  supplierId: oid('Supplier'),
  items: [purchaseItemSchema],
  status: { type: String, enum: ['draft', 'sent', 'received', 'cancelled'], default: 'draft' },
  expectedDate: { type: Date, default: null },
  total: num, note: str,
  purchaseId: oid('Purchase'),
}, opts));

const ReturnDoc = mongoose.model('ReturnDoc', new Schema({
  businessId: reqOid('Business'),
  kind: { type: String, enum: ['sale', 'purchase'], required: true },
  refId: { type: Schema.Types.ObjectId, required: true },
  partyId: { type: Schema.Types.ObjectId, default: null },
  items: [new Schema({
    productId: reqOid('Product'), name: str, qty: Number, rate: num, costPrice: num, amount: num,
  }, { _id: false })],
  total: num, reason: str,
  date: { type: Date, default: Date.now },
}, opts));
ReturnDoc.schema.index({ businessId: 1, kind: 1, refId: 1 });

const Expense = mongoose.model('Expense', new Schema({
  businessId: reqOid('Business'),
  title: { type: String, required: true, trim: true },
  category: str, amount: { type: Number, required: true },
  date: { type: Date, default: Date.now },
  method: { type: String, default: 'cash' }, note: str,
  categoryId: oid('ExpenseCategory'), accountId: oid('Account'),
  entryBy: oid('User'), reference: str, purpose: str,
}, opts));
Expense.schema.index({ businessId: 1, date: -1 });

const OnlineOrder = mongoose.model('OnlineOrder', new Schema({
  businessId: reqOid('Business'),
  customerName: { type: String, required: true, trim: true },
  phone: str, address: str,
  items: [new Schema({
    productId: reqOid('Product'), name: str, qty: Number,
    unitType: { type: String, default: 'unit' }, rate: num, amount: num,
  }, { _id: false })],
  total: num,
  paymentMethod: { type: String, default: 'cod' },
  status: { type: String, enum: ['pending', 'confirmed', 'delivered', 'cancelled', 'shipped', 'returned'], default: 'pending' },
  subtotal: num, discount: num, deliveryCharge: num, promoCode: str,
  customerEmail: str, city: str, paymentStatus: { type: String, default: 'unpaid' },
  trackingNo: str, note: str,
  fraudCheck: { type: Schema.Types.Mixed, default: { status: 'not_checked', checked: false } },
  storeId: oid('Store'),
  stockDeducted: { type: Boolean, default: false },
}, opts));
OnlineOrder.schema.index({ businessId: 1, createdAt: -1 });

const Notification = mongoose.model('Notification', new Schema({
  businessId: reqOid('Business'),
  type: { type: String, required: true }, // low_stock | customer_due | supplier_due
  title: str, message: str,
  refId: { type: Schema.Types.ObjectId, default: null },
  dedupeKey: { type: String, required: true },
  read: { type: Boolean, default: false },
}, opts));
Notification.schema.index({ businessId: 1, dedupeKey: 1 }, { unique: true });

/* ---------------- Phase 1 modules ---------------- */
const biz = () => ({ businessId: reqOid('Business') });
const dateField = { type: Date, default: Date.now };

const TaxRate = mongoose.model('TaxRate', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  ratePercent: num, rateBps: num, isActive: { type: Boolean, default: true },
}, opts));
const TaxGroup = mongoose.model('TaxGroup', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  taxRateIds: [{ type: Schema.Types.ObjectId, ref: 'TaxRate' }],
  totalRatePercent: num, isActive: { type: Boolean, default: true },
}, opts));

const PARTY_TYPES = ['customer', 'supplier', 'wholesaler', 'dealer', 'worker', 'others'];
const Party = mongoose.model('Party', new Schema({
  ...biz(), ...partyFields,
  type: { type: String, enum: PARTY_TYPES, default: 'customer', index: true },
  creditLimit: num,
  linkedCustomerId: oid('Customer'), linkedSupplierId: oid('Supplier'),
}, opts));
Party.schema.index({ businessId: 1, type: 1, name: 1 });

const Account = mongoose.model('Account', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  type: { type: String, enum: ['cash', 'bank', 'mobile_money', 'card', 'other'], default: 'cash' },
  accountNumber: str, bankName: str, openingBalance: num,
  isDefault: { type: Boolean, default: false }, isActive: { type: Boolean, default: true }, note: str,
}, opts));

const AccountTransaction = mongoose.model('AccountTransaction', new Schema({
  ...biz(), accountId: reqOid('Account'),
  direction: { type: String, enum: ['in', 'out'], required: true },
  amount: { type: Number, required: true },
  type: { type: String, default: 'manual' }, // sale|purchase|income|expense|due_collection|supplier_payment|transfer_in|transfer_out|loan|invest|payroll|manual|production|asset
  category: str, reference: str, note: str, partyId: { type: Schema.Types.ObjectId, default: null },
  refId: { type: Schema.Types.ObjectId, default: null }, transferId: { type: Schema.Types.ObjectId, default: null },
  entryBy: oid('User'), date: dateField,
}, opts));
AccountTransaction.schema.index({ businessId: 1, accountId: 1, date: -1 });
AccountTransaction.schema.index({ businessId: 1, type: 1, date: -1 });

const IncomeCategory = mongoose.model('IncomeCategory', new Schema({
  ...biz(), name: { type: String, required: true, trim: true }, description: str,
}, opts));
const ExpenseCategory = mongoose.model('ExpenseCategory', new Schema({
  ...biz(), name: { type: String, required: true, trim: true }, description: str,
}, opts));
const Income = mongoose.model('Income', new Schema({
  ...biz(), title: { type: String, required: true, trim: true },
  category: str, categoryId: oid('IncomeCategory'), amount: { type: Number, required: true },
  date: dateField, method: { type: String, default: 'cash' }, note: str, purpose: str,
  accountId: oid('Account'), entryBy: oid('User'), reference: str,
}, opts));
Income.schema.index({ businessId: 1, date: -1 });

const Quotation = mongoose.model('Quotation', new Schema({
  ...biz(), quotationNo: str, customerId: oid('Customer'), partyId: oid('Party'),
  walkInName: str, walkInPhone: str, storeId: oid('Store'),
  items: [saleItemSchema], subtotal: num, discount: num, discountPercent: num,
  extraCharges: [extraChargeSchema], extraChargesTotal: num, tax: num, total: num,
  status: { type: String, enum: ['draft', 'sent', 'accepted', 'rejected', 'converted', 'expired'], default: 'draft' },
  validUntil: { type: Date, default: null }, note: str, saleId: oid('Sale'),
  assignedStaffId: oid('User'), entryBy: oid('User'), date: dateField,
}, opts));

const SaleDraft = mongoose.model('SaleDraft', new Schema({
  ...biz(), name: str, payload: { type: Schema.Types.Mixed, default: {} },
  customerId: oid('Customer'), partyId: oid('Party'), storeId: oid('Store'),
  items: { type: [Schema.Types.Mixed], default: [] }, total: num,
  offlineId: { type: String, default: null }, entryBy: oid('User'), date: dateField,
}, opts));

const StockAdjustment = mongoose.model('StockAdjustment', new Schema({
  ...biz(), productId: reqOid('Product'), productName: str,
  locationType: { type: String, enum: ['store', 'warehouse'], default: 'store' },
  locationId: { type: Schema.Types.ObjectId, default: null },
  direction: { type: String, enum: ['in', 'out'], default: 'in' },
  quantity: num, quantityDelta: num, reason: str, note: str, entryBy: oid('User'), date: dateField,
}, opts));
const StockTransfer = mongoose.model('StockTransfer', new Schema({
  ...biz(), productId: reqOid('Product'), productName: str, qty: num,
  fromType: str, fromId: { type: Schema.Types.ObjectId, default: null },
  toType: str, toId: { type: Schema.Types.ObjectId, default: null },
  status: { type: String, default: 'completed' }, note: str, entryBy: oid('User'), date: dateField,
}, opts));
const Damage = mongoose.model('Damage', new Schema({
  ...biz(), productId: reqOid('Product'), productName: str, qty: { type: Number, required: true },
  locationType: { type: String, enum: ['store', 'warehouse'], default: 'store' },
  locationId: { type: Schema.Types.ObjectId, default: null },
  reason: str, note: str, photoUrl: str, value: num,
  status: { type: String, enum: ['pending', 'approved', 'rejected'], default: 'pending' },
  stockDeducted: { type: Boolean, default: false },
  entryBy: oid('User'), approvedBy: oid('User'), date: dateField,
}, opts));

const Production = mongoose.model('Production', new Schema({
  ...biz(), workerId: oid('Party'), workerName: str,
  productId: oid('Product'), productName: str, outputQty: num,
  inputItems: [new Schema({ productId: oid('Product'), name: str, qty: num, costPrice: num, amount: num }, { _id: false })],
  storeId: oid('Store'), warehouseId: oid('Warehouse'),
  status: { type: String, enum: ['processing', 'received', 'transferred', 'cancelled'], default: 'processing' },
  charge: num, chargeType: str, totalCost: num, note: str, reference: str,
  stockAdded: { type: Boolean, default: false }, entryBy: oid('User'), date: dateField,
}, opts));

const Investor = mongoose.model('Investor', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  phone: str, email: str, address: str, partyId: oid('Party'),
  totalInvested: num, totalReturned: num, totalProfit: num, balance: num,
  status: { type: String, enum: ['active', 'closed'], default: 'active' }, note: str, date: dateField,
}, opts));
const InvestEntry = mongoose.model('InvestEntry', new Schema({
  ...biz(), investorId: reqOid('Investor'),
  type: { type: String, enum: ['invest', 'return', 'profit'], required: true },
  amount: { type: Number, required: true }, accountId: oid('Account'),
  method: { type: String, default: 'cash' }, reference: str, note: str, entryBy: oid('User'), date: dateField,
}, opts));

const Loan = mongoose.model('Loan', new Schema({
  ...biz(), name: { type: String, required: true, trim: true }, // person / lender / borrower
  partyId: oid('Party'), phone: str, address: str,
  direction: { type: String, enum: ['given', 'taken'], default: 'given' },
  principal: num, profitRatePercent: num, totalReturned: num, totalProfit: num, balance: num,
  dueDate: { type: Date, default: null }, collateral: str, // mortgage note
  status: { type: String, enum: ['active', 'closed', 'overdue'], default: 'active' },
  note: str, date: dateField,
}, opts));
const LoanEntry = mongoose.model('LoanEntry', new Schema({
  ...biz(), loanId: reqOid('Loan'),
  type: { type: String, enum: ['disbursement', 'return', 'profit', 'interest'], required: true },
  amount: { type: Number, required: true }, accountId: oid('Account'),
  method: { type: String, default: 'cash' }, reference: str, note: str, entryBy: oid('User'), date: dateField,
}, opts));

const AssetCategory = mongoose.model('AssetCategory', new Schema({
  ...biz(), name: { type: String, required: true, trim: true }, description: str,
}, opts));
const Asset = mongoose.model('Asset', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  category: str, categoryId: oid('AssetCategory'), code: str,
  purchasePrice: num, purchaseDate: { type: Date, default: Date.now },
  depreciationRatePercent: num, depreciationMethod: { type: String, default: 'straight_line' },
  salvageValue: num, soldPrice: num, soldDate: { type: Date, default: null },
  status: { type: String, enum: ['active', 'damaged', 'sold', 'disposed'], default: 'active' },
  location: str, note: str, accountId: oid('Account'),
}, opts));

const PermissionGroup = mongoose.model('PermissionGroup', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  permissions: { type: [String], default: [] }, description: str,
}, opts));

const Department = mongoose.model('Department', new Schema({
  ...biz(), name: { type: String, required: true, trim: true }, description: str,
}, opts));
const Designation = mongoose.model('Designation', new Schema({
  ...biz(), name: { type: String, required: true, trim: true }, departmentId: oid('Department'), description: str,
}, opts));
const Employee = mongoose.model('Employee', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  email: str, phone: str, address: str, userId: oid('User'),
  departmentId: oid('Department'), designationId: oid('Designation'),
  department: str, designation: str, storeId: oid('Store'),
  salary: num, joiningDate: { type: Date, default: null },
  status: { type: String, enum: ['active', 'inactive', 'left'], default: 'active' }, note: str,
}, opts));
const Attendance = mongoose.model('Attendance', new Schema({
  ...biz(), employeeId: reqOid('Employee'), date: dateField,
  status: { type: String, enum: ['present', 'absent', 'late', 'half_day', 'leave', 'holiday'], default: 'present' },
  checkIn: str, checkOut: str, note: str, entryBy: oid('User'),
}, opts));
Attendance.schema.index({ businessId: 1, employeeId: 1, date: 1 });
const Leave = mongoose.model('Leave', new Schema({
  ...biz(), employeeId: reqOid('Employee'), type: { type: String, default: 'casual' },
  fromDate: { type: Date, required: true }, toDate: { type: Date, required: true },
  days: num, reason: str,
  status: { type: String, enum: ['pending', 'approved', 'rejected'], default: 'pending' },
  approvedBy: oid('User'),
}, opts));
const Holiday = mongoose.model('Holiday', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  date: { type: Date, required: true }, description: str,
}, opts));
const Payroll = mongoose.model('Payroll', new Schema({
  ...biz(), employeeId: reqOid('Employee'), month: str, // YYYY-MM
  basicSalary: num, allowances: num, overtime: num, bonus: num,
  deductions: num, advanceDeduction: num, netSalary: num, paidAmount: num,
  status: { type: String, enum: ['pending', 'paid', 'partial'], default: 'pending' },
  accountId: oid('Account'), method: { type: String, default: 'cash' },
  reference: str, note: str, entryBy: oid('User'), date: dateField,
}, opts));

const PromoCode = mongoose.model('PromoCode', new Schema({
  ...biz(), code: { type: String, required: true, trim: true, uppercase: true },
  discountPercent: num, discountAmount: num, minOrderAmount: num, maxDiscount: num,
  usageLimit: num, usedCount: num, expiresAt: { type: Date, default: null },
  isActive: { type: Boolean, default: true },
}, opts));
const ShopReview = mongoose.model('ShopReview', new Schema({
  ...biz(), customerName: { type: String, required: true, trim: true },
  productId: oid('Product'), orderId: oid('OnlineOrder'),
  rating: { type: Number, default: 5 }, comment: str,
  status: { type: String, enum: ['pending', 'approved', 'rejected'], default: 'pending' },
}, opts));
const DeliveryOption = mongoose.model('DeliveryOption', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  charge: num, freeAboveAmount: num, estimatedDays: str, areas: str,
  isActive: { type: Boolean, default: true },
}, opts));

const BusinessSettings = mongoose.model('BusinessSettings', new Schema({
  businessId: { type: Schema.Types.ObjectId, ref: 'Business', required: true, unique: true },
  currency: { type: String, default: 'PKR' }, currencySymbol: { type: String, default: 'Rs' },
  language: { type: String, default: 'en' }, theme: { type: String, default: 'light' },
  themeColor: { type: String, default: '#008AE8' },
  debitLabel: { type: String, default: 'Debit' }, creditLabel: { type: String, default: 'Credit' },
  terminology: { type: Schema.Types.Mixed, default: {} },
  invoice: { type: Schema.Types.Mixed, default: {} }, // prefix, footer, terms, showLogo, paperSize...
  printer: { type: Schema.Types.Mixed, default: {} },
  sms: { type: Schema.Types.Mixed, default: { enabled: false, provider: '', senderId: '' } },
  notifications: { type: Schema.Types.Mixed, default: { lowStock: true, dueReminder: true, onlineOrder: true } },
  appLockEnabled: { type: Boolean, default: false },
  lowStockThreshold: num, taxInclusiveDefault: { type: Boolean, default: false },
  dateFormat: { type: String, default: 'DD/MM/YYYY' },
}, opts));
const SmsTemplate = mongoose.model('SmsTemplate', new Schema({
  ...biz(), name: { type: String, required: true, trim: true },
  type: { type: String, default: 'custom' }, body: { type: String, required: true },
  isActive: { type: Boolean, default: true },
}, opts));
const Warranty = mongoose.model('Warranty', new Schema({
  ...biz(), productId: oid('Product'), customerId: oid('Customer'), partyId: oid('Party'),
  serialNumber: str, warrantyNumber: str, startDate: dateField,
  endDate: { type: Date, default: null }, months: num,
  status: { type: String, enum: ['active', 'expired', 'claimed', 'void'], default: 'active' }, note: str,
}, opts));

module.exports = {
  User, RefreshToken, Business, Membership, Store, Warehouse, Category, Brand, Unit,
  Product, StockLevel, StockMovement, Customer, Supplier, PartyPayment, Sale, Purchase,
  PurchaseOrder, ReturnDoc, Expense, OnlineOrder, Notification,
  TaxRate, TaxGroup, Party, PARTY_TYPES, Account, AccountTransaction,
  IncomeCategory, ExpenseCategory, Income, Quotation, SaleDraft,
  StockAdjustment, StockTransfer, Damage, Production,
  Investor, InvestEntry, Loan, LoanEntry, AssetCategory, Asset,
  PermissionGroup, Department, Designation, Employee, Attendance, Leave, Holiday, Payroll,
  PromoCode, ShopReview, DeliveryOption, BusinessSettings, SmsTemplate, Warranty,
};
