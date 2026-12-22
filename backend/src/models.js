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
  phone: str,
  onlineStore: {
    enabled: { type: Boolean, default: false },
    slug: { type: String, trim: true, lowercase: true, default: '' },
    tagline: str,
  },
}, opts));
Business.schema.index({ 'onlineStore.slug': 1 }, { sparse: true });

const Membership = mongoose.model('Membership', new Schema({
  businessId: reqOid('Business'),
  userId: reqOid('User'),
  role: { type: String, enum: ['admin', 'manager', 'cashier'], required: true },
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
}, opts));

const Brand = mongoose.model('Brand', new Schema({
  businessId: reqOid('Business'), name: { type: String, required: true, trim: true },
}, opts));

const Unit = mongoose.model('Unit', new Schema({
  businessId: reqOid('Business'), name: { type: String, required: true, trim: true }, shortName: str,
}, opts));

const variantSchema = new Schema({
  name: { type: String, trim: true, default: '' }, sku: str,
  salePrice: num, costPrice: num,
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
}, opts));
StockMovement.schema.index({ businessId: 1, productId: 1, createdAt: -1 });

const partyFields = {
  name: { type: String, required: true, trim: true },
  phone: str, email: str, address: str,
  openingBalance: num, // customer: amount owed to us; supplier: amount we owe
};
const Customer = mongoose.model('Customer', new Schema({
  businessId: reqOid('Business'), ...partyFields, creditLimit: num,
}, opts));
const Supplier = mongoose.model('Supplier', new Schema({
  businessId: reqOid('Business'), ...partyFields,
}, opts));

const PartyPayment = mongoose.model('PartyPayment', new Schema({
  businessId: reqOid('Business'),
  partyType: { type: String, enum: ['customer', 'supplier'], required: true },
  partyId: { type: Schema.Types.ObjectId, required: true },
  amount: { type: Number, required: true },
  method: { type: String, default: 'cash' },
  note: str,
  date: { type: Date, default: Date.now },
}, opts));
PartyPayment.schema.index({ businessId: 1, partyType: 1, partyId: 1, date: 1 });

const paymentSchema = new Schema({
  method: { type: String, enum: ['cash', 'card', 'bank', 'wallet', 'due'], default: 'cash' },
  amount: num,
}, { _id: false });

const saleItemSchema = new Schema({
  productId: reqOid('Product'),
  name: str,
  qty: { type: Number, required: true }, // decimal KG for weight products
  unitType: { type: String, enum: ['kg', 'unit'], default: 'unit' },
  sellByWeight: { type: Boolean, default: false },
  rate: num, // sale price per KG / per unit at time of sale
  costPrice: num,
  discount: num,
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
  status: { type: String, enum: ['completed', 'partially_returned', 'returned'], default: 'completed' },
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
  returnedTotal: num,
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
  status: { type: String, enum: ['pending', 'confirmed', 'delivered', 'cancelled'], default: 'pending' },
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

module.exports = {
  User, RefreshToken, Business, Membership, Store, Warehouse, Category, Brand, Unit,
  Product, StockLevel, StockMovement, Customer, Supplier, PartyPayment, Sale, Purchase,
  PurchaseOrder, ReturnDoc, Expense, OnlineOrder, Notification,
};
