# AK Traders — API Contract (v1)

Base: `/api/v1`. JSON. Auth: `Authorization: Bearer <accessToken>`.
Tenant: header `x-business-id: <businessId>` required on business-scoped routes.
List responses: `{ data: [...], total, page, limit }`. Single: `{ data: {...} }`.
Auth responses (no envelope): `{ user, accessToken, refreshToken }`.
Errors: `{ error: { code, message, details? } }` with proper HTTP status.
Money: numbers (PKR default). Quantities: decimal numbers (KG products use kg, e.g. 0.25).

## Auth
- POST /auth/register {name,email,password} -> 201 {user,accessToken,refreshToken}
- POST /auth/login {email,password}
- POST /auth/refresh {refreshToken} -> rotated {user,accessToken,refreshToken}
- POST /auth/logout {refreshToken}
- GET /auth/me -> {user}

## Businesses & staff
- POST /businesses {name,currency?,language?} (creator=Admin/owner)
- GET /businesses -> [{business, role}]
- PATCH /businesses/:id {name,currency,language,taxRateBps,invoicePrefix,onlineStore:{enabled,slug,tagline}}
- GET /businesses/:id/members ; POST /businesses/:id/members {email,role: admin|manager|cashier}
- PATCH /businesses/:id/members/:userId {role} ; DELETE same
Roles: admin (all), manager (all except member mgmt/business delete), cashier (POS, view products/customers, create sale, record due payment).

## Stores / warehouses
- CRUD /stores {name,address,phone,isDefault}
- CRUD /warehouses {name,address}

## Catalog
- CRUD /categories {name}; CRUD /brands {name}; CRUD /units {name,shortName}
- CRUD /products {name,sku,barcode,categoryId,brandId,unitId,sellByWeight:bool,unitType:'kg'|'unit',
  salePrice (per KG if sellByWeight),costPrice,taxRateBps,trackStock,lowStockThreshold,imageUrl,
  variants:[{name,sku,salePrice,costPrice}], batch:{batchNo,expiryDate}}
- GET /products?search=&categoryId=&lowStock=true
- POST /products/import {rows:[{name,sku,salePrice,costPrice,sellByWeight,openingStock,storeId}]} (CSV parsed client-side)
- GET /products/export -> {data:[...]} (client renders CSV)

## Inventory
- GET /inventory?storeId= -> [{product,quantity,locationType,locationId}]
- POST /inventory/adjustments {productId,locationType:'store'|'warehouse',locationId,quantityDelta,reason}
- POST /inventory/transfers {productId,fromType,fromId,toType,toId,qty}
- GET /inventory/movements?productId=
- GET /inventory/low-stock -> [{product,quantity,threshold}]

## Parties (CRM + dues/ledger)
- CRUD /customers {name,phone,email,address,creditLimit,openingBalance}
- CRUD /suppliers {name,phone,email,address,openingBalance}
- GET /customers/:id/ledger -> {balance, entries:[{date,type,description,debit,credit,balance,refId}]}
- GET /suppliers/:id/ledger
- POST /customers/:id/payments {amount,method,note} (due payment / baki collection)
- POST /suppliers/:id/payments {amount,method,note}
- GET /dues -> {receivables:[{customer,balance}], payables:[{supplier,balance}], totals}
- POST /customers/:id/remind -> {reminder:{channel:'whatsapp',message,waLink}} (link generation only)

## Sales / POS
- POST /sales {storeId,customerId?,items:[{productId,qty,discount?}],discount?,taxRateBps?,
  payments:[{method:'cash'|'card'|'bank'|'wallet'|'due',amount}],note?,offlineId?}
  Server computes prices from product (salePrice per KG for weight), totals, due remainder to customer ledger.
  Idempotent on offlineId (offline sync queue).
- GET /sales?from=&to=&customerId= ; GET /sales/:id
- POST /sales/:id/return {items:[{productId,qty}],reason} -> restock + ledger adjust
- GET /sales/:id/receipt -> {receipt:{business,invoiceNo,date,items:[{name,qty,unitType,rate,amount,weightLabel}],subtotal,tax,discount,total,paid,due,text}} (text = thermal 32-col format)

