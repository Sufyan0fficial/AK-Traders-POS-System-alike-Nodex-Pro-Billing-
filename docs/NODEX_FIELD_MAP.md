# Nodex Pro — Field-Level Map (extracted evidence)

Source: Nodex Pro Billing & Inventory v1.5.8 XAPK (com.nodex.pos.pro).
Method: static extraction from libapp.so strings (134,436 raw strings ->
45,982 human-readable -> 35,807 English-ish labels) + 667 Dart file paths.
Every label quoted below was verified present in the extracted strings unless
explicitly marked absent. Short UI labels only; no code/assets/text reused.

Confidence:
- A = directly evidenced label/file in the XAPK
- B = inferred from related labels or Dart file names (NOT confirmed UI text)
- C = unknown / not evidenced (must confirm by running app or screenshots)

Known extraction artifact: single-word labels (Save, Cancel, Home, Name,
Amount...) are systematically missing from the strings dump, so generic
buttons/titles may exist in-app without appearing here. Generic placeholders
(Enter Amount, Select Category) cannot always be tied to one screen (B).

---

# Nodex Pro — Field-Level UI Evidence (Section 1)

Sources only: `fields/english_labels.txt` (35,807 lines; 35,806 by `wc -l`, last line unterminated) and `dart_files.txt` (667 Dart paths). No label below is invented: quoted text was found verbatim in `english_labels.txt`, or is a Dart path in `dart_files.txt`.

**Confidence:** A = direct label/file for that module · B = inferred: generic/shared label (e.g. `Enter Amount`) or related label/file-name, module assignment not proven · C = unknown: searched, not found in either file.

**Method / caveats**
- Raw keyword hits (ASCII, ≤110 chars, case-insensitive): Income/Expense `\b(income|expense)\b` = 62 · Party `\b(customer|supplier|artisan|party|parties|worker)\b` = 206 · Products `\b(product|products|category|brand|unit|tax|import)\b` = 437 · Sale/POS `\b(sale|sales|cart|checkout)\b` = 164 (273 if `pos` included, mostly `Nodex POS Pro`/print noise) · Due `\bdue\b` = 173 · Purchase `\bpurchase\b` = 142. Sales List has no standalone title label (see §5). Hits include debug/log strings, translations that slipped the English filter, and duplicates differing only by case/punctuation — curated rows below exclude obvious logs.
- Single-word labels are largely absent from the file (no exact `Save`, `Paid`, `Today`, `Name`, `Phone`, `Amount`, `Date`, `Note`, `Stock`, `Total`): their absence is a strings-extraction artifact, not proof the UI lacks them. Such items are C, never assumed.
- Generic placeholders (`Enter Amount`, `Select Category`…) cannot be tied to one screen from strings alone → B wherever reused.
- Trailing-character artifacts exist in source, e.g. `Are you sure you want to save this income?d`, `Enter Wholesale PriceD` — quoted as-is.

---

## 1. Income / Expense

Dart evidence: `Screens/income_expanse/add_income_expense_screen.dart`, `Screens/income_expanse/income_expense_list_screen.dart`, `Screens/income_expanse/Income/add_income_category.dart`, `Screens/income_expanse/Expense/add_expense_category.dart`, `Screens/income_expanse/widgets/income_expense_category_list.dart`, `Provider/income_expense_provider.dart`, `model/income_expense_model.dart`, `model/income_category_model.dart`, `model/expense_category_model.dart` (note source spelling `income_expanse`).

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Income | Form title / button | `Add Income`; `add_income_expense_screen.dart` | A |
| Add Expense | Form title / button | `Add Expense` | A |
| Income Transaction / Expense Transaction | List item / title | `Income Transaction`, `Expense Transaction` | A |
| Daily Income & Expense | Screen/section title | `Daily Income & Expense`, `Daily Income & Expense Summary`, `Today's Income & Expense Summary` | A |
| Income Category | Dropdown field | `Income Category` | A |
| Expense Categories | List/section title | `Expense Categories` (no singular `Expense Category` found) | A |
| Add Income Category | Button/form title | `Add Income Category`; `Income/add_income_category.dart` | A |
| Add Expense Category | Button/form title | `Add Expense Category`; `Expense/add_expense_category.dart` | A |
| Category Name | Text field (category form) | `Category Name`, `Enter Category Name`, `Enter category name` | B (shared with Products) |
| Income purpose (Optional) | Text field | `Income purpose (Optional)` | A |
| Expense purpose (Optional) | Text field | `Expense purpose (Optional)` | A |
| Amount | Number field | `Enter Amount`, `Enter an amount`, `Please enter amount`, `Please enter a valid amount` | B (generic) |
| Date | Date picker | `Enter Date`, `Select Date`, `Select date` | B (generic) |
| Payment Method | Selector | `Payment Method`, `Select Payment Method`, `Select Payment`, `Select Payment Type` | B (generic) |
| Account | Dropdown | `Select Account`, `Please select an account` | B (generic) |
| Note | Text field | `Enter Note`, `Note (Optional)`, `Add Note` | B (generic) |
| Confirm Income | Submit button | `Confirm Income` | A |
| Confirm Expense | Submit button | `Confirm Expense` | A |
| Save confirmation | Dialog | `Are you sure you want to save this expense?`, `Are you sure you want to save this income?d` [sic] | A |
| Empty states | List placeholder | `No Income Found`, `No Expense Found`, `Click the button below to add income`, `Click the button below to add expense` | A |
| Default categories (examples) | Category values | `Business Expense`, `Office Expense`, `Other Income`, `Additional Income`, `Interest Income`, `Income via Cash` | A (values exist; default-vs-user unknown) |
| Income Report / Expense Report | Report titles | `Income Report`, `Expense Report` | A |
| Date-range filter | Filter | `Date Range`, `Start Date`, `End Date`, `Apply Filter`, `This Month`, `Last Month`, `All Time`; `GlobalComponents/date_filter_helper.dart`, `horizontal_time_filter.dart` | B |
| Tabs Income \| Expense | Tab guess | One combined screen+list file pair; no exact tab labels found | B |
| Recurring / repeat toggle | Toggle | Searched `recurring/repeat` in module context — nothing module-specific | C |
| Attachment/receipt upload | Upload field | Not found for this module | C |
| Validation: amount required | Message | Only generic `Enter a Valid Amount` / `Enter valid amount` | B |

Weak areas: no module-specific amount/date/account labels; category field for Expense only plural; no recurring, attachment, or tax fields evidenced.

---

## 2. All Party (Customer / Supplier / Artisan add forms)

Dart evidence: `Screens/Contacts/screens/add_customer.dart`, `edit_customer.dart`, `customer_list_screen.dart`, `customer_details.dart`, `supplier_details.dart`, `worker_details.dart`, `add_contact_transaction_screen.dart`, `phone_book.dart`, `Screens/Contacts/provider/party_sort_provider.dart`, `Screens/Contacts/widgets/party_sort_button.dart`, `Screens/Contacts/widgets/assigned_staff_field.dart`, `Screens/Contacts/widget/artisan_ledger_section.dart`, `customer_ledger_section.dart`, `supplier_ledger_section.dart`, `GlobalComponents/customer_card.dart`, `walking_customer_card.dart`. No `add_supplier.dart`/`add_artisan.dart` — one add form (`add_customer.dart`) presumably serves all types (B).

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| All Party / All Parties | Screen title | `All Party`, `All Parties`, `Home -> Party -> Add Party` | A |
| Add Party | Button/form title | `Add Party` (no `Add Customer`/`Add Supplier`/`Add Artisan` label found) | A |
| Party type selector | Tab/chip/dropdown | `All customer`, `All Supplier`, `All Wholesaler`, `All Dealer`, `Choose a Customer`, `Choose a Supplier`, `Choose a Worker`, `Select Worker`, `Select from Parties` | B (type list inferred; selector widget unknown) |
| Customer / Supplier / Worker(=Artisan?) | Type values | `Customer Details`, `Supplier Details`, `Worker Details`, `Artisan Ledger Details`, `Artisan Payment`, `Worker Payment`, `Payment to Worker` | A labels; Worker↔Artisan equivalence B |
| Wholesaler / Dealer | Type values | `All Wholesaler`, `All Dealer`, `Wholesaler Ledger Details`, `No Wholesalers Found` | A |
| Name | Text field | `Enter Name`, `Customer Name`, `Supplier Name`, `Full Name`, `Enter your full name` | B (generic; no `Worker Name`/`Artisan Name`) |
| Phone Number | Phone field | `Enter Phone Number`, `Enter phone number`, `Mobile Number`, `Contact Phone Number`, `Phone number is required`, `Mobile Number is required`, `Please enter a valid mobile number` | B (generic, but see validation below) |
| Email | Email field | `Email Address`, `Enter Your Email`, `Enter a valid email` | B (may belong to auth/business forms) |
| Address | Text field | `Enter Address`, `Enter full address`, `Show customer address` | B |
| Business/Shop/Company Name | Text field | `Business Name`, `Shop Name`, `Company Name`, `Enter Business Name` | B (could be store profile) |
| NID | Text field | `Enter NID`, `Enter NID (Optional)` | B (party assignment unproven) |
| Opening Balance | Number field | `Opening Balance`, `Opening Balance (optional)`, `Enter Opening Balance`, `Enter opening balance`, `Opening Balance is required` | A/B (label A; party use supported by CSV header below) |
| Opening Due / Due Amount | Number field/display | `Opening Due`, `Opening Due Balance`, `Due Amount`, `Due Balance` | B |
| Advance Payment | Number field/display | CSV header `Name,Phone,Type,Address,Due Amount,Opening Balance,Advance Payment` | A (export columns; form field B) |
| Type (column) | Export/list column | Same CSV header `Name,Phone,Type,Address,...` | A |
| Assigned staff | Dropdown | `Assigned staff`, `Select Staff Member`, `Assign Staff`; `assigned_staff_field.dart` | A |
| Artisan Chg. Type / Worker Chg. Type | Dropdown (charge type) | `Artisan Chg. Type`, `Worker Chg. Type`, `Total Artisan Charge:` | A (options unknown → C) |
| Search | Search field | `Search all parties by name or phone`, `Search by name or phone` | A |
| Sort | Button | `Sort by`; `party_sort_button.dart`, `party_sort_provider.dart` | A file / B label |
| Walking/Walk-in Customer | Special party | `Walking Customer`, `Walk-in customer`; `walking_customer_card.dart` | A |
| Empty states | List placeholder | `No Parties Found`, `No Customer Found`, `No Worker Found`, `Click the button below to add a party`, `Click the button below to add a customer`, `Click the button below to add a supplier`, `Click the button below to add a worker` | A |
| Delete / deleted | Action + toast | `Party deleted successfully`, `Customer deleted successfully`, `Supplier deleted successfully`, `Worker deleted successfully`, `Deleting party...`, `Parties limit reached` | A |
| Validation: name/phone empty | Message | `Validation failed: Customer name is empty`, `Validation failed: Customer phone is empty` (debug-style, may not be UI text) | B |
| Ledger sections | Detail tabs/sections | `Parties Ledger`, customer ledger section (`customer_ledger_section.dart`), `Supplier Ledger Details`, `Artisan Ledger Report`, `Ledger Details`, `Open Ledger` | A/B |
| Photo/avatar upload on party form | Upload | Not found module-specific | C |
| Credit limit / due limit | Number field | Not found | C |
| Separate Add Supplier / Add Artisan forms | Form titles | Absent from labels and Dart files | C (likely one form + type, B) |

Weak areas: add-form field set is mostly generic labels; artisan-specific fields beyond charge type unknown; type-selector UI form unknown.

---

## 3. Products (Add Product, Category/Sub-category/Brand/Unit/Conversion/Tax/Import)

Dart evidence: `Screens/Products/add_product.dart`, `update_product.dart`, `product_list.dart`, `product_details.dart`, `add_category.dart`, `category_list.dart`, `sub_category_list.dart`, `add_brans.dart` [sic], `brand_list.dart`, `add_units.dart`, `unit_list.dart`, `widgets/unit_conversion_section.dart`, `import_products_screen.dart`, `tax_keys.dart`, `Screens/TaxRates/add_tax_rate.dart`, `add_tax_group.dart`, `tax_rates_list.dart`, `model/product_filters.dart`, `GlobalComponents/variant_selection_dialog.dart`, `web_pos/products/add_product_web.dart`.

### 3a. Add / Update Product

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Product / Update Product | Form titles | `Add Product`, `Update Product`, `Home -> Products -> Add Product`, `Create a new inventory product with price points, custom units and variants.` | A |
| Product Information | Section header | `Product Information` | A |
| Product Name | Text field | `Product Name`, `Please enter product name`, `Product Name is required`, `Product name is required` | A |
| Product Code | Text/scan field | `Product Code`, `Enter Product Code Or Scan`, `Product code is required`, `Product code must be at least 3 characters`, `Product code already exists in current session`, `Barcode matches parent product code!` | A |
| Product Description | Textarea | `Product Description`, `Enter your description here` | B (placeholder generic) |
| Product Image | Image upload | `Product Image`, `Update Product Image`, `Choose Image`, `Select Image Source`, `Upload image` | A/B |
| Category | Dropdown | `Select Category`, `Select category`, `Please select a category`, `Quick Add Category` | A |
| Sub-category | Dropdown | `Select Sub-category`, `Select Sub-Category`, `Please select a category first` | A |
| Brand | Dropdown | `Select Brand`, `Select Product Brand` | A |
| Unit | Dropdown | `Select Unit`, `Select a unit`, `Please select a unit` | A |
| Purchase Price | Number field | `Purchase Price`, `Enter purchase price`, `Please enter purchase price`, `Please enter a valid purchase price`, `Custom Purchase Price (Optional)` | A |
| Sale Price / Selling Price | Number field | `Sale Price`, `Selling Price`, `Enter sale price`, `Please enter sale price`, `Custom Sale Price (Optional)`, `Sale price per unit (` | A |
| Wholesale Price | Number field | `Wholesale Price`, `WholeSale Price`, `Enter Wholesale PriceD` [sic] | A |
| Dealer Price | Number field | `Dealer Price`, `Enter Dealer Price` | A |
| Quantity / Stock | Number field | `Enter Quantity`, `Enter quantity`, `Please enter quantity`, `Available Stock`, `Current Stock`, `Stock Qty`, `Add Stock`, `Stock cannot go below 0` | B (opening-stock field name unknown) |
| Warehouse | Dropdown | `Select Warehouse`, `No Warehouse (Tap to Add)`, `All Warehouses`, `Main Warehouse` | B |
| Expiry Date (optional) | Date picker | `Expiry Date (optional)`, `Expiry Date:` | A |
| Has Variants? | Toggle/checkbox | `Has Variants?`, `Product Variants`, `Add Variant`, `Edit Variant`, `Variant Label`, `Default Variant`, `No variants added yet.`, `Pricing is managed per variant in the Variants section below.` | A |
| Variant size/color/weight | Variant fields | `Enter size`, `Enter color`, `Enter weight`, `Enter weight in grams` | B |
| Enable Serial Number | Toggle | `Enable Serial Number`, `Serial Number`, `Enter serial number`, `Select Serial Number` | A |
| Warranty | Text field | `Enter warranty number` | B |
| Tax | Dropdown | `Select Tax`, `No Tax`, `Tax Type:`, `Inc. Tax:`, `Exc. Tax:` | A (inclusive/exclusive selector B) |
| Low-stock alert threshold | Number field | `Global Low Stock Threshold`, `Alert when product stock falls below threshold`, `Enter a valid threshold (0 or more)`, `Low Stock Alert` | B (per-product vs global unknown) |
| Mark as Featured Product | Toggle/checkbox | `Mark as Featured Product`, `No featured products`, `Tap star on products to feature them` | A |
| Online visibility / price | Toggle + field | `Enable products for your online shop`, `Visible to customers`, `Set Online Price`, `Online Products` | B |
| Search (list) | Search field | `Search Product`, `Search product by name or code`, `Search Product Name or Code`, `Search products...` | A |
| List filters/tabs | Filter chips | `All Products`, `No active products`, `No inactive products`, `No low stock products`, `Filter by Stock:`, `Out of Stock`, `In Stock`, `Low Stock`; `model/product_filters.dart` | A/B |
| Delete product | Action + dialog | `Are you sure you want to delete this product?`, `Product deleted successfully`, `Failed to delete product. Please try again.` | A |
| Success | Toast | `Product added successfully!`, `New product added successfully`, `Product updated successfully!`, `Saving product...` | A |
| SKU field distinct from Product Code | Text field | No `SKU` label found | C |
| Discount % / offer price on product form | Number field | No product-specific label (generic `Enter a valid Discount` only) | C |
| Min/max price, reorder level (named) | Fields | Not found under those names | C |

