'use strict';

class ApiError extends Error {
  constructor(status, code, message, details) {
    super(message);
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

const badRequest = (msg, details) => new ApiError(400, 'VALIDATION_ERROR', msg, details);
const unauthorized = (msg = 'Unauthorized') => new ApiError(401, 'UNAUTHORIZED', msg);
const forbidden = (msg = 'Forbidden') => new ApiError(403, 'FORBIDDEN', msg);
const notFound = (msg = 'Not found') => new ApiError(404, 'NOT_FOUND', msg);

// Wrap async route handlers so rejections reach the error middleware.
const h = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

const round2 = (n) => Math.round((Number(n) + Number.EPSILON) * 100) / 100;
const round3 = (n) => Math.round((Number(n) + Number.EPSILON) * 1000) / 1000;

function trimNum(n) {
  return String(round3(n)).replace(/\.?0+$/, '');
}

/** Human weight label for a KG quantity: 0.25 -> "250 g", 1.25 -> "1.25 kg". */
function weightLabel(qtyKg) {
  const q = Number(qtyKg);
  if (!Number.isFinite(q)) return '';
  if (q > 0 && q < 1) return `${Math.round(q * 1000)} g`;
  return `${trimNum(q)} kg`;
}

function pick(obj, fields) {
  const out = {};
  if (!obj || typeof obj !== 'object') return out;
  for (const f of fields) if (obj[f] !== undefined) out[f] = obj[f];
  return out;
}

function pagination(req) {
  const page = Math.max(1, parseInt(req.query.page, 10) || 1);
  const limit = Math.min(500, Math.max(1, parseInt(req.query.limit, 10) || 100));
  return { page, limit, skip: (page - 1) * limit };
}

async function listResponse(req, res, Model, filter, sort = { createdAt: -1 }) {
  const { page, limit, skip } = pagination(req);
  const [data, total] = await Promise.all([
    Model.find(filter).sort(sort).skip(skip).limit(limit),
    Model.countDocuments(filter),
  ]);
  res.json({ data, total, page, limit });
}

function escapeRegex(s) {
  return String(s).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/** Date-range filter fragment from ?from=&to= (to is inclusive of that day). */
function dateRange(req) {
  const range = {};
  if (req.query.from) {
    const d = new Date(req.query.from);
    if (!Number.isNaN(d)) range.$gte = d;
  }
  if (req.query.to) {
    const d = new Date(req.query.to);
    if (!Number.isNaN(d)) {
      // A bare date (YYYY-MM-DD) means "end of that day".
      if (/^\d{4}-\d{2}-\d{2}$/.test(String(req.query.to))) d.setUTCHours(23, 59, 59, 999);
      range.$lte = d;
    }
  }
  return Object.keys(range).length ? range : null;
}

const COLS = 32;
function line(left, right = '') {
  const l = String(left);
  const r = String(right);
  if (!r) return l.slice(0, COLS).padEnd(Math.min(l.length, COLS));
  const space = COLS - l.length - r.length;
  if (space < 1) return (l.slice(0, COLS - r.length - 1) + ' ' + r).slice(0, COLS);
  return l + ' '.repeat(space) + r;
}
const center = (s) => {
  const t = String(s).slice(0, COLS);
  const pad = Math.floor((COLS - t.length) / 2);
  return ' '.repeat(pad) + t;
};
const money = (n) => round2(n).toFixed(2);

/** Thermal receipt text, 32 columns wide. */
function receiptText({ business, invoiceNo, date, items, subtotal, tax, discount, total, paid, due, customerName }) {
  const rows = [];
  rows.push(center(business.name || 'AK Traders'));
  if (business.address) rows.push(center(business.address));
  if (business.phone) rows.push(center(business.phone));
  rows.push('-'.repeat(COLS));
  rows.push(line(`Invoice: ${invoiceNo}`));
  rows.push(line(`Date: ${new Date(date).toISOString().slice(0, 16).replace('T', ' ')}`));
  if (customerName) rows.push(line(`Customer: ${customerName}`));
  rows.push('-'.repeat(COLS));
  for (const it of items) {
    rows.push(line(it.name));
    const qtyPart = it.unitType === 'kg' ? it.weightLabel : `${trimNum(it.qty)} x`;
    rows.push(line(`  ${qtyPart} @ ${money(it.rate)}`, money(it.amount)));
  }
  rows.push('-'.repeat(COLS));
  rows.push(line('Subtotal', money(subtotal)));
  if (discount) rows.push(line('Discount', `-${money(discount)}`));
  if (tax) rows.push(line('Tax', money(tax)));
  rows.push(line('TOTAL', money(total)));
  rows.push(line('Paid', money(paid)));
  if (due) rows.push(line('Due (Baki)', money(due)));
  rows.push('-'.repeat(COLS));
  rows.push(center('Thank you!'));
  return rows.map((r) => r.slice(0, COLS)).join('\n');
}

module.exports = {
  ApiError, badRequest, unauthorized, forbidden, notFound, h,
  round2, round3, trimNum, weightLabel, pick, pagination, listResponse,
  escapeRegex, dateRange, receiptText,
};