## Purchases
- POST /purchases {supplierId,storeId|warehouseId,items:[{productId,qty,costPrice}],payments:[...],note?}
- GET /purchases ; GET /purchases/:id ; POST /purchases/:id/return {items,reason}
- CRUD /purchase-orders {supplierId,items:[{productId,qty,costPrice}],status:'draft'|'sent'|'received'|'cancelled',expectedDate}
- POST /purchase-orders/:id/receive {storeId} -> creates purchase + stock

## Expenses & accounting-lite
- CRUD /expenses {title,category,amount,date,method,note}
- GET /reports/summary?from=&to= -> {sales,purchases,expenses,grossProfit,netProfit,duesReceivable,duesPayable,stockValue}
- GET /reports/sales-trend?period=daily|weekly|monthly|yearly -> [{label,sales,orders}]
- GET /reports/profit-loss?from=&to= -> {revenue,cogs,grossProfit,expenses,netProfit}
- GET /reports/top-products?from=&to= ; GET /reports/low-stock

## Insights (rule-based analytics, labelled as such)
- GET /insights -> {forecast:{next7DaysSales,basis},restock:[{product,quantity,suggestedQty,reason}],
  productPerformance:[...],customerTrends:[...],growth:{salesChangePct,period}}

## Online store
- GET /public/store/:slug -> {business,products:[{id,name,salePrice,sellByWeight,unitType,inStock}]} (no auth)
- POST /public/store/:slug/orders {customerName,phone,address,items:[{productId,qty}]} (COD)
- GET /online-orders ; PATCH /online-orders/:id {status:'pending'|'confirmed'|'delivered'|'cancelled'}
  Confirm decrements stock.

## Notifications
- GET /notifications -> low-stock + due reminders generated server-side list
- PATCH /notifications/:id/read

## Health
- GET /health -> {ok:true} (outside /api/v1)

## Phase 1 additions (2026-12-23) — full Nodex-like module coverage

All routes below are tenant-scoped (`x-business-id`) unless noted, same envelopes.
Roles: `admin|manager|cashier|staff`; staff carry granular `permissions`
(e.g. `sales:write`, `accounts:read`) — admin/manager pass all permission checks.
NO subscription/package/referral anywhere.

### Auth / profile
- POST /auth/register also accepts `confirmPassword` (mismatch -> 400), `phone`
- PATCH /auth/profile {name,phone,avatarUrl,notificationPrefs}
- POST /auth/change-password {currentPassword,newPassword,confirmPassword} (revokes refresh tokens)

### Parties (unified; legacy /customers + /suppliers unchanged)
- CRUD /parties?type=customer|supplier|wholesaler|dealer|worker|others
  {name,type,phone,email,address,companyName,city,nid,openingBalance,advanceBalance,
   creditLimit,assignedStaffId,artisanChargeType,chargeRate,note,isActive}
- GET /parties/:id/ledger -> {party,balance,entries[]} (+ = party owes us)
- POST /parties/:id/payments {amount,method,accountId?,reference,kind:payment|advance|collection|refund}
- GET /due-list -> {receivables,payables,parties,totals{receivable,payable,partyReceivable,partyPayable}}
- GET /due-collection?partyType=&from=&to= ; POST /due-collection {partyType:customer|supplier|party,partyId,amount,method,accountId?,reference}

### Catalog extras
- CRUD /subcategories {name,parentId} (categories also accept parentId)
- Units: {name,shortName,baseUnitId,conversionFactor,isWeight,conversions:[{unitId,unitName,factor,purchasePrice,salePrice}]}
  (KG decimal quantities everywhere; e.g. gram conversionFactor 0.001 of KG)
- CRUD /tax-rates {name,ratePercent|rateBps}; CRUD /tax-groups {name,taxRateIds} -> totalRatePercent
- Products extended: {code,type:product|service,purchasePrice(=costPrice),dealerPrice,wholesalePrice,
  onlinePrice,subcategoryId,taxRateId,taxGroupId,taxType:exclusive|inclusive|none,serialNumber,
  trackSerial,serialNumbers,isFeatured,onlineShop,isActive,rack,row,position,manufactureDate,
  expireDate,marginPercent(auto),description,warrantyMonths,durationMinutes,perHourRate(service),warehouseId}
  List filters: ?categoryId&subcategoryId&brandId&type&featured=true&onlineShop=true&lowStock=true&search=