### 3b. Category / Sub-category / Brand / Unit / Conversion

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Category / Edit Category / Delete Category | Form/actions | `Add Category`, `Edit Category`, `Delete Category`, `Click the button below to add a category`, `No Categories Found` | A |
| Category Name | Text field | `Category Name`, `Enter Category Name`, `Please enter category name`, `Category already exists`, `Category added successfully!`, `This category Cannot be deleted` | A |
| Add New Sub-category / Manage Sub-categories | Form/section | `Add New Sub-category`, `Manage Sub-categories`, `No sub-categories found` | A |
| Sub-category Name | Text field | `Sub-category Name`, `Enter Sub-category Name`, `Sub-category already exists`, `Sub-category already added` | A |
| Add Brand | Form title/button | `Add Brand`, `Click the add button to create your first brand`, `No Brands Found` | A |
| Brand Name | Text field | `Brand Name`, `Enter Brand Name`, `Brand already exists`, `Brand saved successfully` | A |
| Add Unit / Edit Unit | Form/actions | `Add Unit`, `Edit Unit`, `No units found matching your search` | A |
| Unit Name | Text field | `Unit Name`, `Unit Name (e.g. Box)`, `Please enter a unit name`, `Unit saved successfully` | A |
| Unit Conversions / Add Unit Conversion | Section/button | `Unit Conversions`, `Add Unit Conversion`, `Add UOM Conversion`, `Variants & Secondary Units`, `No extra units yet`; `widgets/unit_conversion_section.dart` | A |
| Conversion Factor | Number field | `Conversion Factor`, `Please enter a valid factor > 0` | A |
| From-unit / To-unit / Base-unit labels | Dropdowns | Not found (`Select Unit` is the only candidate) | C |
| Conversion price fields | Number fields | Only `Purchase price per unit (`, `Sale price per unit (` fragments | B |

### 3c. Tax

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Tax Rates / Manage your Tax rates | Screen title | `Tax Rates`, `Manage your Tax rates`, `Home -> Tax Rates -> Add Tax Rate or Tax Group`, `No tax rates available. Please add tax rates first.` | A |
| Add Tax Rate / Edit Tax Rate / Update Tax Rate | Form titles | `Add Tax Rate`, `Edit Tax Rate`, `Update Tax Rate`, `Tax Rate Information` | A |
| Tax Rate Name | Text field | `Tax Rate Name`, `Enter tax rate name (e.g., VAT, GST, Sales Tax)`, `Tax rate name is required`, `Tax rate name must be at least 2 characters` | A |
| Tax Rate % | Number field | `Tax Rate %`, `Tax Rate (%)`, `Enter Tax rate`, `Enter tax rate percentage (e.g., 15.5)`, `Tax rate is required`, `Tax rate cannot be negative` | A |
| Add Tax Group / Add New Tax Group | Form titles | `Add Tax Group`, `Add New Tax Group`, `Edit Tax Group`, `Update Tax Group`, `Tax Group Information` | A |
| Tax Group Name | Text field | `Tax Group Name`, `Enter tax group name (e.g., GDP, Combined Tax)`, `Tax group name is required`, `Tax group name must be at least 2 characters` | A |
| Select Tax Rates (group members) | Multi-select | `Select Tax Rates`, `Please select at least one tax rate`, `No Sub Tax selected`, `Total Tax Rate:` | A |
| Delete tax/group | Dialog | `Are you sure you want to delete this tax rate?`, `Are you sure you want to delete this tax group?`, `Delete Tax Rate`, `Delete Tax Group` | A |

### 3d. Import / Export Products

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Import Products | Screen title/button | `Import Products`; `import_products_screen.dart` | A |
| Step 1: Download Blank Template | Step/button | `Step 1: Download Blank Template`, `Download Template`, `Download the CSV template and fill in your product data.` | A |
| Step 2: Pick File (CSV or XLSX) | File picker | `Step 2: Pick File (CSV or XLSX)`, `CSV File` | A |
| Step 3: Preview & Import | Preview + button | `Step 3: Preview & Import`, `Import failed:` | A |
| Export Products to CSV | Button | `Export Products to CSV`, `Export Existing Products (CSV)`, `Export as CSV`, `No products found to export` | A |
| Import column mapping UI | Mapping fields | Not found | C |
| Import duplicate-handling option | Toggle/radio | Not found | C |

Weak areas: opening-stock field name, conversion from/to labels, import mapping/options, SKU/discount-on-product unknown.

---

## 4. Sale / POS

Dart evidence: `Screens/Sales/add_sales.dart`, `sale_products.dart`, `sale_barcode_scanner.dart`, `quick_add_cart_items.dart`, `add_promo_code.dart`, `offline_draft_sales_screen.dart`, `widgets/sale_staff_field.dart`, `Provider/add_to_cart.dart`, `GlobalComponents/discount_text_field.dart`, `amount_section.dart`, `payment_summary_row.dart`, `variant_selection_dialog.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Sale | Form title/button | `Add Sale`, `Confirm Sale`, `Sale successful`, `Processing sale...` | A |
| Sales & POS / Easy Sales | Section titles | `Sales & POS`, `Easy Sales`, `Open Sales` | A |
| Customer selector | Dropdown/search | `Choose a Customer`, `Select from Parties`, `Walking Customer`, `Walk-in customer`, `Guest sales must be fully paid` | A/B |
| Product search | Search field | `Search Product`, `Search product by name or code`, `Search above to add products`, `Use the search bar or scan a barcode to find products` | A |
| Scan barcode | Button/scanner | `Scan Sale Product`, `Scan Barcode`, `Scan Product Barcode`, `Position the barcode within the frame to add to sale`, `Enter Product Code Or Scan` | A |
| Cart | List/section | `Cart is empty`, `Product already in cart`, `Product already added`, `This Product Already added!`, `All serial numbers are already in cart` | A |
| Quick add cart items | Screen/feature | `quick_add_cart_items.dart` (no matching English title label found) | B file / C label |
| Quantity per item | Stepper/field | `Enter Quantity`, `Add Quantity`, `Decrease Quantity`, `Edit Quantity and Price`, `Quantity exceeds stock`, `Quantity must be greater than 0`, `Insufficient stock. Available:` | B |
| Item price edit | Number field | `Custom Sale Price (Optional)`, `Final Sale Price:`, `Edit Quantity and Price` | A/B |
| Discount | Field (amount/%) | `Enter a valid Discount`, `Discount Amount:`, `Discount cannot be greater than subtotal`, `Discounted Subtotal:`, `Total Discount Given`; `discount_text_field.dart` | A (percent-vs-amount toggle C) |
| Promo Code | Field/button | `Add Promo Code`, `Promo Code`, `Checking promo code...`; `add_promo_code.dart` | A |
| Sub Total | Summary row | `Sub Total`, `Item Subtotal:` | A |
| Tax / VAT | Summary row | `Tax Amount`, `Total Vat`, `Total VAT:` | B |
| Delivery/Shipping Charge | Number field | `Delivery Charge`, `Delivery Charge (Separated)`, `Shipping Charge` | B |
| Grand Total / Total Amount | Summary row | `Grand Total`, `Total Amount`, `Total Sale`, `Total Payable (After Discount):` | A/B |
| Previous Due (shown) | Toggle/row | `Previous Due`, `Show Previous Due` | B |
| Paid Amount | Number field | `Paid Amount`, `Please enter the paid amount to proceed`, `Paid amount must match sale amount` | A/B |
| Due Amount | Calculated row | `Due Amount`, `Due Amount (calculated):`, `Full Due Sale`, `Are you sure you want to save this sale with full due?` | A |
| Payment Method(s), multiple/split | Selector + add button | `Payment Method`, `Payment Method(s)`, `Select Payment Method`, `Add multiple payment methods if needed`, `Please add at least one payment method`, `Account not found. Please select a payment method.` | A |
| Payment account | Dropdown | `Select Account`, `Sale payment via Cash`, `Income via Cash` (cash default B) | B |
| Invoice No / Date | Fields/display | `Invoice No`, `Invoice Number`, `Sale Invoice #`, `Invoice number already exists. Please try again.`, `Enter Date`, `Backdate Sale'` [sic] | A/B |
| Sales Person / Sale by (staff) | Dropdown | `Sales Person`, `Sale by (staff)`, `Select Staff Member`; `sale_staff_field.dart` | A |
| Note / Reference | Text fields | `Enter Note`, `Note (Optional)`, `Reference Number`, `Enter reference number` | B |
| Draft / Offline Draft Sales | Button/list | `Draft Sales`, `Offline Draft Sales`, `Sale saved as Draft successfully!`, `Saving as Draft...`, `No offline drafts found`; `offline_draft_sales_screen.dart` | A |
| Print / Share after sale | Buttons | `POS Print`, `POS Share`, `Print to thermal printer (58mm)`, `Print standard A4 document`, `Sale Memo -`, `Cash Memo` | B |
| Validation: empty cart / no product | Messages | `Cart is empty`, `Please add at least one product`, `Add at least one product`, `Please select a product` | A |
| Change/return amount (cash tendered) | Calculated row | No `Change` amount label in sale context (`Net Change` exists, context unknown) | C |
| Hold/park sale (named) | Button | Only Draft evidenced; no `Hold` sale label | C |
| Category grid / product grid toggle on POS | Toggle | Not found | C |

Weak areas: tendered/change, discount %/amount switch, POS layout toggles unknown; several summary labels generic.

---

## 5. Sales List

Dart evidence: `Screens/SalesList/sales_list_screen.dart`, `sales_receipt_widget.dart`, `sales_report_edit_screen.dart`, `Screens/invoice_details/sales_invoice_details_screen.dart`, `Provider/seles_report_provider.dart` [sic], `Screens/Sales/Model/sales_report.dart`. No standalone `Sales List` title label exists in `english_labels.txt`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| (Title) Sales List | Screen title | Only `Do sales transaction to see sales list`; file `sales_list_screen.dart` | B |
| Empty state | Placeholder | `Do sales transaction to see sales list`, `No Sales Transactions Found`, `No sales in this range` | A |
| Search | Search field | `Search by invoice or customer name`, `Search by name, phone or invoice`, `Search by invoice, name, or phone` | B (which list uses which variant unknown) |
| Date filter | Filter | `Date Range`, `Start Date`, `End Date`, `SELECT START DATE`, `SELECT END DATE`, `This Week`, `This Month`, `This Year`, `All Time`, `Apply Filter`; `date_filter_helper.dart`, `horizontal_time_filter.dart`, `period_range_navigator.dart` | B |
| Summary header | Summary card | `Total Sales`, `Total Sale`, `Sale Count`, `Sales Due`, `Total Discount Given`, `Today's Sales Summary`; `build_summary_card.dart` | B |
| List columns | Table headers | CSV-style `SL,Invoice No,Customer,Date,Qty,Amount`; `Sale Amount`, `Sale Value`, `Invoice No` | A (export) / B (on-screen) |
| Sale Details / Sales Invoice Details | Detail title | `Sale Details`, `Sales Invoice Details`, `Customer & Invoice Info` | A |
| Edit Sales Invoice | Action | `Edit Sales Invoice`, `Edited Sale`; `sales_report_edit_screen.dart` | A |
| Sale Return | Action/section | `Sale Return`, `Sales Return`, `Sale Return History`, `This sale has a return recorded against it. Delete the sale return first.` | A |
| Status filter (Paid/Due/Partial) | Filter chips | No exact `Paid`/`Unpaid`/`Partially Paid` labels in file; only `Sales Due`, `Full Due Sale` | C |
| Sort options | Sort menu | Only generic `Sort by` | C (options unknown) |
| Export/print list | Buttons | `No sale data available to generate PDF`, `Sale Report`, `Sales Report` | B |

Weak areas: weakest module — title, status filter, sort options, and exact search placeholder all unproven; most rows B/C.

---

## 6. Due List / Due Collection

Dart evidence: `Screens/Due/screens/due_list.dart`, `due_collection_screen.dart`, `edit_due_collection_screen.dart`, `customer_due_collection_list_screen.dart`, `supplier_due_paid_list_screen.dart`, `tagada_list.dart`, `Screens/invoice_details/due_invoice_details.dart`, `Provider/due_transaction_provider.dart`, `Provider/printer_due_provider.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Due Collection | Screen title | `Due Collection`, `DUE COLLECTION`, `Customer Due Collection`, `How to Collect Due` | A |
| Due List (title) | Screen title | Only `Do due transaction to see due list`, `Exporting due list...`; file `due_list.dart` | B |
| Tagada List | Screen (installment due?) | `tagada_list.dart`, `Loading initial tagada list data`, `Building tagada customer list for` — meaning of Tagada not in labels | B file / C meaning |
| Tabs: Customer due / Supplier due paid / Artisan / Worker | Tabs/screens | `Customer Due Collection`, `Supplier Due Paid Report`, artisan due-paid report screen (`artisan_due_paid_report_screen.dart`), `Worker Due Paid Report`, `Received Due (AR)`, `Paid Due (AP)` | A/B |
| Search | Search field | `Search by name, phone or invoice` (generic), `Searching for Due Collection transactions using` (log) | B |
| Customer Due / Supplier Due / Total Due | Summary rows | `Customer Due:`, `Supplier Due`, `Total Due`, `Total Due Amount`, `Total Remaining Due:` | A |
| Invoice selector | Dropdown | `Select an invoice from the dropdown menu`, `Due on this Invoice`, `Invoice Due:`, `Original Due:`, `Remaining Due` | A |
| Amount being paid | Number field | `Enter the amount being paid (payment section shows below)`, `Amount cannot exceed total due`, `You can't pay more than due amount` | A |
| Discount on collection | Field | `Due Amount After Discount >>`, `Error calculating discount and previous due:` (log) | B |
| Payment Method(s) | Selector | `Payment Method`, `Select Payment Method`, `Please add a payment method` | B |
| Collected by (staff) | Dropdown | `Collected by (staff)`, `Select Staff Member` | B |
| Due Description / Note | Text field | `Due Description`, `Description due`, `Enter Note` | A/B |
| Date | Date picker | `Enter Date`, `Select Date` | B |
| Edit Due | Action/form | `Edit Due`; `edit_due_collection_screen.dart` | A |
| Success | Toast/receipt | `Due Collection Successful`, `Due Payment Successful`, `Thank You For Your Due Payment`, `Due Collection Memo -`, `Due Collected`, `Due Received`, `Due Paid` | A |
| Empty states | Placeholder | `Do due transaction to see due list`, `No Due Transactions Found`, `No artisan due paid records found for the selected period`, `No Worker Due Paid Records` | A |
| Date filter | Filter | `Date Range`, `Start Date`, `End Date`, `Apply Filter` (generic) | B |
| Due reminder / SMS | Action | `Error sending Due SMS notification:` (log only; button label unknown) | C |
| Aging buckets (30/60/90 days) | Filter | Not found | C |
| Partial-payment toggle | Toggle | Not found (partial implied by Remaining Due) | C |

Weak areas: list title, Tagada semantics, reminder/aging/partial UI unknown.

---

## 7. Purchase / Purchase List

Dart evidence: `Screens/Purchase/add_purchase.dart`, `purchase_products.dart`, `purchase_contact.dart`, `widget/product_card.dart`, `Screens/invoice_details/purchase_invoice_details.dart`, `Screens/Report/Screens/purchase_report_screen.dart`, `Provider/add_to_cart_purchase.dart`, `purchase_transaction_provider.dart`. No `purchase_list.dart` — list presumably inside report/transaction screens (B).

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Purchase | Form title/button | `Add Purchase`, `Home -> Purchase`, `How to add purchase?`, `Purchase Successful` | A |
| Supplier selector | Dropdown/search | `Choose a Supplier`, `Select from Parties`; `purchase_contact.dart` | A/B |
| Product search/scan | Search + scanner | `Search Product`, `Scan Purchase Product`, `Position the barcode within the frame to scan for purchase` | A |
| Item quantity / purchase price | Fields | `Enter Quantity`, `Custom Purchase Price (Optional)`, `Purchase price per unit (`, `Please enter a valid purchase price` | A/B |
| Cart | List | `add_to_cart_purchase.dart`; `Cart is empty`, `Product already in cart` (shared with Sale) | B |
| Sub Total / Discount / Tax | Summary | `Sub Total`, `Discount Amount:`, `Tax Amount`, `Total Vat` | B |
| Total Purchase / Grand Total | Summary | `Total Purchase`, `Purchase Amount`, `Purchase Value`, `Grand Total` | A/B |
| Paid Amount | Number field | `Paid Amount`, `Purchase Paid`, `Paid amount must match purchase price` | A/B |
| Purchase Due | Calculated row | `Purchase Due`, `Due Amount` | A |
| Payment Method(s) | Selector | `Payment Method`, `Select Payment Method`, `Purchase payment via`, `Edited Purchase payment via` | A/B |
| Purchase Status | Dropdown | `Purchase Status`, `Please select a purchase status` (options unknown → C) | A |
| Purchase Date / Invoice | Fields | `Purchase Date`, `Purchase Invoice #`, `Purchase - Invoice #`, `Invoice Number` | A |
| Purchase by (staff) | Dropdown | `Purchase By`, `Purchase by (staff)`, `Select Staff Member` | A |
| Note / Reference | Text fields | `Enter Note`, `Reference Number` | B |
| Purchase List (title) | Screen title | Only `Do purchase transaction to see purchase list`; no list Dart file | B |
| Empty state | Placeholder | `Do purchase transaction to see purchase list`, `No Purchase Transactions Found` | A |
| Search (list) | Search field | `Search by invoice, name, or phone` (generic); export header `SL,Invoice No,Supplier,Date,Qty,Amount` | B |
| Date filter / summary | Filter + card | `Date Range`, `Start Date`, `End Date`, `Total Purchase`, `Purchase Count`, `Purchase Report` | B |
| Purchase Details / Invoice Details | Detail title | `Purchase Details`, `Purchase Invoice Details` | A |
| Edit Purchase Invoice | Action | `Edit Purchase Invoice`, `Edited Purchase` | A |
| Purchase Return | Action/section | `Purchase Return`, `Purchase Returns`, `Purchase Return History`, `This purchase has a return recorded against it. Delete the purchase return first.` | A |
| Print/share memo | Buttons | `Purchase Memo -`, `PURCHASE RECEIPT`, `No purchase data available to generate PDF` | B |
| Expected delivery / received qty (GRN) | Fields | Not found | C |
| Purchase order (PO) distinct from purchase | Module | No `Purchase Order` label found | C |

