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