### Sales / purchases extended
- POST /sales adds: partyId, walkInName/walkInPhone, priceType:sale|dealer|wholesale|online,
  item {rate?,discountPercent}, discountPercent, discountAmount, extraCharges:[{title,amount}],
  taxRatePercent, taxType:inclusive, assignedStaffId, dueDate, date.
  Split payments: payments:[{method:cash|card|bank|wallet|mobile_money|due,amount,accountId?,reference}]
  — non-due payments post to the account ledger (default Cash account if accountId omitted).
- CRUD /sales/drafts {name,payload,items,offlineId}; POST /sales/drafts/:id/finalize -> sale
- CRUD /quotations {customerId|partyId,walkInName,items,discountPercent,extraCharges,validUntil,status}
  -> quotationNo QT-0001, computed totals; POST /quotations/:id/convert {payments} -> {quotation,sale}
- POST /purchases adds: partyId, discount/discountPercent, extraCharges, taxRateBps,
  assignedStaffId, dueDate -> invoiceNo PUR-0001; payments post to account ledger.

### Stock
- GET /stock -> per-product quantity/stockValue/lowStock/levels + totals.stockValue
- POST /stock/adjustments {productId,storeId|warehouseId,quantity,direction:in|out|quantityDelta,reason}
  GET /stock/adjustments ; POST/GET /stock/transfers {productId,fromType,fromId,toType,toId,qty}
- CRUD /damage {productId,qty,storeId|warehouseId,reason,photoUrl} status pending;
  PATCH /damage/:id/status {status:pending|approved|rejected} (approve deducts, un-approve restores)
- GET /products/:id/ledger -> {product,quantity,totalIn,totalOut,entries[]} (products ledger/history)
- Warehouses CRUD as before; GET /inventory/low-stock as before.

### Accounts & transactions
- CRUD /accounts {name,type:cash|bank|mobile_money|card|other,accountNumber,bankName,openingBalance,isDefault}
  -> includes computed `balance`. A default Cash account is seeded per business.
- POST /accounts/transfer {fromAccountId,toAccountId,amount,note,reference}
- GET /accounts/:id/transactions
- GET /transactions?tab=all|sale|purchase|income|expense|due|transfer|loan|invest|payroll|production|manual
  &accountId&direction&from&to -> {data,total,totals{totalIn,totalOut,net},tabs}
- POST /transactions {accountId?,direction:in|out,amount,type,category,reference,note}

### Income / expense
- CRUD /income-categories, /expense-categories
- CRUD /income {title,category,categoryId,amount,date,method,accountId,reference,purpose,note} (entryBy auto)
- /expenses extended with categoryId, accountId, reference, purpose (entryBy auto); both post to account ledger.
- GET /loss-profit?from&to -> {revenue,cogs,grossProfit,income,expenses,damageLoss,purchases,netProfit,isProfit}

### Production / invest / loan / assets
- CRUD /production {workerId(party),productId,outputQty,inputItems,storeId|warehouseId,
  status:processing|received|transferred|cancelled,charge,chargeType,reference}
  PATCH /production/:id/status (received adds output stock once)
- CRUD /investors; GET /invest (summary); GET/POST /investors/:id/entries {type:invest|return|profit,amount,accountId}
  -> investor {totalInvested,totalReturned,totalProfit,balance}
- CRUD /loans {name,partyId,direction:given|taken,principal,profitRatePercent,dueDate,collateral}
  GET/POST /loans/:id/entries {type:disbursement|return|profit|interest,amount,accountId}
  -> loan {principal,totalReturned,totalProfit,balance,status:active|closed|overdue}
- CRUD /asset-categories; CRUD /assets {name,category,categoryId,code,purchasePrice,purchaseDate,
  depreciationRatePercent,salvageValue,soldPrice,status:active|damaged|sold|disposed}
  -> computed accumulatedDepreciation + currentValue (straight-line)