Weak areas: list screen identity, Purchase Status options, GRN/PO concepts unknown.

---

## Cross-module shared evidence

- Payment: `Payment Method`, `Payment Method(s)`, `Select Payment Method`, `Add multiple payment methods if needed`, `Please add at least one payment method`, `Select Account`, `Bank Transfer`, `Credit Card`, `Debit Card`, `Cash In`, `Cash Out` (method option list itself B — labels exist, grouping unproven).
- Filters: `Apply Filter`, `Date Range`, `Start Date`, `End Date`, `From Date`, `To Date`, `This Week`, `This Month`, `This Year`, `Last Month`, `All Time`, `Sort by`, `Status Filter:`; Dart: `date_filter_helper.dart`, `horizontal_time_filter.dart`, `period_range_navigator.dart`, `my_data_table.dart`.
- Validation style: `Please enter …` / `Please select …` / `… is required` / `… must be at least N characters` (examples in tables above).
- Unknown everywhere (C): exact single-word buttons (`Save`/`Cancel`/`Delete` alone), status chip wording (Paid/Unpaid/Partial), sort option lists.

---

## Section 2 — Field-Level UI Evidence by Module

### Method and confidence

- Sources only: `fields/english_labels.txt` (35,807 lines; keyword hits below include non-English/debug strings that happen to contain the English keyword, so hit count ≠ usable UI labels) and `dart_files.txt` (667 Dart paths).
- **A** = exact label present in `english_labels.txt` (quoted in Evidence). **B** = inferred from a related exact label and/or a Dart file name; the field's presence/placement in that module is not directly proven. **C** = unknown — no usable label/file evidence found; listed so implementers do not invent it.
- Shared labels (e.g. `Enter Amount`, `Select Date`, `Date Range`, `Export as PDF`) are A as strings, but their use inside a specific module is B unless the label itself names the module. Such rows are marked B.
- Type guess is an interpretation of the label (input/dropdown/button/tab/filter/toggle/validation/display), not observed widget code.

Keyword-hit counts (raw, before curation): My Stock 189, Accounts 227, Transactions 278, Production 89, Loss/Profit 47, Invest/Investors 149, Reports 76, Loan/Mortgage 100, Quotations 21, Balance Transfer 4, Products Ledger 0, Warehouse 67, Parties Ledger 44, Damage 28, Stock Adjustment 20, Stock Transfer 10, Tax 95.

### 1. My Stock

Files: `Screens/my_stock/my_stock.dart`, `Screens/my_stock/low_stock_screen.dart`, `model/product_filters.dart`, `services/stock_export_service.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| My Stock | Screen title | `My Stock` | A |
| Search Product | Search input placeholder | `Search Product`; also `Search product by name or code` | A |
| Filter by Stock: | Filter label | `Filter by Stock:` | A |
| In Stock / Out of Stock / Low Stock | Filter chips or status badges | `In Stock`, `Out of Stock`, `Low Stock` | A |
| Current Stock / Available Stock / Stock Qty / Total Stock | Display column/stat | `Current Stock`, `Available Stock`, `Stock Qty`, `Total Stock` | A |
| Previous Stock / New Stock | Display (adjustment context) | `Previous Stock`, `New Stock` | A |
| Add Stock | Button | `Add Stock` | A |
| Increase Stock / Decrease Stock | Button/action | `Increase Stock`, `Decrease Stock` | A |
| Select Stock | Dropdown/picker placeholder | `Select Stock` | A |
| Select Warehouse | Dropdown (stock scoped by warehouse) | `Select Warehouse` | B |
| Low Stock Alerts / View Low Stock | Button/section | `Low Stock Alerts`, `View Low Stock`; `low_stock_screen.dart` | A |
| Global Low Stock Threshold | Numeric setting input | `Global Low Stock Threshold`; `Enter a valid threshold (0 or more)` | A |
| Alert when product stock falls below threshold | Toggle description | `Alert when product stock falls below threshold` | A |
| No low stock products / No Stock Available | Empty state | `No low stock products`, `No Stock Available` | A |
| Stock In / Stock Out / Total Stock In / Total Stock Out | Summary stats | `Stock In`, `Stock Out`, `Total Stock In`, `Total Stock Out` | A |
| Stock Report | Button/link | `Stock Report` | A |
| Export (stock) | Button | `stock_export_service.dart`; shared `Export as Excel` | B |
| Validation: stock floor | Validation message | `Stock cannot go below 0` | A |
| Validation: quantity vs stock | Validation message | `Quantity exceeds stock`; `Insufficient stock. Available:` | A |
| Sort options for stock list | — | Only shared `Sort by` found; options unknown | C |

### 2. Accounts

Files: `Screens/Accounts/screens/accounts_list.dart`, `add_accounts.dart`, `edit_account.dart`, `accounts_detail_screen.dart`, `account_card.dart`, `multiple_payment_selection_screen.dart`, `payment_selection_widget.dart`, `model/account_model.dart`, `services/account_export_service.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| My Accounts | Screen title | `My Accounts` | A |
| Add Account / Edit Account / Update Account / Delete Account | Buttons / form titles | `Add Account`, `Edit Account`, `Update Account`, `Delete Account` | A |
| Account Name | Text input | `Account Name`; placeholder-like `Please enter account name` | A |
| Account Number | Text/numeric input | `Account Number`; `Please enter account number` | A |
| Opening Balance | Numeric input | `Opening Balance`, `Opening Balance (optional)`, `Enter Opening Balance` | A |
| Account balance | Display stat | `Account balance` | A |
| Total Accounts | Summary stat | `Total Accounts` | A |
| Select Account | Dropdown placeholder | `Select Account`; `Please select an account` | A |
| Bank Transfer | Payment/account type option | `Bank Transfer` | B |
| Cash account (special, non-deletable) | Account kind / rule | `Cash account cannot be deleted` | A |
| Account type field | Dropdown | Only debug fragment `Account type "` found; option list unknown | B/C |
| Multiple payment selection | Screen/flow | `multiple_payment_selection_screen.dart`, `payment_selection_widget.dart` | B |
| Export Accounts | Button | `Export Accounts`; `account_export_service.dart` | A |
| Accounts Report | Report link | `Accounts Report` | A |
| Empty state | Empty state | `No accounts found. Add an account to get started.` | A |
| Validation: name | Validation message | `Account Name is required`; `Account Name must be at least 2 characters` | A |
| Validation: number | Validation message | `Account Number is required`; `Account Number must be at least 8 digits` | A |
| Validation: opening balance | Validation message | `Opening Balance is required` (conflicts with `(optional)` label — both present) | A |
| Delete confirmation | Dialog | `Cannot Delete Account`; `This action cannot be undone and will affect your account balance.` | A |

### 3. Transactions

Files: `Screens/Transactions/screens/transaction_list_screen.dart`, `widgets/transaction_tab_view.dart`, `widgets/filter_with_summary_section.dart`, `widgets/custom_date_range_section.dart`, `widgets/summary_section.dart`, `widgets/transaction_table_view.dart`, `Screens/transaction_details/transaction_details_screen.dart`, `services/transaction_export_service.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| All Transactions | Tab/filter | `All Transactions` | A |
| Transaction tabs by type | Tabs | `transaction_tab_view.dart`; labels `Sale Transaction`, `Purchase Transaction`, `Due transaction`, `Loan Transaction`, `Production Transaction`, `Investor Transaction`, `Income Transaction`, `Expense Transaction` | A |
| Add Income / Add Expense | Buttons / form titles | `Add Income`, `Add Expense` | A |
| Income Category / Expense Categories | Dropdown | `Income Category`, `Expense Categories` | A |
| Add Income Category / Add Expense Category | Button/dialog | `Add Income Category`, `Add Expense Category` | A |
| Income purpose (Optional) / Expense purpose (Optional) | Text input | `Income purpose (Optional)`, `Expense purpose (Optional)` | A |
| Confirm Income / Confirm Expense | Submit button | `Confirm Income`, `Confirm Expense` | A |
| Cash In / Cash Out | Summary stats / type | `Cash In`, `Cash Out`, `Cash in hand` | A |
| Daily Income & Expense Summary | Summary section | `Daily Income & Expense Summary`, `Today's Income & Expense Summary` | A |
| Period filters | Filter chips | `Today's Transactions`, `Yesterday's Transactions`, `This Week's Transactions`, `This Month's Transactions`, `This Year's Transactions`, `Last Week's Transactions`, `Last Month's Transactions`, `Last Year's Transactions`, `Custom Range Transactions` | A |
| Date Range / From Date / To Date | Date filter inputs | `Date Range`, `From Date`, `To Date`; `custom_date_range_section.dart` | A |
| Transaction Details | Detail screen title | `Transaction Details`; `transaction_details_screen.dart` | A |
| Transaction Amount / Transaction Type: / Transaction Side: | Display fields | `Transaction Amount`, `Transaction Type:`, `Transaction Side:` (`Transaction Side: Debit`, `Credit transaction`, `Debit transaction`) | A |
| Total Transaction | Summary stat | `Total Transaction` | A |
| Delete Transaction / Delete All Transactions | Buttons/dialog | `Delete Transaction`, `Delete All Transactions`, `Are you sure you want to delete this transaction?` | A |
| Export transactions | Button | `transaction_export_service.dart`; `Spreadsheet with all transactions`; shared `Export as Excel` | B |
| Empty states | Empty state | `No Transaction Found!`, `No transactions found for selected period`, `No Income Found`, `No Expense Found` | A |
| Amount / account / date inputs on Add Income/Expense form | Inputs | Shared `Enter Amount`, `Select Account`, `Select Date` exist; placement in this form unproven | B |
| Income/expense category option list | Dropdown options | Only examples `Office Expense`, `Business Expense`, `Other Income`, `Additional Income`, `Interest Income` | B |

### 4. Production

Files: `Screens/Production/add_production_screen.dart`, `production_list.dart`, `production_products.dart`, `production_contact.dart`, `widgets/add_production_output_item_widget.dart`, `Provider/production_cart_notifier.dart`, `Provider/product_output_cart_notifier.dart`, `model/production_model.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Production | Form title/button | `Add Production`; `Home -> Production -> Add Production` | A |
| Production list | List screen | `production_list.dart`; `No Production Found`, `Add production to see production list` | A/B |
| Input Items | Section (raw materials consumed) | `Input Items`; `No input items found`, `Total input items:` | A |
| Raw Material / Raw Materials | Section/label | `Raw Material`, `Raw Materials`, `Raw Cart Total:` | A |
| Used as Raw Material | Toggle/flag on product | `Used as Raw Material` | A |
| Output Items / Output Products | Section (finished goods) | `Output Items`, `Output Products`, `Total output items:` | A |
| Add Output Item | Button | `Add Output Item`; `add_production_output_item_widget.dart` | A |
| Produced Output / Product Output | Display label | `Produced Output`, `Product Output` | A |
| Labor Cost | Numeric input | `Labor Cost`; `Labor Cost is required`, `Labor Cost Type is required`, `Total Labor Cost:` | A |
| Additional Charge / Making Charge / Per Hour Charge | Numeric inputs (charge types) | `Additional Charge`, `Making Charge`, `Per Hour Charge` | B |
| Production Count | Summary stat | `Production Count` | A |
| Production Due Amount: | Display field | `Production Due Amount:` | A |
| Production By / Production by (staff) | Display/filter | `Production By`, `Production by (staff)` | A |
| Production contact/party picker | Picker | `production_contact.dart` only; label unknown | B/C |
| Barcode scan for items | Button/screen | `production_barcode_scanner_screen.dart` | B |
| Delete Production | Button/dialog | `Delete Production`, `Are you sure you want to delete this production?` | A |
| Production Invoice Details / Production Report | Detail/report links | `Production Invoice Details`, `Production Report` | A |
| Validation: empty production | Validation message | `Validation failed: No items in production` | A |
| Validation: output item | Validation message | `Validation failed: Output item product name is empty`; `Validation failed: Output item weight is invalid` | A |
| Batch commit | Action/state | `This batch has already been committed and can no longer be changed.` | B |
| Date / note / payment inputs on form | Inputs | Shared `Select Date`, `Enter Note`, `Select Payment Method` exist; placement unproven | B |

### 5. Loss/Profit

Files: `Screens/Loss_Profit/loss_profit_screen.dart`, `single_loss_profit_screen.dart`, `loss_profit_provider.dart`, `services/loss_profit_export_service.dart`. Note: many `Profit ...` labels belong to Loan/Invest (monthly profit on items), not necessarily this screen.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Loss Profit | Screen title | `Loss Profit`; `loss_profit_screen.dart` | A |
| Loss Profit Report | Report link/title | `Loss Profit Report` | A |
| Advanced Profit & Loss Analytics / Advanced Profit Analytics | Section/link | `Advanced Profit & Loss Analytics`, `Advanced Profit Analytics` | A |
| Net Profit / Net Loss | Summary stat | `Net Profit`, `Net Loss` | A |
| Total Profit / Total Loss | Summary stat | `Total Profit`, `Total Loss` | A |
| Monthly Profit | Summary/stat or period view | `Monthly Profit`, `Monthly Profit Details` | A |
| Single-item loss/profit view | Detail screen | `single_loss_profit_screen.dart` only; its fields unknown | B/C |
| Export | Button | `loss_profit_export_service.dart`; shared `Export as PDF`/`Export as Excel` | B |
| Date/period filter | Filter | Shared `Date Range`, `This Month`, `This Year` exist; use on this screen unproven | B |
| Component breakdown (sales/purchase/expense lines) | Display rows | No direct component labels found (`Total Sales`, `Total Purchase` exist app-wide only) | C |
| Gross profit / margin % | Display | No `Gross Profit` or margin label found | C |

### 6. Invest / Investors

Files: `Screens/invest/Screen/add_invest_screen.dart`, `edit_invest_screen.dart`, `invest_list.dart`, `invest_details.dart`, `invest_payment_screen.dart`, `invest_choose_screen.dart`, `add_invest_contacts.dart`, `invest_contacts.dart`, `widgets/add_invest_item_widget.dart`, `Screens/Report/Screens/invest_report_screen.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Invest (path) / Add Investor | Form title/button | `Home -> Invest -> Add Invest`, `Add Investor` | A |
| Investor Name | Text input | `Investor Name`; placeholder `Enter investor name` | A |
| Add Investor Contact / Edit Investor | Form titles | `Add Investor Contact`, `Edit Investor`; `add_invest_contacts.dart` | A |
| Add Investor Party / Investor Parties | Button/section | `Add Investor Party`, `Investor Parties`, `No Investor Parties` | A |
| Choose Investor | Picker | `Choose Investor`; `invest_choose_screen.dart` | A |
| Search by investor name or phone | Search placeholder | `Search by investor name or phone` | A |
| All Investors | Tab/filter | `All Investors` | A |
| Investor Active | Status badge/filter | `Investor Active` | A |
| Invest Amount / Investment Amount / Investor Amount | Numeric input/display | `Invest Amount`, `Investment Amount`, `Investor Amount` | A |
| Total Invest Amount / Total Investor Amount | Summary stat | `Total Invest Amount`, `Total Investor Amount` | A |
| Invest Count | Summary stat | `Invest Count` | A |
| Add Investor Item | Button | `Add Investor Item`; `add_invest_item_widget.dart` | A |
| Profit Rate (Monthly) / Profit (Monthly) | Numeric input/display on item | `Profit Rate (Monthly)`, `Profit (Monthly)`, `Profit field is required` | B |
| Investor Amount Received | Display/input | `Investor Amount Received` | A |
| Investor Collection | Screen/action (collect profit/payment) | `Investor Collection` | A |
| Investor Payment | Screen/action | `Investor Payment`; `invest_payment_screen.dart` | A |
| Investor Return / Invest Return / Return Investor Item? | Action/dialog | `Investor Return`, `Invest Return`, `Return Investor Item?` | A |
| Full-settlement return toggle | Checkbox | `Check this to return the investor item with full settlement` | A |
| Investor Details / Investor Invoice Details | Detail titles | `Investor Details`, `Investor Invoice Details` | A |
| Investor Report(s) | Report link | `Investor Report`, `Investor Reports` | A |
| Invest by (staff) | Display/filter | `Invest by (staff)` | A |
| Empty states | Empty state | `No Investors Found`, `Add your first investor to get started`, `No items stored in this investor` | A |
| Validation: name | Validation message | `Investor name is required`; `Investor with this name already exists` | A |
| Phone input on investor contact | Text input | Implied by `Search by investor name or phone`; exact field label not isolated | B |

### 7. Reports (each report + filters)

Files: `Screens/Report/reports.dart`, `Screens/Report/Screens/*_report_screen.dart`, `Screens/Report/due_reports/screens/due_reports_screen.dart`, `services/general_report_export_service.dart`.

Reports with direct label evidence (A): `Accounts Report`, `Artisan Ledger Report`, `Asset Report`, `Customer Due Collection Report`, `Damage Report`, `Due Report`/`Due Reports`, `Expense Report`, `Fraud Risk Report`, `HRM Report`, `Income Report`, `Investor Report`, `Item Wise Sales Report`, `Ledger Report`, `Loan Report`, `Loss Profit Report`, `Production Report`, `Purchase Report`, `Purchase Return Report`, `Sale Report`, `Sale Return Report`/`Sales Return Report`, `Sales Report`, `Stock Adjustment Report`, `Stock Report`, `Supplier Due Paid Report`, `Supplier Ledger Report`, `Tax Report`, `Transactions Report`, `Wholesaler Ledger Report`, `Worker Due Paid Report`.

Reports from Dart file names only (B): product report (`product_report_screen.dart`), product history (`product_history_screen.dart`), artisan due paid (`artisan_due_paid_report_screen.dart`). Customer ledger report has file `customer_ledger_report_screen.dart` but no exact `Customer Ledger Report` label was isolated (B).

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Reports & Stats / Reports & More | Hub title/section | `Reports & Stats`, `Reports & More`; `reports.dart` | A |
| Open Reports | Button | `Open Reports` | A |
| Report Summary | Section | `Report Summary` | A |
| Date Range / From Date / To Date | Filter inputs | `Date Range`, `From Date`, `To Date`, `Select Start Date`, `SELECT END DATE` | B |
| Period presets | Filter chips | `This Week`, `This Month`, `This Year`, `Last Week`, `Last Month`, `Last Year`, `Custom Range` | B |
| Select Metrics to Display | Multi-select filter | `Select Metrics to Display` | A |
| Sort by | Sort control | `Sort by` (options unknown) | A/C |
| Filter by Stock: | Filter (stock report) | `Filter by Stock:` | A |
| Export Report / Export to PDF Report | Buttons | `Export Report`, `Export to PDF Report`; shared `Export as Excel`, `Export as CSV`, `Export Options` | A/B |
| Reports Detail Permissions | Permission setting | `Reports Detail Permissions` | A |
| Generating report... | Loading state | `Generating report...` | A |
| Per-report filters (party/product/account pickers) | Filters | No report-specific filter labels isolated beyond above | C |

### 8. Loan / Mortgage

Files: `Screens/Loan/add_loan.dart`, `loan_list.dart`, `loan_contacts.dart`, `widget/add_loan_item_widget.dart`, `Screens/loan/edit_loan.dart`, `loan_details.dart`, `loan_collection_screen.dart`, `model/loan_model.dart`, `model/loan_item.dart`. "Mortgage" appears only in debug strings (`MORTGAGE RECEIPT`, `MORTGAGE NOTIFIER: Fetching metrics for date range:`), suggesting loan = mortgage internally; no user-facing `Mortgage` title found.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Loan / Edit Loan | Form titles/buttons | `Add Loan`, `Edit Loan` | A |
| Loan Amount | Numeric input | `Loan Amount`; `Enter loan amount to add payment methods` | A |
| Interest Rate | Numeric input | `Interest Rate` | A |
| Profit Rate (Monthly) / Monthly Profit | Numeric input/display | `Profit Rate (Monthly)`, `Monthly Profit`, `Loan Profit` | B |
| Loan Parties / No Loan Parties | Section/empty state | `Loan Parties`, `No Loan Parties`; `loan_contacts.dart` | A |
| Add loan item | Button | `add_loan_item_widget.dart`; `Validation failed: No items in loan` | B |
| Loan Active / Loan Completed | Status badges/filters | `Loan Active`, `Loan Completed`, `Active loans`, `Expired loans` | A |
| All Loans | Tab/filter | `All Loans` | A |
| Loan Count | Summary stat | `Loan Count` | A |
| Loan Collection | Screen/action | `Loan Collection`; `loan_collection_screen.dart` | A |
| Loan Payment | Screen/action | `Loan Payment` | A |
| Loan Return / Return Loan Item? | Action/dialog | `Loan Return`, `Return Loan Item?`, `Loan Returned Successfully` | A |
| Full-settlement return toggle | Checkbox | `Check this to return the loan item with full settlement` | A |
| Loan Details / Loan Invoice Details | Detail titles | `Loan Details`, `Loan Invoice Details` | A |
| Loan Report(s) | Report link | `Loan Report`, `Loan Reports` | A |
| Loan by (staff) / Loan To / Loan User | Display fields | `Loan by (staff)`, `Loan To`, `Loan User` | A |
| Empty state | Empty state | `Add a loan transaction to see the loan list`, `No Loan Transactions Found` | A |
| Validation: amount/items | Validation message | `Validation failed: Invalid loan amount`; `Validation failed: No items in loan` | A |
| Validation: collection | Validation message | `Please enter paid amount or return the loan to proceed` | A |
| Due date / installment / EMI / collateral fields | Inputs | No such labels found | C |
| Borrower name/phone field labels | Inputs | Party flow exists (`loan_contacts.dart`); exact labels not isolated | B/C |

### 9. Quotations

Files: `Screens/Quotation/quotation_create_screen.dart`, `quotation_list_screen.dart`, `quotation_details_screen.dart`, `model/quotation_model.dart`, `repository/quotation_repo.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| New Quotation | Form title/button | `New Quotation`; `quotation_create_screen.dart` | A |
| Edit Quotation | Form title | `Edit Quotation` | A |
| Save Quotation / Save as Quotation | Submit buttons | `Save Quotation`, `Save as Quotation` | A |
| Quotation # / Quotation For: | Display fields | `Quotation #`, `Quotation For:` | A |
| Valid Until | Date input/display | `Valid Until` | A |
| Estimate Product Value | Numeric input | `Estimate Product Value`; `Enter estimated product value (optional)` | A |
| Convert to Sale | Button | `Convert to Sale`; `Create a sale from this quotation? Stock and due will be updated.` | A |
| Converted/expired states | Status/validation | `This quotation has already been converted to a sale.`; `This quotation has expired and cannot be converted.` | A |
| Quotation by (staff) | Display/filter | `Quotation by (staff)` | A |
| Empty state | Empty state | `No quotations yet` | A |
| Customer picker / product items / discount / totals | Inputs/sections | Shared labels exist (`Choose a Customer`, `Search Product`, `Grand Total`); quotation-specific placement unproven | B |
| Terms & conditions on quotation | Text/display | Shared `Enter terms and conditions...` exists; placement unproven | B |

### 10. Balance Transfer

File: `Screens/BalanceTransfer/balance_transfer_screen.dart` (only file). Weakest module: 4 keyword hits.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Balance Transfer | Screen title | `Balance Transfer` | A |
| From Account | Dropdown | `From Account`; `Select source account` | A |
| To Account | Dropdown | `To Account`; `Select destination account` | A |
| Amount input | Numeric input | Shared `Enter Amount` exists; no transfer-specific amount label | B |
| Date / note inputs | Inputs | Shared `Select Date`, `Enter Note` exist; placement unproven | B |
| Validation: both accounts | Validation message | `Select both accounts` | A |
| Validation: distinct accounts | Validation message | `From and To accounts must be different` | A |
| Submit button label / transfer history list | Button/list | No label/file found | C |

### 11. Products Ledger

No `Product Ledger`/`Products Ledger`/`Stock Ledger` label exists (0 hits). Nearest evidence is product history/report screens.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Product history screen | Screen (ledger-like) | `Screens/Report/Screens/product_history_screen.dart` | B |
| Product report screen | Screen | `Screens/Report/Screens/product_report_screen.dart` | B |
| Stock In / Stock Out movement rows | Display rows | `Stock In`, `Stock Out`, `Total Stock In`, `Total Stock Out` (module attribution unproven) | B |
| Product picker/search | Search input | Shared `Search Product` | B |
| Date filter / export | Filter/button | Shared `Date Range`, `Export as Excel`; `stock_export_service.dart` | B |
| Opening/closing balance columns, running balance | Table columns | No labels found | C |
| Ledger title as shown to user | Title | Unknown — do not assume "Products Ledger" is UI text | C |

### 12. Warehouse

Files: `Screens/Warehouse/warehouse_list.dart`, `add_warehouse.dart`, `edit_warehouse.dart`, `warehouse_details.dart`, `warehouse_model.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Warehouse / Edit Warehouse | Form titles/buttons | `Add Warehouse`, `Edit Warehouse`; `Home -> Warehouse -> Add Warehouse` | A |
| Warehouse Name | Text input | `Warehouse Name` | A |
| All Warehouses | Tab/filter/list title | `All Warehouses` | A |
| Main Warehouse | Default warehouse name/badge | `Main Warehouse`; `Default warehouse created successfully` | A |
| No Warehouse (Tap to Add) | Empty-state button | `No Warehouse (Tap to Add)` | A |
| Products in this Warehouse | Detail section | `Products in this Warehouse`; `This warehouse doesn't have any products yet.` | A |
| Select Warehouse | Dropdown placeholder | `Select Warehouse` | A |
| Warehouse management / Warehouse & Stock Mgmt | Section titles | `Warehouse management`, `Warehouse & Stock Mgmt` | A |
| Delete warehouse | Dialog | `Are you want to delete this warehouse??` | A |
| Validation: duplicate | Validation message | `Warehouse Already Exists` | A |
| Address / capacity inputs | Inputs | Shared `Enter Address`, `Enter capacity` exist; warehouse-form placement unproven | B/C |
| Set-as-default toggle | Toggle | Implied by default-warehouse strings; no toggle label found | B/C |

### 13. Parties Ledger

Files: `Screens/Legder/screen/ledger_screen.dart` (note spelling `Legder`), `customer_ledger_details_screen.dart`, `supplier_ledger_details_screen.dart`, `artisan_ledger_details_screen.dart`, matching `*_ledger_report_screen.dart`, `Screens/Contacts/widget/customer_ledger_section.dart` etc. Distinct from Staff Ledger (`Screens/StaffLedger/...`, label `Staff Ledger`).

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Parties Ledger | Screen title | `Parties Ledger` | A |
| Ledger Report | Report link | `Ledger Report` | A |
| Artisan Ledger Report / Supplier Ledger Report / Wholesaler Ledger Report | Report links | `Artisan Ledger Report`, `Supplier Ledger Report`, `Wholesaler Ledger Report` | A |
| Customer ledger | Section/report | `customer_ledger_details_screen.dart`, `customer_ledger_report_screen.dart` (no exact title label isolated) | B |
| Artisan Ledger Details / Supplier Ledger Details / Wholesaler Ledger Details | Detail titles | `Artisan Ledger Details`, `Supplier Ledger Details`, `Wholesaler Ledger Details` | A |
| Ledger Details / Detailed ledger | Detail title/section | `Ledger Details`, `Detailed ledger` | A |
| Open Ledger / Check ledger | Buttons | `Open Ledger`, `Check ledger` | A |
| Party-type tabs (customer/supplier/artisan/wholesaler) | Tabs | Separate detail/report files per type; tab labels unproven. Shared `All Parties`, `All Party` exist | B |
| Search parties | Search input | `Search all parties by name or phone` | B |
| Export ledger | Button | `Export from the Transactions tab for unified ledger.`; ledger PDF generators `ledger_pdf_generator.dart` | A/B |
| Empty state | Empty state | `No Parties Ledger Found`; `Click the button below to add parties ledger` | A |
| Balance/due columns, date filter | Table/filter | Shared `Due Amount`, `Date Range` exist; ledger placement unproven | B |
| Add-entry form fields | Inputs | No party-ledger form labels isolated | C |

### 14. Damage

Files: `Screens/Damage/add_damage_screen.dart`, `damage_list_screen.dart`, `damage_constants.dart`, `widgets/damage_category_selector.dart`, `widgets/damage_photo_picker.dart`, `widgets/damage_summary_card.dart`, `model/damage_model.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Add Damage Report / Create Damage Report | Form titles/buttons | `Add Damage Report`, `Create Damage Report`; `Home -> Damage -> Add Damage` | A |
| Add Damaged Products | Button/section | `Add Damaged Products` | A |
| Select Damage Category | Dropdown | `Select Damage Category`; `damage_category_selector.dart` | A |
| Fire Damage / Water Damage | Category options (partial list) | `Fire Damage`, `Water Damage` — full category list in `damage_constants.dart`, not in labels | A/C |
| Damage Quantity | Numeric input | `Damage Quantity`; placeholder `Enter Damage Quantity`; display `Qty Damaged:` | A |
| Damage Photos (Optional) | Photo picker | `Damage Photos (Optional)`; `Add photos of the damaged items as evidence`; `damage_photo_picker.dart` | A |
| Damage History | List/section | `Damage History`; `damage_list_screen.dart` | A |
| Approve Damage Report? / Reject Damage Report? | Action dialogs | `Approve Damage Report?`, `Reject Damage Report?` | A |
| Pending/approved/rejected tabs | Tabs/filters | `No pending damage reports`, `No approved damage reports`, `No rejected damage reports` | A |
| Damage Report Submitted | Success message | `Damage Report Submitted` | A |
| Stock effect on approval/deletion | Rule text | `Stock will be deducted after approval`; `This report is APPROVED. Deleting it will ADD the stock back to inventory.` | A |
| Validation: category | Validation message | `Please select a damage category` | A |
| Reason/note input | Text input | Shared `Enter reason or additional notes` exists; placement unproven | B |
| Rejection reason input | Text input | Shared `Enter rejection reason`, `Please provide a reason for rejection:` | B |

### 15. Stock Adjustment

Files: `Screens/StockAdjustment/add_stock_adjustment.dart`, `stock_adjustment_list.dart`, `provider/stock_adjustment_provider.dart`, `model/stock_adjustment_model.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Stock Adjustment | Screen title | `Stock Adjustment`; `Home -> Stock Adjustment -> Add Stock Adjustment` | A |
| New Adjustment | Button/form title | `New Adjustment` | A |
| Adjustment Type | Dropdown | `Adjustment Type` (option list not isolated) | A/C |
| Increase Stock / Decrease Stock | Likely adjustment-type options/actions | `Increase Stock`, `Decrease Stock` | B |
| Previous Stock / New Stock | Display fields | `Previous Stock`, `New Stock` | B |
| Stock Adjustment Report | Report link | `Stock Adjustment Report` | A |
| Adjustment saved successfully / Adjustment deleted | Toasts | `Adjustment saved successfully`, `Adjustment deleted`, `Stock adjustment completed` | A |
| Empty state | Empty state | `No Adjustment Found` | A |
| Product picker / quantity input | Inputs | Shared `Search Product`, `Enter Quantity` exist; placement unproven | B |
| Reason/note input | Text input | Shared `Enter Note` exists; placement unproven | B |
| Validation messages specific to adjustment | Validation | None isolated (shared `Stock cannot go below 0` may apply) | C |

### 16. Stock Transfer