### Staff & HRM
- GET /permissions -> catalog + role descriptions + myRole/myPermissions
- CRUD /permission-groups {name,permissions[]}
- GET /staff; POST /staff {name,email,password,confirmPassword,role,title,storeId,permissions,permissionGroups[]}
  (creates user if new; groups resolve to permissions); PATCH/DELETE /staff/:userId
- GET /staff/:userId/ledger?tab=sale|purchase|due|expense|income|invest|loan|production|transaction
  -> {staff,summary,tabs{...}}
- CRUD /hrm/departments, /hrm/designations, /hrm/employees {name,email,phone,departmentId,
  designationId,storeId,salary,joiningDate,status}
- CRUD /hrm/attendance {employeeId,date,status:present|absent|late|half_day|leave|holiday,checkIn,checkOut}
  POST /hrm/attendance/bulk {rows:[...]}
- CRUD /hrm/leave {employeeId,type,fromDate,toDate,reason,status} (days auto)
- CRUD /hrm/holidays {name,date}
- CRUD /hrm/payroll {employeeId,month:YYYY-MM,basicSalary(default=employee salary),allowances,
  overtime,bonus,deductions,advanceDeduction,status,accountId} -> netSalary computed; paid posts to ledger

### Online shop
- GET /online-shop -> {setup,stats}; PATCH /online-shop {enabled,slug,tagline,theme,policies,
  delivery,badges,bannerUrls,customDomain,seo}
- GET /online-shop/products (with stockQuantity, onlinePrice)
- CRUD /online-shop/promo-codes {code,discountPercent|discountAmount,minOrderAmount,maxDiscount,usageLimit,expiresAt}
- CRUD /online-shop/reviews {customerName,productId,rating,comment,status}
- CRUD /online-shop/delivery-options {name,charge,freeAboveAmount,estimatedDays,areas}
- Public order accepts promoCode (validated, usage counted), deliveryCharge, customerEmail, city;
  order fields subtotal/discount/deliveryCharge/promoCode/paymentStatus/trackingNo.
  PATCH /online-orders/:id also accepts shipped|returned + paymentStatus/trackingNo.
- POST /online-orders/:id/fraud-check -> HONEST STUB {fraudCheck:{status:'not_configured',
  checked:false, localHistory:{priorOrders,cancelledOrders}}} (no external provider)

### Settings / barcode / warranty
- GET/PATCH /settings {currency(default PKR),currencySymbol,language,theme,themeColor,
  debitLabel,creditLabel,terminology,invoice{},printer{},sms{},notifications{},lowStockThreshold,
  taxInclusiveDefault,dateFormat} + business profile block
- POST /settings/app-lock {pin} (bcrypt hash stored, never returned);
  POST /settings/app-lock/verify {pin} -> {verified}; DELETE /settings/app-lock
- CRUD /settings/sms-templates {name,type,body}; POST /settings/sms/send -> {sent:false,reason}
  (SMS config/templates stored only, nothing sent)
- GET /barcode/labels?productIds=a,b&copies=&search= -> label data rows
  POST /barcode/generate {productId} -> assigns code/barcode if missing
- CRUD /warranties {productId,customerId|partyId,serialNumber,warrantyNumber,months} (endDate auto)

### Dashboard & reports
- GET /dashboard?period=daily|weekly|monthly|yearly|custom&from&to (alias /home-summary)
  -> {period,from,to,currency,sales,purchases,income,expenses,profit,dues,stock,accounts,
      cashBalance,onlineOrders,salesTrend[]}
- GET /reports -> catalog. GET /reports/:name?from&to -> {data:{report,from,to,rows,totals}}
  Names (29): sale, item-wise, purchase, loss-profit, stock, low-stock (legacy shape), due,
  due-collection, supplier-due, transaction, income, expense, products, sale-return,
  purchase-return, ledger, parties-ledger, staff-ledger, damage, adjustment, transfer,
  warehouse, loan, invest, asset, tax, hrm, production, online-orders.
  Legacy /reports/summary|profit-loss|sales-trend|top-products unchanged.