Files: `Screens/StockTransfer/create_stock_transfer.dart`, `stock_transfer_list.dart`, `model/stock_transfer_model.dart`, `repo/stock_transfer_repo.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Stock Transfer | Screen title | `Stock Transfer` | A |
| Create Stock Transfer | Form title/button | `Home -> Stock Transfer -> Create Stock Transfer`; `create_stock_transfer.dart` | A |
| From Warehouse | Dropdown | `From Warehouse`; `Select Source Warehouse` | A |
| To Warehouse | Dropdown | `To Warehouse`; `Select Destination Warehouse` | A |
| Validation: source first | Validation/guard message | `Select Source Warehouse First` | A |
| Transfer list/history | List screen | `stock_transfer_list.dart` only; title/labels unknown | B/C |
| Product items + quantity inputs | Inputs/section | Shared `Search Product`, `Enter Quantity` exist; placement unproven | B |
| Date/note inputs, submit label | Inputs/button | No transfer-specific labels found | C |
| Same-warehouse validation | Validation | No equivalent of accounts' `From and To accounts must be different` found for warehouses | C |

### 17. Tax Rates / Groups

Files: `Screens/TaxRates/tax_rates_list.dart`, `add_tax_rate.dart`, `add_tax_group.dart`, `model/tax_rate_model.dart`, `model/tax_group_model.dart`, `Screens/Products/tax_keys.dart`.

| Field/Label | Type guess | Evidence (exact label/file) | Confidence |
|---|---|---|---|
| Tax Rates | Screen title | `Tax Rates`; `Manage your Tax rates`; `Home -> Tax Rates -> Add Tax Rate or Tax Group` | A |
| Add Tax Rate / Edit Tax Rate / Update Tax Rate / Delete Tax Rate | Buttons/form titles | `Add Tax Rate`, `Edit Tax Rate`, `Update Tax Rate`, `Delete Tax Rate` | A |
| Tax Rate Information | Form section | `Tax Rate Information` | A |
| Tax Rate Name | Text input | `Tax Rate Name`; placeholder `Enter tax rate name (e.g., VAT, GST, Sales Tax)` | A |
| Tax Rate (%) | Numeric input | `Tax Rate (%)`, `Tax Rate %`; placeholder `Enter tax rate percentage (e.g., 15.5)`; also `Enter Tax rate` | A |
| Add Tax Group / Add New Tax Group / Edit Tax Group / Update Tax Group / Delete Tax Group | Buttons/form titles | `Add Tax Group`, `Add New Tax Group`, `Edit Tax Group`, `Update Tax Group`, `Delete Tax Group` | A |
| Tax Group Information | Form section | `Tax Group Information` | A |
| Tax Group Name | Text input | `Tax Group Name`; placeholder `Enter tax group name (e.g., GDP, Combined Tax)` | A |
| Select Tax Rates (sub-taxes in group) | Multi-select | `Select Tax Rates`; `No Sub Tax selected`; `Please select at least one tax rate` | A |
| Total Tax Rate: | Computed display | `Total Tax Rate:` | A |
| Select Tax / No Tax | Dropdown (product/invoice context) | `Select Tax`, `No Tax` | A |
| Tax Type: / Inc. Tax: / Exc. Tax: | Toggle/options (inclusive vs exclusive) | `Tax Type:`, `Inc. Tax:`, `Exc. Tax:` | A |
| Tax Amount / Total VAT: | Display fields | `Tax Amount`, `Total VAT:`, `Total Vat` | A |
| Tax Report | Report link | `Tax Report` | A |
| Empty states | Empty state | `Add your first tax rate to get started`; `No tax rates available. Please add tax rates first.`; `No tax data found` | A |
| Validation: rate name | Validation message | `Tax rate name is required`; `Tax rate name must be at least 2 characters` | A |
| Validation: rate value | Validation message | `Tax rate is required`; `Tax rate cannot be negative` | A |
| Validation: group name | Validation message | `Tax group name is required`; `Tax group name must be at least 2 characters` | A |
| Delete confirmations | Dialogs | `Are you sure you want to delete this tax rate?`; `Are you sure you want to delete this tax group?` | A |

### Weak areas / unknowns (do not invent)

- **Balance Transfer** (4 hits, 1 file): only title + From/To account + two validations are A; amount/date/note/submit/history are B/C.
- **Products Ledger** (0 hits): no such UI label; only `product_history_screen.dart` / `product_report_screen.dart` (B). Title, columns, running balance unknown.
- **Stock Transfer**: warehouses A; items, quantity, date, note, submit, list labels C/B.
- **Quotations**: header fields A; customer/items/discount/totals/terms only shared-label B.
- **Loss/Profit**: headline stats A; component breakdown, gross/margin, filters, single-item screen fields B/C. Many profit labels belong to Loan/Invest items.
- **Accounts**: account-type option list unknown (only debug fragment); opening-balance required-vs-optional labels conflict.
- **Loan/Mortgage**: no due-date/installment/EMI/collateral labels; "Mortgage" only in debug strings.
- **Damage**: category list partial (`Fire Damage`, `Water Damage`); rest is in `damage_constants.dart`, absent from labels.
- **Reports**: report names strong (A); per-report filters mostly C beyond shared date/export/metrics labels.
- **Warehouse/Parties Ledger/Stock Adjustment**: core titles A; secondary form fields (address, capacity, ledger columns, adjustment reason/options) B/C.

---

# Section 3 — Field-level UI evidence: Staff, Barcode, HRM, Asset, Warranty, Printer, Dashboard, Online Shop, Settings, Auth, AI, Home/Nav

Sources only: `fields/english_labels.txt` (35,807 lines; despite the name it contains non-English leakage, debug/log strings, and truncated strings — those are excluded below unless noted) and `dart_files.txt` (667 Dart paths). No other source was used. Short UI labels are quoted verbatim; nothing is paraphrased into a label that does not exist.

Confidence: **A** = exact label present in `english_labels.txt`. **B** = inferred from related labels and/or Dart file names (the screen/tab/field plausibly exists, but the exact wording is not in the labels file). **C** = unknown — no evidence in either file; listed so it is not invented later.

Raw grep-hit counts (keyword patterns per module; includes translation leakage and debug strings, so they overstate usable English UI labels) and Dart-file counts (patterns overlap between modules, e.g. Staff includes StaffLedger files):

| Module | Raw label hits | Dart files matching |
|---|---|---|
| Staff | 70 | 46 (incl. StaffLedger) |
| Staff Ledger | 6 | 41 |
| Barcode (scan + label generation) | 59 | 4 |
| HRM | 43 | 13 |
| Asset Management | 71 | 9 |
| Warranty | 4 | 1 |
| Printer Settings | 246 | 7 |
| Dashboard metrics | 49 | 24 |
| Online Shop admin | 174 | 20 |
| Settings | 113 | 40 |
| Auth / onboarding / register | 40 | 11 |
| AI assistant | 17 | 10 |
| Home grid / drawer / bottom nav | 99 (mostly `Home -> …` breadcrumbs) | 10 |

General caveats that apply to every module:

- Single-word labels are largely **absent** from `english_labels.txt`: exact-match checks for `Home`, `Dashboard`, `POS`, `Sales`, `Purchase`, `Products`, `Contacts`, `Reports`, `Settings`, `Menu`, `More`, `Profile`, `Notifications`, `Language`, `Currency`, `Save`, `Cancel`, `Delete`, `Search`, `Filter` all returned **not present**. So generic buttons and bottom-nav wording cannot be quoted (C) even where the screens certainly exist (B from Dart files).
- Placeholder inventories that do exist: 108 `Enter …`, 72 `Select …`, 59 `Please enter/select …`, 27 `Search …` labels. Module tables below pull the relevant ones.
- Several labels carry truncation artifacts from string extraction (e.g. `Asset Status9`, `Enter PIN to unlock1`, `Shop is LIVE,`, `Check OutK`). Flagged where used.

---

## 1. Staff

Dart evidence: `Provider/sub_user_provider.dart`, `helper_function/staff_session.dart`, `Screens/Contacts/widgets/assigned_staff_field.dart`, `Screens/Sales/widgets/sale_staff_field.dart`, `Screens/Contacts/screens/worker_details.dart`. There is no dedicated `Screens/Staff/` folder; staff CRUD appears to live inside Contacts/StaffLedger/sub-user flows (B).

| Field / Label | Type guess | Evidence (exact label / file) | Confidence |
|---|---|---|---|
| Add Staff | Form title / button | `Add Staff` | A |
| Edit Staff | Form title / button | `Edit Staff`, also `Edit staff` | A |
| Delete Staff | Button / confirm | `Delete Staff` | A |
| All Staff | List title / filter tab | `All Staff` | A |
| Search staff | Search placeholder | `Search staff` | A |
| Select Staff Member | Dropdown placeholder | `Select Staff Member` | A |
| Assign Staff | Button / picker title | `Assign Staff` | A |
| Assigned staff | Field label (on contact/sale) | `Assigned staff`; file `assigned_staff_field.dart` | A |
| Staff Assigned / Staff Unassigned | Status chip | `Staff Assigned`, `Staff Unassigned` | A |
| No staff members found. | Empty state | `No staff members found.` | A |
| Staff added | Success toast | `Staff added` | A |
| Error loading staff | Error state | `Error loading staff` | A |
| How to add staff? | Help / training link | `How to add staff?` | A |
| Switch staff? / Switch to this staff | Confirm dialog | `Switch staff?`, `Switch to this staff` | A |
| Only owner or admin can switch staff | Permission message | `Only owner or admin can switch staff` | A |
| Staff mode: | Mode indicator (value unknown) | `Staff mode:` | A |
| Shared (all staff) | Visibility option | `Shared (all staff)` | A |
| User Role / Select User Role | Dropdown field | `User Role`, `Select User Role` | A |
| All Permission / Basic Permissions / Reports Detail Permissions | Permission preset options | `All Permission`, `Basic Permissions`, `Reports Detail Permissions`; file `model/permission_model.dart` | A |
| Sub-user email not found / Sub-user does not exist | Validation / error | `Sub-user email not found`, `Sub-user does not exist` | A |
| Multi-User & 3 Staff Accounts | Plan feature label | `Multi-User & 3 Staff Accounts` | A |
| Full Name, Email Address, Phone Number, Password, Confirm Password as staff-form fields | Text fields | Labels exist generically (`Full Name`, `Email Address`, `Enter Phone Number`, `Confirm Password`) but no label ties them to the staff form specifically | B |
| NID (Optional) as staff field | Text field | `NID (Optional)`, `Enter NID (Optional)` exist; module attribution unknown (could be contact/worker) | B |
| Worker list: Choose a Worker / Select Worker / Search workers by name or phone / No Workers Found / Worker Details | List + search + detail | `Choose a Worker`, `Select Worker`, `Search workers by name or phone`, `No Workers Found`, `Worker Details` | A |
| Click the button below to add a worker | Empty-state CTA text | `Click the button below to add a worker` | A |
| Worker Payment / Payment to Worker / Worker payment via / Worker Chg. Type / Worker Due Paid Report / No Worker Due Paid Records | Payment form + report | Exact labels as listed | A |
| Worker deleted successfully / Failed to delete worker | Toasts | Exact labels as listed | A |
| Staff Salary | Field / menu entry | `Staff Salary` (also HRM, §4) | A |
| Commission per staff | Field | Only `Commission Tier` exists; no staff link in label | C |
| Staff phone/email/password validation wording specific to staff form | Validation | Not present (generic auth validation only, §11) | C |
| Staff avatar/photo, joining date, address fields | Form fields | No labels | C |

Attribution labels showing staff is stamped on transactions (all A): `Sale by (staff)`, `Purchase by (staff)`, `Due`-adjacent `Collected by (staff)`, `Payment by (staff)`, `Entry by (staff)`, `Loan by (staff)`, `Invest by (staff)`, `Production by (staff)`, `Quotation by (staff)`, `Return by (staff)`.

## 2. Staff Ledger

Dart evidence is strong (41 files under `Screens/StaffLedger/`: `staff_ledger_screen.dart`, `staff_ledger_details_screen.dart`, `staff_ledger_manager.dart`, `staff_activity_screen.dart`, 8 providers/repos, 8 tab widgets, summary/filter widgets) but label evidence is the thinnest of any large module: only 6 raw hits.

| Field / Label | Type guess | Evidence (exact label / file) | Confidence |
|---|---|---|---|
| Staff Ledger | Screen title / home-grid entry | `Staff Ledger` | A |
| No Staff Ledger Found | Empty state | `No Staff Ledger Found` | A |
| Click the button below to add staff ledger | Empty-state CTA text | `Click the button below to add staff ledger` | A |
| Sale tab | Tab | `widgets/sale_tab_widget.dart` + `staff_sale_provider.dart` | B |
| Purchase tab | Tab | `widgets/purchase_tab_widget.dart` + `staff_purchase_provider.dart` | B |
| Due tab | Tab | `widgets/due_tab_widget.dart` + `staff_due_transaction_provider.dart` | B |
| Loan tab | Tab | `widgets/loan_tab_widget.dart` + `staff_loan_provider.dart` | B |
| Income tab | Tab | `widgets/income_tab_widget.dart` | B |
| Expense tab | Tab | `widgets/expense_tab_widget.dart` | B |
| Investor tab | Tab | `widgets/investor_tab_widget.dart` + `staff_investor_provider.dart` | B |
| Production tab | Tab | `widgets/production_tab_widget.dart` + `staff_production_provider.dart` | B |
| Summary section / summary cards | Summary header | `widgets/summary_section.dart`, `summary_card_shimmer.dart`; no summary metric labels with "staff" in them | B |
| Date filter | Filter control | `widgets/filter_date_selector.dart`; generic `Select Date` / `Start Date` / `End Date` exist | B |
| Staff activity screen | Screen | `Screens/staff_activity_screen.dart` + `repo/staff_activity_repo.dart`; no "Staff Activity" label | B |
| Empty transaction view | Empty state per tab | `widgets/empty_transaction_view.dart`; wording unknown | B |
| Tab order, exact tab wording, summary metric names (e.g. total sale by staff) | Tabs / metrics | No labels | C |
| Add-entry form fields for a staff ledger entry | Form | No labels (the CTA above implies an add flow) | C |
| Export / PDF share for staff ledger | Button | No staff-ledger export label or Dart file (other ledgers have PDF generators; StaffLedger does not) | C |

## 3. Barcode (scan + label generation)

Dart: `Screens/Barcode/barcode_generate.dart`, `Screens/Barcode/barcode_pdf.dart`, `Screens/Sales/sale_barcode_scanner.dart`, `Screens/Production/widgets/production_barcode_scanner_screen.dart`.

| Field / Label | Type guess | Evidence (exact label / file) | Confidence |
|---|---|---|---|
| Barcode Generate | Screen title | `Barcode Generate`; breadcrumb `Home -> Barcode -> Generate Barcode` | A |
| Search products to generate barcodes | Search placeholder | `Search products to generate barcodes` | A |
| Barcode Options | Options section / dialog title | `Barcode Options` | A |
| Barcode Preview | Preview section | `Barcode Preview` | A |
| Print Barcode | Button | `Print Barcode` | A |
| Barcode generated successfully | Success toast | `Barcode generated successfully` | A |
| How to generate barcode? | Help link | `How to generate barcode?` | A |
| Maximum 200 copies. Tap number to type. | Copies stepper hint (label printing) | `Maximum 200 copies. Tap number to type.` | A |
| Select Print Size / Select Print Format | Dropdowns (label print) | `Select Print Size`, `Select Print Format` | A |
| Labels & Tags / Label Variant / Variant Label | Label-type options | `Labels & Tags`, `Label Variant`, `Variant Label` | A |
| Show barcode / Show QR code / Show QR & Shop Link | Toggles (on label/invoice) | `Show barcode`, `Show QR code`, `Show QR & Shop Link` | A |
| Scan Barcode | Button / screen title | `Scan Barcode` | A |
| Barcode scanner | Screen title | `Barcode scanner` | A |
| Scan Product Barcode / Scan Sale Product / Scan Purchase Product / Scan product QR code | Scanner titles per flow | Exact labels as listed | A |
| Position barcode inside the frame | Scanner overlay instruction | `Position barcode inside the frame` | A |
| Position the barcode within the frame to add to sale | Scanner overlay (sale) | Exact label | A |
| Position the barcode within the frame to scan for purchase | Scanner overlay (purchase) | Exact label | A |
| Scan or enter code | Manual-entry placeholder | `Scan or enter code` | A |
| Enter Product Code Or Scan | Manual-entry placeholder | `Enter Product Code Or Scan` | A |
| Use the search bar or scan a barcode to find products | Hint text | Exact label | A |
| Failed to scan barcode | Error toast | `Failed to scan barcode` | A |
| A variant with this barcode already exists! | Validation | Exact label | A |
| Barcode matches parent product code! | Validation | Exact label | A |
| Libre Barcode 39 Extended / Libre Barcode 39 Extended Text | Barcode font/symbology names (internal) | Exact labels; whether user-selectable is unknown | A (label) / C (UI exposure) |
| Thermal & Barcode Printing | Feature/plan label | `Thermal & Barcode Printing` | A |
| Label size values (mm presets), labels-per-row, show price/name toggles on label | Form fields | No labels (`Select Print Size` implies presets, values unknown) | C |
| Torch/flash, camera switch, scan history | Scanner controls | No labels | C |
| Barcode value field on product form (exact wording) | Text field | No `Barcode` field label alone; only generation/scan labels above | C |

## 4. HRM (attendance / department / designation / holiday / leave / payroll)

Dart: `Screens/HRM/hrm_screen.dart` plus `attendance/`, `department/`, `designation/`, `holiday/`, `leave/`, `payroll/` each with screen + model (13 files). Label coverage is title/empty-state heavy; form-field coverage is minimal.

| Field / Label | Type guess | Evidence (exact label / file) | Confidence |
|---|---|---|---|
| HRM & staff management / HRM & Staff Salary Mgmt / Multi-User & HRM | Module / plan labels | Exact labels as listed | A |
| HRM Report | Report title | `HRM Report` | A |
| Mark Attendance | Screen / button | `Mark Attendance` | A |
| Marking attendance for: | Form header (employee context) | `Marking attendance for:` | A |
| Staff Present | Attendance status / count | `Staff Present` | A |
| Check In / Check Out | Time fields | `Check In`; `Check Out` appears inside CSV header `Employee Name,Date,Check In,Check Out` (standalone label is truncated `Check OutK`) | A |
| Employee Name / Select Employee / Please select employee / Please enter employee name | Picker + validation | Exact labels as listed | A |
| No Attendance Records Found / No attendance records in selected range | Empty states | Exact labels as listed | A |
| Are you sure you want to delete this attendance record? | Confirm dialog | Exact label | A |
| Attendance export columns | CSV header | `Employee Name,Date,Check In,Check Out` | A |
| Manage Departments / Add Department / Delete Department | Screen + buttons | Exact labels as listed | A |
| Department Name / Please enter department name / Department Added / No Departments Found | Field + validation + toast + empty state | Exact labels as listed | A |
| Manage Designations / Add Designation / Delete Designation | Screen + buttons | Exact labels as listed | A |
| Designation Name / Please enter designation name / Designation Added / No Designations Found | Field + validation + toast + empty state | Exact labels as listed | A |
| Manage Holiday / Add Holiday / Delete Holiday | Screen + buttons | Exact labels as listed | A |
| Holiday Name / Please enter holiday name / Holiday Added / No Holidays Found | Field + validation + toast + empty state | Exact labels as listed | A |
| Holiday dates overlap with an existing holiday | Validation | Exact label | A |
| Are you sure you want to delete this holiday? | Confirm dialog | Exact label | A |
| Manage Leave / Apply Leave / Delete Leave | Screen + buttons | Exact labels as listed | A |
| Leave Type / Please enter leave type | Field + validation | `Leave Type`, `Please enter leave type` | A |
| Applying leave for: | Form header | `Applying leave for:` | A |
| Leave Applications / No Personal Leave Applications | List titles / empty state | Exact labels as listed | A |
| Leave Applied | Success toast | `Leave Applied` | A |
| Leave dates overlap with an existing leave application | Validation | Exact label | A |
| Payroll Management | Screen title | `Payroll Management` | A |
| Generate Payroll | Button | `Generate Payroll` | A |
| Payroll Saved / Duplicate Payroll / Payroll already generated for | Toasts / validation | Exact labels as listed | A |
| No Payroll Records Found | Empty state | `No Payroll Records Found` | A |
| Staff Salary | Field / menu entry | `Staff Salary` | A |
| Warehouse, HRM & Production! | Plan feature label | Exact label | A |
| Attendance statuses beyond Present (Absent / Late / Half Day) | Status options | No labels | C |
| Leave start/end date, reason, status (pending/approved/rejected), approver | Form fields / chips | No labels (generic `Start Date`/`End Date` exist but unattributed) | C |
| Payroll month picker, basic salary, allowances, deductions, bonus, net/gross pay | Form fields | No labels at all | C |
| Department/designation description, head, employee count fields | Form fields | Only the Name fields above | C |
| Holiday date / date-range field wording | Date field | No label (overlap validation implies dates exist) | B (existence) / C (wording) |
| Employee master form (joining date, department/designation assignment) | Form | No labels; employee appears to be the Staff record (§1) | B / C |

## 5. Asset Management

Dart: `Screens/AssetManagement/` (`add_asset.dart`, `edit` via `asset_details.dart`/`asset_list.dart`, `add_asset_category.dart`, `asset_category_list.dart`, models, provider) + `Repository/asset_repo.dart`.

| Field / Label | Type guess | Evidence (exact label / file) | Confidence |
|---|---|---|---|
| Asset Management | Screen / grid title | `Asset Management`; breadcrumb `Home -> Asset Management -> Add Asset` | A |
| Add Asset / Edit Asset / Delete Asset | Form titles / buttons | Exact labels as listed | A |
| Asset Details | Detail screen title | `Asset Details` | A |
| Asset Name | Text field | `Asset Name` | A |
| Asset Category / Asset Categories | Dropdown / list title | `Asset Category`, `Asset Categories` | A |
| Add Asset Category | Form title / button | `Add Asset Category` | A |
| Asset Image | Image picker field | `Asset Image` | A |
| Asset Status | Status field | `Asset Status9` (truncation artifact; status values unknown) | A (label, corrupted) / C (values) |
| Is Existing Asset? | Toggle / checkbox | `Is Existing Asset?` | A |
| Asset Purchase / Purchased Asset: | Purchase entry / detail row | `Asset Purchase`, `Purchased Asset:` | A |
| Sell Asset / Asset Sale / Sold Asset: | Sell flow / detail row | `Sell Asset`, `Asset Sale`, `Sold Asset:` | A |
| Asset Sold & Income Recorded | Success toast | Exact label | A |
| Total Assets | Summary metric | `Total Assets` | A |
| Asset Report | Report title | `Asset Report` | A |
| Current Value | Field / detail row | `Current Value` | A |
| Depreciation Rate | Numeric field | `Depreciation Rate` | A |
| Apply Depreciation / Calc Depreciation | Buttons | `Apply Depreciation`, `Calc Depreciation` | A |
| Do you want to update the current value? | Confirm dialog | Exact label | A |
| Not enough time has passed to calculate depreciation. | Validation / info | Exact label | A |
| Are you sure you want to delete this asset? | Confirm dialog | Exact label | A |
| Asset not found / The asset does not exist or has empty data. | Error / empty states | Exact labels as listed | A |
| How to add an asset? | Help link | `How to add an asset?` | A |
| Purchase price / purchase date fields on asset form | Fields | Generic `Enter purchase price`, `Enter Purchase Price.` exist; asset attribution unproven | B |
| Selling price field on sell-asset form | Field | Generic `Selling Price`, `Enter sale price` exist; attribution unproven | B |
| Serial number, location, condition, assigned-to, warranty fields on asset | Form fields | `Serial Number`/`Enter serial number` exist generically (product context likelier); no asset-specific labels | C |
| Depreciation method / period (monthly/yearly) options | Dropdown | No labels | C |
| Asset list filters / search placeholder | Filter / search | No labels | C |

## 6. Warranty

Dart: single file `Screens/Warranty/warranty_screen.dart`. This is the weakest module in the whole set: 4 raw label hits, 2 usable English labels.

| Field / Label | Type guess | Evidence (exact label / file) | Confidence |
|---|---|---|---|
| Warranty Number | Field label / detail row | `Warranty Number` | A |
| Enter warranty number | Placeholder | `Enter warranty number` | A |
| Warranty screen exists | Screen | `Screens/Warranty/warranty_screen.dart` | B |
| Warranty period / duration, start date, expiry date fields | Form fields | No warranty-specific labels (`Expiry Date (optional)` exists but in product-expiry context) | C |
| Claim, claim status, service centre, customer/product linkage | Fields / statuses | No labels | C |
| Screen title wording (e.g. "Warranty" alone), list, search, filters, empty state | Title / list UI | `Warranty` alone is not in the labels file | C |
| Whether warranty is captured at sale, on product, or standalone | Flow | No evidence in either file | C |

## 7. Printer Settings

Dart: `Screens/Settings/printer_settings_screen.dart`, `model/printer_model.dart`, providers `printer_provider.dart`, `transaction_printer_provider.dart`, `printer_due_provider.dart`, `loan_printer_provider.dart`, `invest_printer_provider.dart`, `production_print_provider.dart` — i.e. separate saved printers per document type (transaction/due/loan/invest/production, plus locker in labels).

| Field / Label | Type guess | Evidence (exact label / file) | Confidence |
|---|---|---|---|
| Printer Settings | Screen title | `Printer Settings` (also variant `Settings Printer`) | A |
| My Printers | List title | `My Printers` | A |
| Add Bluetooth Printer / Add Network Printer / Add USB Printer | Add-flow options | Exact labels as listed | A |
| Network Printer / USB Printer | Printer-type labels | `Network Printer`, `USB Printer` | A |
| Printer Name (e.g. Kitchen) | Text field placeholder | `Printer Name (e.g. Kitchen)` | A |
| Select Printer / Select Bluetooth Printer / Select Production Printer / Select a printer to connect | Picker titles | Exact labels as listed | A |
| Searching for printers... | Scanning state | `Searching for printers...` | A |
| No Bluetooth printers found | Empty state | `No Bluetooth printers found` | A |
| No Bluetooth devices found. Make sure your printer is turned on and in pairing mode. | Empty state + hint | Exact label | A |
| Please pair a printer first in your device settings. | Hint / error | Exact label | A |
| Connect your printer / Please connect your Bluetooth printer / Please Connect The Printer First | CTA / prompts | Exact labels as listed | A |
| Connecting to printer... | Progress state | `Connecting to printer...` | A |
| Printer Connected / Printer connected successfully / Printer disconnected | Status / toasts | Exact labels as listed | A |
| Could not connect to printer. / Failed to connect to printer | Error toasts | Exact labels as listed | A |
| Delete Printer? | Confirm dialog | `Delete Printer?` | A |
| No Printer Configured / No printers added yet. | Empty states | `No Printer Configured`, `No printers added yet.` | A |
| No printer configured. Please add a printer in settings. | Prompt | Exact label | A |
| No printer has been set up yet. Open printer settings to add one. | Prompt | Exact label | A |
| Paper size | Field label | `Paper size` | A |
| Thermal printer size (58mm) / Print to thermal printer (58mm) / Thermal roll width | Size option / field | Exact labels as listed | A |
| Thermal Receipt Printing / Thermal & Barcode Printing | Feature labels | Exact labels as listed | A |
| Please enter a valid IP address / Empty IP address / Invalid port | Network-printer validation | Exact labels as listed | A |
| MAC address: | Detail row | `MAC address:` | A |
| IP address / Port field labels (exact wording) | Text fields | Validation labels above prove fields exist; field labels themselves absent | B (existence) / C (wording) |
| Per-document printers: due / production / transaction / loan / locker / purchase | Saved-printer slots | Labels: `Due printer not connected. Please connect a printer first.`, `Production printer not connected…`, `Transaction printer not connected`, `Loan printer not connected. Please connect first.`, `Locker printer not connected`, `Purchase printer not connected. Please connect a purchase printer first.` | A |
| Receipt printed successfully / Production receipt printed successfully / Purchase receipt printed successfully! / Transaction receipt printed successfully! | Success toasts | Exact labels as listed | A |
| Sending data to printer... | Progress state | `Sending data to printer...` | A |
| Purchase printing failed. Check printer heat settings. | Error toast | Exact label | A |
| 80mm paper option, copies count, auto-print toggle, test-print button wording | Fields / toggles / button | No labels (only 58mm appears) | C |
| Default-printer selector wording | Dropdown | No label | C |

## 8. Dashboard metrics

Dart: `Screens/dashboard/new_dashboard.dart`, `dashboard_provider.dart`, `dashboard_repo.dart`, `model/metric_config.dart`, `model/metrics_data.dart`, `components/dashboard_summary_charts.dart`, `widget/metrics_data_generator.dart`, plus duplicate `Screens/Dashboard/` provider/repo and `Screens/Home/comprehensive_metrics_chart.dart`. Metric *selection* is evidenced; the exact metric catalogue is not — metric names below are A as labels but B as "on the dashboard".

| Field / Label | Type guess | Evidence (exact label / file) | Confidence |
|---|---|---|---|
| Dashboard Summary | Section title | `Dashboard Summary` | A |
| Business Metrics Overview | Section title | `Business Metrics Overview` | A |
| Select Metrics to Display | Metric-picker title | `Select Metrics to Display`; file `model/metric_config.dart` | A |
| No data available for chart / No data available or no metrics selected | Chart empty states | Exact labels as listed | A |
| Today's Sales Summary / Today's Sales: / Today sales | Metric card | Exact labels as listed | A (label) / B (placement) |
| Daily Sales Summary / Daily Income & Expense Summary / Today's Income & Expense Summary | Summary cards | Exact labels as listed | A / B |
| Total Sales / Total Sale / Total Sale Value | Metric | Exact labels as listed | A / B |
| Total Purchase / Total Purchase Value | Metric | Exact labels as listed | A / B |
| Total Due / Total Due Amount | Metric | Exact labels as listed | A / B |
| Total Profit / Net Profit / Total Loss / Monthly Profit | Metric | Exact labels as listed | A / B |
| Total Stock / Total Stock In / Total Stock Out / Total Product Value / Total Products | Metric | Exact labels as listed | A / B |
| Total Orders / Total Collections / Total Assets | Metric | Exact labels as listed | A / B |
| Low Stock / Low Stock Alert / Low Stock Alerts / View Low Stock / No low stock products | Alert card + action + empty state | Exact labels as listed | A |
| Global Low Stock Threshold | Setting (threshold value) | `Global Low Stock Threshold`; validation `Enter a valid threshold (0 or more)` | A |
| Out of Stock | Metric / chip | `Out of Stock` | A / B |
| Date-range filter: Today / This Week / This Month / Last Week / Last Month / Last Year / Custom Range / All Time | Filter chips | `This Week`, `This Month`, `Last Week`, `Last Month`, `Last Year`, `Custom Range`, `All Time` present (`Today` alone absent; `Today's Transactions` present) | A (most) |
| Start Date / End Date / Select Date / Select range | Range picker | Exact labels as listed | A |
| End date cannot be before start date / Start date cannot be after end date | Validation | Exact labels as listed | A |
| Summary cards per type: Sales Summary - Sale: / Purchase Summary - Purchase: / Income Summary - Income: / Expense Summary - Expense: / Due summary | Summary rows | Exact labels as listed | A / B |
| Which metrics are selectable by default, card order, chart types (bar/line/pie wording) | Config | `metric_config.dart` proves configurability; contents unknown | B / C |
| Locker metrics on dashboard | Metric group | Debug label `DASHBOARD: Locker metrics loaded:` only; user-facing wording unknown | B / C |
| Greeting header, store switcher on dashboard, quick-action labels | Header UI | No labels (see §13) | C |

## 9. Online Shop admin (setup / theme / orders / policies / promo / delivery / domain / reviews / marketing / fraud)

Dart: 13 files in `Screens/online_shop_dashboard/` (`online_shop_dashboard_screen`, `shop_settings_screen`, `shop_theme_screen`, `online_orders_screen`, `online_products_screen`, `shop_policies_screen`, `promo_codes_screen`, `delivery_options_screen`, `custom_domain_request_screen`, `online_reviews_screen`, `banner_management_screen`, `marketing_screen`, `fraud_check_screen`) + `repository/public_shop_repo.dart`, `online_order_repo.dart`, `review_repo.dart`, `model/public_shop_model.dart`, `online_order_model.dart`, `review_model.dart`, `constants/online_shop_languages.dart`.

### 9a. Setup / dashboard home

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Online Shop | Module title | `Online Shop` | A |
| Online Store Website / Online Business | Subtitles / entries | `Online Store Website`, `Online Business` | A |
| Shop Settings | Screen title | `Shop Settings` | A |
| Shop Name | Text field | `Shop Name` | A |
| Shop Address | Text field | `Shop Address` | A |
| Shop GST | Text field | `Shop GST` | A |
| Shop URL * / Your Shop URL / Current Shop URL | Field + display | Exact labels as listed | A |
| Configure Shop URL / Please configure Shop URL first. / Shop URL is not configured yet | CTA + validation + state | Exact labels as listed | A |
| Shop is LIVE / Shop is OFFLINE | Status chip | `Shop is LIVE,` (trailing-comma artifact), `Shop is OFFLINE` | A |
| Online shop display | Toggle/section label | `Online shop display` | A |
| Show in Online Shop | Product toggle | `Show in Online Shop` | A |
| Enable products for your online shop | Hint / CTA | Exact label | A |
| Online Products | Screen title | `Online Products` | A |
| Business Banner / Set Banner / Add Banner / Select Banner / Select banners below | Banner management | Exact labels as listed | A |
| Add promotional banners | CTA | `Add promotional banners` | A |
| Please select at least one banner / Banners updated / Banner uploaded / Failed to save banners | Validation + toasts | Exact labels as listed | A |
| 7-day free trial for Online Shop has expired. Please purchase a premium plan. | Paywall message | Exact label | A |
| Shop logo / cover image field wording | Image pickers | Generic `Tap to add logo` exists; shop attribution unproven | B / C |
| Shop description, phone, email fields on setup | Text fields | `Show shop phone`, `Show shop email`, `Show shop address` toggles exist (§10); setup field labels absent | B / C |

### 9b. Theme

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Customize Look | Screen / section title | `Customize Look`; file `shop_theme_screen.dart` | A |
| Accent color | Color picker field | `Accent color` | A |
| Product Layout | Layout option | `Product Layout` | A |
| Shop name size | Size option | `Shop name size` | A |
| Error updating shop theme: | Error toast | Exact label (debug-style) | A |
| Theme preset names, primary/background colors, font options | Options | No labels | C |

### 9c. Orders

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Online Orders | Screen title | `Online Orders`; file `online_orders_screen.dart` | A |
| Order Date | Detail row / column | `Order Date` | A |
| Payment Method / Payment Status | Detail rows | `Payment Method`, `Payment Status` | A |
| Mark as Delivered | Action button | `Mark as Delivered` | A |
| Failed to update order status | Error toast | Exact label | A |
| Total Orders | Summary metric | `Total Orders` | A / B |
| Order status values (pending/confirmed/shipped/cancelled…), status filter tabs | Chips / tabs | Only `Mark as Delivered` evidences a status flow; values absent | B / C |
| Customer name/phone/address on order, delivery address, order items, COD wording | Detail fields | No online-order-specific labels | C |

### 9d. Policies

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Shop Policies / Shop Policy | Screen title | `Shop Policies`, `Shop Policy` | A |
| Privacy Policy | Policy field/section | `Privacy Policy` | A |
| Refund Policy | Policy field/section | `Refund Policy` | A |
| Shipping Policy | Policy field/section | `Shipping Policy` | A |
| Terms, Privacy & Refund | Combined section title | `Terms, Privacy & Refund` | A |
| Explain your return and refund process. | Placeholder / hint | Exact label | A |
| Explain how you handle customer data and privacy. | Placeholder / hint | Exact label | A |
| Describe your shipping methods and delivery times. | Placeholder / hint | Exact label | A |
| Policies Saved! | Success toast | `Policies Saved!` | A |

### 9e. Promo codes

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Promo Codes / Promo Code | Screen title / field | `Promo Codes`, `Promo Code` | A |
| Add Promo Code | Form title / button | `Add Promo Code` | A |
| No Promo Codes Yet | Empty state | `No Promo Codes Yet` | A |
| See all promo codes | Link | `See all promo codes` | A |
| Min Order (optional) | Numeric field | `Min Order (optional)` | A |
| Enter promo or reseller code / Checking promo code... | Apply-code field + state | Exact labels as listed | A |
| Discount type/value, expiry date, usage limit, active toggle on promo form | Form fields | No labels | C |

### 9f. Delivery

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Setup Delivery | Screen / CTA | `Setup Delivery`; file `delivery_options_screen.dart` | A |
| Delivery Zones / Add Delivery Zone / No delivery zones | List + button + empty state | Exact labels as listed | A |
| Enter zone name | Placeholder | `Enter zone name` | A |
| Delivery Charge / Delivery Charge (Separated) / Delivery Fee | Charge fields | Exact labels as listed | A |
| Delivery Time / Delivery Date / Delivery Providers | Fields / section | Exact labels as listed | A |
| Free-delivery threshold, COD availability toggle, zone area list | Fields | No labels | C |

### 9g. Custom domain

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Custom Domain / Custom Domain Request | Screen titles | `Custom Domain`, `Custom Domain Request` | A |
| Request a Domain / Request New Domain | Buttons | Exact labels as listed | A |
| Domain (e.g. shop.mybrand.com) | Field label | Exact label | A |
| Enter Domain / Enter a valid domain (e.g. shop.mybrand.com) | Placeholder + validation | Exact labels as listed | A |
| Type your preferred domain and send a request. | Instruction | Exact label | A |
| Everyone can access your shop from your own domain. | Explainer | Exact label | A |
| Our team will review your application within 24 hours. We will notify you once approved. / Request sent! Admin will review it. | Post-submit messages | Exact labels as listed | A |
| Domain Approved! | Status | `Domain Approved!` | A |
| Once approved, add the CNAME record from your domain registrar. | Instruction | Exact label | A |
| Add DNS Record / Add these DNS records / Login to your domain registrar / Wait for DNS to propagate | DNS setup steps | Exact labels as listed | A |
| Required for HTTPS to work on your domain | Hint | Exact label | A |
| Root domain (… / www subdomain rows | DNS record rows | `Root domain (`, `Sous-domaine www (www.` (truncated/foreign) — record values unknown | B / C |

### 9h. Reviews

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Product Reviews / Reviews Product | Screen title | `Product Reviews`, `Reviews Product` | A |
| Manage Ratings | Screen / section title | `Manage Ratings` | A |
| Admin Review / Admin note: | Review detail | `Admin Review`, `Admin note:` | A |
| Reply to Review | Action / field | `Reply to Review` | A |
| Delete Review? / Review deleted | Confirm + toast | Exact labels as listed | A |
| Failed to load reviews | Error state | Exact label | A |
| Star-rating filter, approve/hide review toggles, reviewer name/date rows | Filters / fields | No labels | C |

### 9i. Marketing / SEO / social

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Social Marketing | Screen title (marketing) | `Social Marketing`; file `marketing_screen.dart` | A |
| SEO & Social | Section title | `SEO & Social` | A |
| SEO Settings / SEO Title / SEO Description | Fields | Exact labels as listed | A |
| Enter your shop title for search engines | Placeholder (SEO title) | Exact label | A |
| Social Links / Show your social links on your online shop? | Section + toggle prompt | Exact labels as listed | A |
| Prices and storefront text follow these settings. | Hint (currency/language, §10) | Exact label | A |
| Facebook/Instagram/WhatsApp/YouTube link field labels, pixel/analytics IDs | Text fields | No labels (`Search on Facebook`, `Chat on WhatsApp` exist but are storefront/support, not admin fields) | C |

### 9j. Fraud check

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Fraud Check | Screen title | `Fraud Check`; file `fraud_check_screen.dart` | A |
| Check for Fraud / Check via FraudBD API | Buttons | Exact labels as listed | A |
| FraudBD API | Provider label | `FraudBD API` | A |
| Fraud Risk Report | Result title | `Fraud Risk Report` | A |
| Success Rate | Result metric | `Success Rate` | A |
| Fraud API Error: | Error state | `Fraud API Error:` | A |
| Phone-number input placeholder, courier-wise breakdown labels, risk levels | Fields / results | No labels | C |

## 10. Settings (profile / business / currency / language / theme / PIN / invoice / SMS / notifications / roles)

Dart: `Screens/Settings/` (14 files incl. `settings_screen.dart`, `currency_screen.dart`, `theme_settings_screen.dart`, `notification_settings_screen.dart`, `pin/set_pin_screen.dart`, `printer_settings_screen.dart` §7, `cash_memo_settings_screen.dart`, `sms_configure_screen.dart`, `sms_templates_screen.dart`, `add_terms_condition.dart`, `feedback_screen.dart`, `metal_price_helper.dart`, `provider/terminology_provider.dart`), `Screens/Profile/` (`profile_details.dart`, `edit_profile.dart`), `Screens/Store/` (`create_store_screen.dart`, `edit_store_screen.dart`, `store_switch_screen.dart`), `Language/language_screen.dart`, `GlobalComponents/pin_lock_screen.dart`, `app_lock_gate.dart`.

### 10a. Profile / business / store

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Profile Settings / Profile Information / Profile Edit / Update Profile | Screen titles / button | Exact labels as listed | A |
| Business Name / Enter Business Name / Enter your business name | Field + placeholders | Exact labels as listed | A |
| Business name is required / Business name cannot be empty / Please enter a business name | Validation | Exact labels as listed | A |
| Business Address / Enter Business Address / Enter business address (optional) | Field + placeholders | Exact labels as listed | A |
| Business Phone / Enter Business Phone Number / Enter business phone number (optional) | Field + placeholders | Exact labels as listed | A |
| Business Category / Select Business Category / Search business category | Dropdown + search | Exact labels as listed | A |
| Add logo, category & address / Tap to add logo / Tap to change logo | Logo picker | Exact labels as listed | A |
| Create your first business / You don't have any stores yet. | Onboarding / empty state | Exact labels as listed | A |
| Store switch screen; create/edit store screens | Screens | `store_switch_screen.dart`, `create_store_screen.dart`, `edit_store_screen.dart`; exact titles absent (`Switch Store` not in labels) | B / C |
| Owner name / email / phone on profile form | Text fields | Generic `Full Name`, `Email Address`, `Enter Phone Number` exist; profile attribution unproven | B |

### 10b. Currency / language / theme

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Search currency | Search placeholder | `Search currency`; file `currency_screen.dart` | A |
| No currency found | Empty state | `No currency found` | A |
| Shop currency | Field (online shop) | `Shop currency` | A |
| Select Language / Search language / No language found | Picker + search + empty state | Exact labels as listed; file `Language/language_screen.dart` | A |
| Shop language | Field (online shop) | `Shop language` | A |
| Theme Settings | Screen title | `Theme Settings` | A |
| Dark Mode | Toggle | `Dark Mode` | A |
| Apply Theme / Theme applied successfully! / Theme saved! | Button + toasts | Exact labels as listed | A |
| Currency list contents, language list contents (71 `l10n_*` Dart files imply many locales) | Option lists | `l10n/` has 71 files; which are user-selectable vs framework locales unknown | B / C |
| Light/system theme option wording, accent-color picker in app theme | Options | `Accent color` exists but attributed to shop theme (§9b) | C |

### 10c. PIN / app lock

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| App Lock (PIN) | Settings entry | `App Lock (PIN)` | A |
| Set PIN / Change PIN / Disable PIN | Buttons | Exact labels as listed | A |
| Enter a new 4-digit PIN / Confirm your PIN / Enter current PIN | PIN entry prompts | Exact labels as listed | A |
| Enter PIN to unlock | Unlock prompt | `Enter PIN to unlock1` (trailing-artifact) | A |
| Please enter exactly 4 digits | Validation | Exact label | A |
| Incorrect PIN / Wrong PIN | Error | `Incorrect PIN`, `Wrong PIN` | A |
| PIN saved / PIN set successfully / Could not save PIN | Toasts | Exact labels as listed | A |
| App lock is enabled / App lock is disabled | Status | Exact labels as listed | A |
| Forgot PIN? Log out | Recovery link | `Forgot PIN? Log out` | A |
| POS Pin | Label (context unclear) | `POS Pin` | A |
| Unlock with Fingerprint / Quickly unlock with your fingerprint or face instead of typing the PIN. | Biometric option + hint | Exact labels as listed; file `helper_function/biometric_auth_service.dart` | A |
| Biometric required / No Biometrics enrolled on this device. | States | Exact labels as listed | A |

### 10d. Invoice / cash memo / terms

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Invoice Settings | Screen title | `Invoice Settings` | A |
| Cash Memo | Screen / document label | `Cash Memo`; file `cash_memo_settings_screen.dart` | A |
| Header Settings / Footer Settings | Sections | `Header Settings`, `Footer Settings` | A |
| Custom Header Text / Custom Footer Text | Text fields | Exact labels as listed | A |
| Show Header Text / Show Company Logo / Logo position | Toggles / option | Exact labels as listed | A |
| Show shop address / Show shop phone / Show shop email | Toggles | Exact labels as listed | A |
| Show signature lines / Authorized Signature / Customer Signature | Toggle + labels | Exact labels as listed | A |
| Terms & Conditions / Terms and Conditions / Terms heading | Section + field | Exact labels as listed | A |
| Enter terms and conditions... / Enter detailed terms and conditions... / Terms & Conditions Text | Placeholders / field | Exact labels as listed | A |
| Add your first terms and conditions / No Terms & Conditions / Edit Terms & Conditions / Save Terms & Conditions | Empty state + buttons | Exact labels as listed | A |
| Print terms & conditions | Toggle | `Print terms & conditions` | A |
| Terms activated / Terms deactivated / Terms deleted successfully / Terms updated successfully | Toasts (active toggle exists) | Exact labels as listed | A |
| Please enter terms and conditions text / Terms should be at least 10 characters long | Validation | Exact labels as listed | A |
| Are you sure you want to delete this terms and conditions? | Confirm dialog | Exact label | A |
| Invoice template picker wording, paper-size (A4/thermal) options in invoice settings | Options | `Select Print Format`/`Select Print Size` exist (§3); invoice attribution unproven | B / C |
| Terminology customization fields | Screen | `provider/terminology_provider.dart` only; no labels | B / C |
| Metal Price | Settings helper (jewellery) | `Metal Price`; file `metal_price_helper.dart` | A |

### 10e. SMS

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| SMS Configure / SMS Configuration | Screen titles | `SMS Configure`, `SMS Configuration` | A |
| Bangladesh local SMS gateway | Gateway option | Exact label | A |
| International SMS via Twilio / Twilio (International) | Gateway option | Exact labels as listed | A |
| API Key / Enter your API Key | Field + placeholder | `API Key`, `Enter your API Key` | A |
| Sender ID / Enter Sender ID | Field + placeholder | `Sender ID`, `Enter Sender ID` | A |
| Twilio Account SID: / Twilio Auth Token: / Twilio Phone Number | Twilio fields | Exact labels as listed (labels only; no values in source) | A |
| SMS Enabled: | Toggle/status | `SMS Enabled:` | A |
| SMS Templates / Enter template content... | Screen + placeholder | `SMS Templates`, `Enter template content...` | A |
| SMS Notification Settings | Screen title | `SMS Notification Settings` | A |
| Send SMS / Email & SMS | Actions | `Send SMS`, `Email & SMS` | A |
| Bulk SMS | Feature | File `services/bulk_sms_service.dart`; no exact label | B |
| Which events trigger SMS (sale/due/purchase…) as toggle labels | Toggles | Error labels `Error sending Due SMS notification:`, `Error sending Purchase SMS notification:` imply event types; toggle wording absent | B / C |
| Template variables/placeholders list | Help text | No labels | C |

### 10f. Notifications

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Notification Settings | Screen title | `Notification Settings` | A |
| Notifications set up coming soon! | Placeholder state | Exact label | A |
| No notifications yet / You'll see notifications here | Empty state | Exact labels as listed | A |
| Delete all notifications? | Confirm dialog | Exact label | A |
| Daily recap of sales at 10 PM / Daily recap of income and expenses at 10 PM | Toggle labels | Exact labels as listed | A |
| Low Stock Alert / Low Stock Alerts | Toggle / alert label | Exact labels as listed | A |
| Push vs in-app channel toggles, per-event toggle list | Toggles | No labels beyond above | C |

### 10g. Roles / permissions / misc settings entries

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| User Role / Select User Role | Dropdown | Exact labels as listed | A |
| All Permission / Basic Permissions / Reports Detail Permissions | Permission presets | Exact labels as listed | A |
| Sorry, you have no permission to access this service | Permission-denied message | Exact label | A |
| Essential Settings | Section title | `Essential Settings` | A |
| Save Settings / Settings saved / Settings saved successfully! | Button + toasts | Exact labels as listed | A |
| Share Your Feedback / Enter Your Feedback Tittle / Feedback Submitted! | Feedback screen | Exact labels as listed (incl. `Tittle` spelling) | A |
| Role names (owner/admin/cashier…) as selectable options | Options | Only prose `Only owner or admin can switch staff`; option list absent | B / C |
| Per-module permission checkbox labels | Checkboxes | No labels | C |
| Settings screen full entry list and order | Menu | Dart files prove screens exist; menu wording/order absent (single-word labels missing, see caveats) | B / C |

## 11. Auth / onboarding / register

Dart: `Screens/Authentication/` (`login_form.dart`, `register_form.dart`, `forgot_password.dart`, `google_onboarding_screen.dart`, `success_screen.dart`), `Screens/SplashScreen/` (`splash_screen.dart`, `on_board.dart`, `maintenance_and_update_screens.dart`), `repository/login_repo.dart`, `signup_repo.dart`.

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Welcome to Nodex Pro! / Welcome to | Onboarding / auth header | `Welcome to Nodex Pro!`, `Welcome to` | A |
| Get Started | Onboarding button | `Get Started` | A |
| Track your inventory in real-time and gain valuable insights with detailed sales reports. | Onboarding slide text | Exact label | A |
| Why use Nodex Pro? | Onboarding heading | `Why use Nodex Pro?` | A |
| Sign In / Sign Up | Titles / buttons / tabs | `Sign In`, `Sign Up` | A |
| Create Account | Button / title | `Create Account` | A |
| Continue with Google | Social button | `Continue with Google` | A |
| Demo login | Button | `Demo login` | A |
| Already have an account? | Switch-auth link text | `Already have an account?` | A |
| Full Name / Enter your full name | Field + placeholder | `Full Name`, `Enter your full name` | A |
| Email Address / Enter Your Email Address / Enter Your Email | Field + placeholders | Exact labels as listed | A |
| Enter your password / Confirm Password / Please Enter A Confirm Password | Fields + placeholders | Exact labels as listed | A |
| Enter your phone number / Enter Phone Number / Mobile Number | Field + placeholders | Exact labels as listed | A |
| Business Name on register (see §10a labels) | Field | `Enter your business name`, `Please enter a business name`; register attribution via `register_form.dart` | A / B |
| Business Category on register | Dropdown | `Select Business Category`; attribution unproven | B |
| Forgot Password? / Forgot password | Link | `Forgot Password?`, `Forgot password` | A |
| Please enter your email address below to receive password Reset Link. | Forgot-password instruction | Exact label | A |
| Reset password | Button / title | `Reset password` | A |
| Login Successful / You are successfully login into your account. Stay with Nodex Pro . | Success messages | Exact labels as listed (incl. grammar) | A |
| Login failed / Google sign in failed | Error toasts | Exact labels as listed | A |
| Session expired. Please sign in again. | Session message | Exact label | A |
| Phone already registered | Validation | Exact label | A |
| Email already in use / The account already exists for that email. | Validation | Exact labels as listed | A |
| No user found for that email. / Email Address not found. | Validation | Exact labels as listed | A |
| Wrong password provided for that user. / Incorrect password | Validation | Exact labels as listed | A |
| The password provided is too weak. / Please enter a bigger password | Validation | Exact labels as listed | A |
| Passwords do not match / Password and confirm password does not match | Validation | Exact labels as listed | A |
| Email can't be empty / Password can't be empty / Email and password must not be empty. | Validation | Exact labels as listed | A |
| Enter a valid email / Please enter a valid email / Please enter a valid mobile number | Validation | Exact labels as listed | A |
| Phone number is required / Mobile Number is required / Your email is required | Validation | Exact labels as listed | A |
| Please accept the privacy policy and terms and conditions / Please accept the privacy policy to continue | Consent validation | Exact labels as listed | A |
| Verification email sent / Could not send verification email | Toasts | Exact labels as listed | A |
| Change Email / Old Email / New Email / Enter old email / Enter new email / Current Password / Enter your current password / Enter your password to confirm | Account-security form | Exact labels as listed | A |
| Onboarding reset. You will see it again on next app launch. | Debug/settings message | Exact label | A |
| OTP field, country-code picker, referral-code field on register | Fields | `Enter referral code` exists (referral feature files exist); register attribution and OTP/country labels absent | B / C |
| Onboarding slide count/titles beyond above, Skip/Next button wording | Onboarding UI | `Skip`/`Next` exact labels absent | C |
| Google onboarding form fields (business setup after Google sign-in) | Form | File `google_onboarding_screen.dart` only | B / C |

## 12. AI assistant

Dart: `features/assistant/` (9 files: `widgets/assistant_sheet.dart`, `providers/assistant_provider.dart`, `services/assistant_service.dart`, `services/voice_transcription_service.dart`, `services/voice_transcript_router.dart`, `models/assistant_chat_models.dart`, `assistant_localizations.dart`, `assistant_enabled_capabilities.dart`, `assistant_analytics.dart`) + `services/assistant_cache_hook.dart`.

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| AI Assistant | Title / entry | `AI Assistant` | A |
| Nodex AI assistant | Title variant | `Nodex AI assistant` | A |
| Anywhere -> AI Assistant | Help breadcrumb (entry point) | `Anywhere -> AI Assistant` | A |
| How can I help you today? | Greeting / prompt | Exact label | A |
| How can I help with sales, dues, ledger, accounts, reports, or stock? | Greeting with capability scope | Exact label | A |
| How to use AI? | Help link | `How to use AI?` | A |
| AI Assistant Included / Full AI Assistant | Plan feature labels | Exact labels as listed | A |
| Assistant is unavailable right now. Please try again shortly. | Unavailable state | Exact label | A |
| Assistant request failed / Assistant request failed. Please try again. | Error toasts | Exact labels as listed | A |
| Voice input is not ready right now | Voice error | Exact label | A |
| Microphone permission is required for cloud transcription | Permission message | Exact label | A |
| Voice transcription failed (… | Error (truncated) | `Voice transcription failed (` | A |
| Chat input placeholder (e.g. "Ask…"), send/mic button labels, suggestion chips | Chat UI | No labels; sheet + voice files prove chat/voice UI exists | B / C |
| Enabled-capabilities list wording | Capability toggles/info | File `assistant_enabled_capabilities.dart` only | B / C |
| AI credit balance label | Meter | `Ai credit` exists (casing as-is); context unproven | B |
| Conversation history, clear-chat, language of assistant | UI | No labels | C |

## 13. Home grid / drawer / bottom nav

Dart: `Screens/Home/home_screen.dart`, `home.dart`, `home_grids.dart`, `components/grid_items.dart`, `comprehensive_metrics_chart.dart`; `Screens/dashboard/widget/drawer.dart`; `Widget/sidebar_widget.dart`; `Provider/navigator_provider.dart`. This is the second-weakest area for exact wording: grid/drawer/nav item labels are mostly single words, which are absent from the labels file (see caveats). Breadcrumb labels (`Home -> X -> Y`, training/help paths) are the best evidence for grid entry names.

| Field / Label | Type guess | Evidence | Confidence |
|---|---|---|---|
| Home grid exists with module tiles | Layout | `home_grids.dart`, `components/grid_items.dart` | B |
| Drawer exists | Navigation | `Screens/dashboard/widget/drawer.dart`, `Widget/sidebar_widget.dart` | B |
| Accounts (grid entry) | Tile | Breadcrumb `Home -> Accounts -> Add Account` | A (breadcrumb) |
| Asset Management (grid entry) | Tile | `Asset Management`; `Home -> Asset Management -> Add Asset` | A |
| Barcode (grid entry) | Tile | Breadcrumb `Home -> Barcode -> Generate Barcode` | A (breadcrumb) |
| Damage (grid entry) | Tile | Breadcrumb `Home -> Damage -> Add Damage` | A (breadcrumb) |
| Invest (grid entry) | Tile | Breadcrumb `Home -> Invest -> Add Invest` | A (breadcrumb) |
| Parties (grid entry) | Tile | Breadcrumbs `Home -> Parties -> Add Party`, `Home -> Party -> Add Party` | A (breadcrumb) |
| Production (grid entry) | Tile | Breadcrumb `Home -> Production -> Add Production` | A (breadcrumb) |
| Products (grid entry) | Tile | Breadcrumb `Home -> Products -> Add Product` | A (breadcrumb) |
| Purchase (grid entry) | Tile | Breadcrumb `Home -> Purchase` | A (breadcrumb) |
| Reports (grid entry) | Tile | Breadcrumb `Home -> Reports+` (artifact `+`) | A (breadcrumb, corrupted) |
| Stock Adjustment (grid entry) | Tile | `Stock Adjustment`; `Home -> Stock Adjustment -> Add Stock Adjustment` | A |
| Stock Transfer (grid entry) | Tile | `Stock Transfer`; `Home -> Stock Transfer -> Create Stock Transfer` | A |
| Tax Rates (grid entry) | Tile | `Tax Rates`; `Home -> Tax Rates -> Add Tax Rate or Tax Group` | A |
| Warehouse (grid entry) | Tile | Breadcrumb `Home -> Warehouse -> Add Warehouse` | A (breadcrumb) |
| Staff Ledger (grid entry) | Tile | `Staff Ledger` (§2) | A |
| Online Shop (grid entry) | Tile | `Online Shop` (§9) | A |
| My Stock | Tile / screen | `My Stock` | A |
| App Training | Tile / drawer entry | `App Training`; files `Screens/AppTraining/*` | A |
| AI Assistant (entry, "anywhere") | FAB / entry | `AI Assistant`, `Anywhere -> AI Assistant` (§12) | A |
| Walking Customer | POS tile/label | `Walking Customer` | A |
| Log Out | Drawer entry | `Log Out` | A |
| WhatsApp Support / Contact Support (WhatsApp) / Join WhatsApp Channel | Support entries | Exact labels as listed; file `GlobalComponents/whatsapp_support_widget.dart` | A |
| Bottom-nav item labels, count, order, centre POS button wording | Bottom nav | No labels; `navigator_provider.dart` proves navigation state only | C |
| Drawer header (business name/logo), drawer entry list/order | Drawer UI | No labels | C |
| Grid tile order, grouping/section headings, badge counts | Home layout | No labels | C |
| Sale / Sales / Due / Loan / Ledger / HRM / Warranty / Settings / Profile / Notifications as exact tile wording | Tiles | Exact single-word labels absent from file (screens exist per Dart folders: `Screens/Sales/`, `Due/`, `Loan/`, `Legder/`, `HRM/`, `Warranty/`, `Settings/`, `Profile/`, `Notifications/`) | B (existence) / C (wording) |

---

## Weak areas (do not fill by guessing)

1. **Warranty** — 2 usable labels, 1 Dart file. Everything beyond `Warranty Number` / `Enter warranty number` is C.
2. **Staff Ledger UI wording** — 41 Dart files (8 tabs, summary, date filter, activity) vs 6 label hits. Tab names are B from file names; summary metrics and add-entry form are C.
3. **Home grid / drawer / bottom nav exact labels** — single-word labels are systematically absent from `english_labels.txt`; breadcrumbs cover ~14 grid entries, bottom nav is entirely C.
4. **HRM form fields** — titles/empty states/validations for department/designation/holiday/leave-type names are A, but attendance statuses, leave dates/reason/status, and all payroll money fields are C.
5. **Online Shop order detail + promo form + marketing fields** — screen titles and actions are A; order status values, customer/address rows, promo discount/expiry/limit fields, and social/pixel field labels are C.
6. **Dashboard metric catalogue** — metric-picker existence is A (`Select Metrics to Display`, `metric_config.dart`); which metrics, defaults, and chart types are B/C. Metric names quoted are A labels with B placement.
7. **Generic buttons** (`Save`/`Cancel`/`Delete`/`Search`/`Filter`…) — absent as exact labels everywhere; only compound forms (e.g. `Save Settings`, `Delete Staff`, `Search staff`) can be quoted.
8. **Asset form depth** — name/category/image/status/depreciation are A; purchase/sale price attribution is B, serial/location/condition/assignment are C.
9. **AI assistant chat UI** — greeting/scope/errors are A; input placeholder, suggestion chips, capability list are B/C.
10. **Printer options depth** — connection flows are richly A; 80mm, copies, auto-print, test-print, default-printer wording are C (only 58mm is evidenced).

---


---

## 14. Video verification updates (2026-12-23, user-supplied testing videos 1-3)

Source: three screen recordings the user sent on 2026-12-22/23 PKT, verified in chat against this map. Items below upgrade earlier B/C entries to video-confirmed. This appendix does not change the original A/B/C tables above; where they conflict, this appendix wins.

### Video 1 confirmed
- Income/Expense: tabs All/Income/Expense; Daily/Weekly/Monthly/Yearly/All/Custom Range; date-range selector; category chips (Interest Income, Investment, Maintenance, Miscellaneous, Office Expense, Other Income, Rent, Sales, Service, Staff Salary, Transport, Utility Bills); Received/Credit (green) + Paid/Debit (red) buttons; summary Received/Credit, Paid/Debit, Balance, Opening/Closing Balance.
- Add Income/Expense form: Income/Expense toggle, Entry by (staff) = Me (Owner), Date, purpose (Optional), Select category, payment method (Cash) + Enter Amount, Reference Number, Note (Optional), Save.
- Products: Product List, Products/Services tabs, search by name/code, barcode + grid icons, All/Expiry filter, Add Product.
- Add Product form: Products/Service toggle, Add Photo, Product Name*, InHouse dropdown, Code* + barcode, Purchase Price*, Sale Price*, Dealer/WholeSale Price, Qty*, Select Unit (PIECES), Category/Sub-category, Select Tax + Exclusive, Margin%, Exc. Tax, Manufacturer, Brand, Manufacture/Expire Date, Has Variants / Mark as Featured / Enable Serial Number toggles, Low Stock Alert (5), Show in Online Shop, Rack/Row/Position, Unit Conversions + Add Unit, Product Description, Save.
- Add Service: Service Name*, Duration*, Code*, Per Hour Charge, Service Cost*, Sale/Dealer/WholeSale Price, Category, Tax, Margin, Show in Online Shop, Work Description.
- Add Sale: Inv No., Date, Sale by (staff), Customer Name (Walk-in customer), Add Item + Quick Entry, Sub Total, Discount (% + PKR), Extra Charges, Total, Note, Draft + Save.
- Choose a Customer: search by name/phone, Walk-in customer (Guest), Add Party.
- Add Party form: Phone*, Name*, Address, Image, type radio Customer/Wholesaler/Dealer (6 types seen in video 3), Opening Balance, Advanced, See More, Assigned staff (Shared all staff), Save.
- Sales List: tabs Sales List / Sales Return, Daily-Custom filters, date range, Invoice Number search, download icon, empty state "No Sales Transactions Found".
- Purchase List: tabs Purchase List / Purchase Return, same filters/search.
- Loss/Profit: columns SL, Date, Profit, Loss, INV NO; search by name/code; footer Total Profit / Total Loss / Net Profit.
- Dashboard: Available Balance, Metrics toggle, donut chart + legend, metric cards.

### Video 2 confirmed
- Drawer structure: Main Menu (Income/Expense, Sales, Purchase, Products, Stock/Inventory, Parties submenus as listed in chat 2026-12-23), Finance & Mgmt (Accounts, Ledger, Due List, Loss/Profit, User Role), Reports & More, Production & More (Production, Invest, Loan, HRM, Printer Settings, Refer & Earn, Rate Us).
- Home grid: 38 tiles in order, plus "Need Help? Chat on WhatsApp" and "Do you like us? Rate Us" cards.
- Due List: tabs All/Customer/Supplier/Wholesaler/Dealer/Worker, search by name/phone, download icon.
- Due Collection: Daily-Custom Range filters, Invoice Number search.
- My Stock: 6 summary cards (Total Products, Total Quantity, Purchase/Sale/Wholesale/Dealer Value), All Warehouses/InHouse chips.
- Accounts: My Accounts, default "Cash in hand", Add Account -> Select Payment Type* (Bank, Mobile Money, Credit Card, Debit Card), Note, Save.
- Transactions: tabs All, Income, Expense, Sales, Purchase, Due Collection, Due Paid, Invest, Invest Return, Loan, Production, Loan Profit, Loan Return; footer Total Credit/Debit/Balance + Opening/Closing Balance.
- Production: Choose a Worker -> Add Contact -> Add Party form (types Customer, Supplier, Wholesaler, Dealer, Worker, Others).
- Production List: tabs All/Processing/Received/Transferred, search by invoice/name/phone, + button.
- Invest: Choose Investor -> Add Investor Party -> Add Investor form (Phone*, Investor Name*, Address, Image, See More).
- Reports grid (24): Sale, Item Wise Sales, Purchase, Loss/Profit, My Stock, Low Stock, Due, Due Collection, Supplier Due, Transaction, Income, Expense, Products Reports, Sale Return, Purchase Return, Ledger, Parties Ledger, Staff Ledger, Damage, Stock Adjustment, Stock Transfer, Warehouse, Loan, Invest, Asset Management, Tax Rates, HRM.
- Asset List: tabs All/Active/Damaged/Sold, All Time filter, +Add Asset.
- Printer Settings: Enable Printing toggle, Add Bluetooth/Network/USB Printer.
- Package/Subscription screen exists in reference — EXCLUDE from AK Traders build (user rule: no subscription).

### Video 3 confirmed
- All Parties: tabs All/Customer/Supplier/Wholesaler/Dealer/Worker, search by name/phone, filter icon, +Add Party; type pre-selected from the tab used to open the form.
- Purchase flow start: Choose a Supplier -> Add Party (Supplier selected).
- Balance Transfer form: From Account, To Account, Amount, Note (Optional), Transfer button.
- Products Ledger tile opens Products Reports screen: Products/Service tabs, search by name/code, barcode, All/Expiry chips.
- Warehouse: Warehouse List (InHouse default), + -> Add Warehouse bottom sheet (Warehouse Name, Address, Save).
- Parties Ledger: same party tabs/search/+Add Party structure.
- Damage List: tabs Pending/Approved/Rejected, Daily-Custom filters, Dashboard Summary (Pending, This Month, Most Common), Create Damage Report.
- Stock Adjustment: IN/Stock Out/Net Change cards, All Type filter, New Adjustment form (Select Product*, Adjustment Type* Stock In/Stock Out, Qty*, Reason*, Note (Optional), Save), print icon.
- Stock Transfer: list + Create Transfer form (Date, Transfer to another business toggle, From/To Warehouse, Add Products from Source, Note, Confirm Transfer).
- Tax Rates: empty state + Add Tax Rate form (Tax Rate Name, Tax Rate %).
- Staff: Staff List (All chip, +Add Staff) -> Add Staff form (Email*, Password*, Confirm Password*, User Role*, User Title*, Select Store*, All Permission toggle, Basic Permissions, permission groups: Sales & Parties, Inventory Management, Financial Management, Loan Management, Production Management, Reports Detail Permissions, Create).
- Staff Ledger: All chip, "No Staff Ledger Found".
- Barcode Generate: Search Product, Barcode Options (Presets Minimal/Standard/Complete; checkboxes Site/Name/Price/Code), Reset + Download PDF.
- HRM grid: Employee List, Attendance, Leave, Payroll, Holiday, Department, Designation.
- Add Asset form: Asset Name, Asset Category, Asset Image, Purchase Date, Is Existing Asset? toggle, Purchase Price, Depreciation Rate (%), Asset Status (Active), Note, Save.
- Setting: Profile, Switch/Manage Business -> Create New Business form (Logo, Business Category*, Business Name*, Phone, Address, Currency, Opening Balance, Enable Online Business toggle, Referral Code — exclude referral), Printer Settings, Notification Settings, App Lock (PIN), Currency (PKR), Select Language, Theme, Use Debit/Credit labels toggle, Desktop Version, Invoice Settings, SMS Configure (BulkSMS BD + Twilio), SMS Templates, Rate us, How to use, Help & Support, Terms, Help us improve, Share, Refer & Earn (exclude), Log Out, App Version 1.5.8.
- Online Shop grid: Setup checklist 0/4, Orders, Online Products, Fraud Check, Shop Settings, Theme, Delivery, Social Marketing, Promo Codes, Policies, Custom Domain, Analytics, Product Reviews, Live Chat, Notifications, Product Badges.
- Excludes confirmed: Free plan banner, Subscription row, Upgrade button, Referral Code.

### Still unconfirmed after videos 1-3 (do not invent; awaiting user videos/screenshots)
Purchase form after supplier selection; Quotations; Loan form/list; Invest List; Production form after worker selection; Sale item-add + payment step; Damage Report create form; HRM inner forms (Attendance/Leave/Payroll/Holiday/Department/Designation); Staff Ledger detail; Online Shop inner screens; Invoice Settings/Theme/Language/PIN/Notification inner screens; AI button screen; Add Party "See More" expanded; Add Staff permission groups expanded.

### Gate
No rebuild until the user confirms the mapping and says "go" (user instruction 2026-12-22/23). AK Traders branding, no subscription features.
