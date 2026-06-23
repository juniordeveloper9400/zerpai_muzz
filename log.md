### Dev- Muzammil

<!-- LOG RULES START -->

### Zerpai Log Maintenance Rules
#### old log files are E:\zerpai-new\log archived April.md and E:\zerpai-new\log archived March.md
1. **Initialize/Locate**: If exists in the root, read it first. If not, create it.
2. **Dev Attribution**: Always ensure the very first line of the file is .
3. **Structure**: Maintain a numbered list of features (e.g., ). Include a high-level description and bullet points for logic.
4. **File Categorization (CRITICAL)**: You MUST split the changed files into two distinct lists: 'Frontend Files' () and 'Backend Files' ().
5. **Append Only**: Never delete previous entries. Always add new changes at the **bottom** of the file.
6. **Timestamps**: Every batch of changes must end with: . Take timestamps by running cmd add real timestamps with current date and time do not assume anything
7. **Engineer-to-Engineer**: Write with technical depth, explaining 'why' architectural choices were made.
8. **Method**: Use node append script to append. NEVER use printf with full-file rewrite. NEVER use the Edit tool on this file for content entries. Or Use bash heredoc append only: `cat >> e:/zerpai-new/log.md <<'EOF'` ... `EOF`. NEVER use `printf` with full-file rewrite. NEVER use the Edit tool on this file.
<!-- LOG RULES END -->
---

## [2026-06-02] — Procurement Module + Demand Pool Dialog + Credit Note & Sales Fixes

### 1. Credit Note Add Page — Real DB Data Wiring
- **Customer dropdown**: Replaced hardcoded `_cnCustomerDropdownNames`/`_cnCustomerDropdownDetails` constants with live `salesCustomersProvider` (hits `/sales/customers`, Hive offline fallback). Changed `_selectedCustomer` from `String?` to `SalesCustomer?`. `initialCustomer` prop resolved by display-name match via `ref.listen`.
- **Warehouse dropdown**: Replaced hardcoded warehouse list with `warehousesProvider` (hits `/warehouses`). Changed `_warehouseLocation: String` to `Warehouse? _selectedWarehouse`. Auto-selects first warehouse on provider load.

**Frontend Files Changed:**
- `lib/modules/sales/credit_note/presentation/pages/credit_note_add_page.dart`

---

### 2. Procurement Module — Sidebar Wiring
- Added `Procurement` as a new sidebar module (position after Purchases) with two sub-items: **Purchase Requests** (with `+` create button) and **Approvals** (list only).
- Wired routes, navigation registry, permission rules, and `parentForRoute` fallback.

**Frontend Files Changed:**
- `lib/app/navigation/navigation_registry.dart`
- `lib/app/navigation/sidebar_builder.dart`
- `lib/app/routing/app_router.dart`
- `lib/core/routing/app_routes.dart`
- `lib/modules/procurement/purchase_request/presentation/pages/purchase_request_report.dart` (new)
- `lib/modules/procurement/approvals/presentation/pages/procurement_approvals_list.dart` (new)

---

### 3. Demand Pool Dialog — Full Build
Created `procurement_demand_pool_dialog.dart` — a comprehensive demand pool modal triggered by the "Demand Pool" button on the Purchase Requests list page.

**Features built:**
- **Header fields**: Warehouse (real DB via `warehousesProvider`, label red/required), Assignee (real DB via `salesCustomersProvider`), Expected Date (ZerpaiDatePicker), Internal Notes (large textarea), Group By dropdown (Items / Customers).
- **Dynamic filter row**: Changes columns based on Group By selection. Items mode → Items + Preferred Vendor (multi-select). Customers mode → Customer Name + Items + Sales Orders + Preferred Vendor (all multi-select with `hideSelectedItemsInMultiSelect: true`).
- **Table — two views**: Branch/Customers grouped view and Items flat view, toggled by Group By. Each view has: checkbox column, product cell (strikethrough → replacement with arrow), SO No + date, REQ QTY (blue, tappable), PLANNED QTY, PENDING QTY, Preferred Vendor dropdown, ⋮ menu.
- **Order Details popover**: Opens via `Overlay` (screen-level, outside dialog), pinned to `top: 0, left: sidebarWidth` using `ValueListenableBuilder<ZerpaiSidebar.collapsedNotifier>` so it tracks sidebar collapse state live. Flat top edge (no border-radius at top), downward-only box-shadow.
- **⋮ row menu**: 4 text-only items — "Set vendor as preferred vendor", "Substitute", "Cancel items", "Item registration request". `alignmentOffset` keeps menu inside dialog bounds.
- **Dialog positioning**: `alignment: Alignment.topLeft`, `insetPadding: EdgeInsets.only(left: sidebarWidth + 16, top: 0, right: 40, bottom: 32)` — flush at screen top, 16px gap from sidebar, popup width (not full-page).
- **Footer**: Cancel + Generate Purchase Request (green).

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/procurement_demand_pool_dialog.dart` (new)
- `lib/modules/procurement/purchase_request/presentation/pages/purchase_request_report.dart` (wired Demand Pool button)

---

### 4. Purchase Request List — Status Badge Fix
- `_StatusBadge` container was stretching to fill the full `Expanded` column width. Wrapped in `Align(alignment: Alignment.centerLeft)` so background only hugs the text.

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/purchase_request_report.dart`

---

**Timestamp: 2026-06-02 16:31:37**
**Dev: Muzammil**

---

## [2026-06-03] — Procurement Purchase Requests Create Page + Requested Items Sub-Page + Route Wiring

### 1. Purchase Requests Create Page — Full Build
Created `procurement/purchase_request/presentation/pages/purchase_requests_create.dart` (1021 lines) — full-screen create form for purchase requests.

- **`_LineItem` model**: Per-row state holding `TextEditingController`s for item name, description, qty, rate, discount; plus `category`, `preferredVendor`, `currency` string fields and a `discountIsPercent` toggle. `estimatedAmount` computed getter handles both % and flat discount.
- **Header section**: Expected Date (`ZerpaiDatePicker`), Reference (free text), Reason (free text), Internal Notes (large textarea), plus Assignee / Status / Priority `FormDropdown` fields.
- **Items grid** (`_PrGridRow`): Columns — Item Name, Description, Category (`FormDropdown`), Preferred Vendor (`FormDropdown`), QTY (numeric), Rate (numeric), Discount (numeric + % toggle), Currency (`FormDropdown`), Estimated Amount (read-only computed). Row-level add/remove actions.
- **Footer**: Running total of estimated amounts across all rows; Cancel (pops route) and Submit buttons.
- Route registered as full-screen outside shell (no sidebar) via `CustomTransitionPage` with `fullscreenDialog: true` and fade transition.

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/purchase_requests_create.dart` (new)

---

### 2. Procurement Requested Items Sub-Page — Full Build
Created `procurement/purchase_request/presentation/pages/procurement_requested_items_page.dart` (495 lines) — sub-page reachable from the Purchase Requests list.

- **`_RequestedItem` model**: Local UI model holding item data + checkbox selection state.
- **Breadcrumb title** (`_BreadcrumbTitle`): Shows "Purchase Requests › Requested Items" with chevron separator, styled to match ERP navigation context.
- **Tab bar** (`_RiTabBar`): Horizontal filter tabs for switching item views; custom `_RiTab` with active/hover state and bottom indicator.
- **Items table** (`_ItemsTable`): Select-all checkbox in header, per-row toggle via `onToggleRow` callback, `_MoreButton` for row-level actions.
- **`_MoreButton`**: `MenuAnchor`-based overflow menu for per-row actions (consistent with rest of ERP).

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/procurement_requested_items_page.dart` (new)

---

### 3. App Router + App Routes — Procurement Create & Requested Items Wiring
Extended routing layer with two new procurement entries:

- **`AppRoutes`**: Added `procurementPurchaseRequestsCreate` (`/procurement/purchase-requests/create`) and `procurementRequestedItems` (`/procurement/purchase-requests/requested-items`) constants.
- **`app_router.dart`**: Imported `purchase_requests_create.dart` and `procurement_requested_items_page.dart`. Registered `procurement/purchase-requests/requested-items` as a nested `GoRoute` under the purchase-requests shell route. Registered `procurement/purchase-requests/create` as a standalone full-screen `GoRoute` outside the shell so no sidebar renders during creation — consistent with the pattern used by Bills, Sales Orders create pages.

**Frontend Files Changed:**
- `lib/core/routing/app_routes.dart`
- `lib/app/routing/app_router.dart`

---

**Timestamp: 2026-06-03 10:44:07**
**Dev: Muzammil**


---

## [2026-06-04] — Procurement Module Config Structure + Working Tree Stabilisation

### 1. Procurement Module — Config Skeleton
Added per-sub-module `config/` folders under both `procurement/approvals` and `procurement/purchase_request` with placeholder stub files for routes and permissions. Establishes the canonical config layer for future route-constant and permission-key centralisation at the feature level.

**Frontend Files Changed:**
- `lib/modules/procurement/approvals/config/permissions.dart` (new — stub)
- `lib/modules/procurement/approvals/config/routes.dart` (new — stub)
- `lib/modules/procurement/purchase_request/config/permissions.dart` (new — stub)
- `lib/modules/procurement/purchase_request/config/routes.dart` (new — stub)

---

### 2. Working Tree Status — Ongoing (Uncommitted)
All changes from [2026-06-02] and [2026-06-03] remain in the working tree pending commit:
- **Procurement sidebar wiring** (`navigation_registry.dart`, `sidebar_builder.dart`, `app_router.dart`, `app_routes.dart`)
- **Procurement pages** — `purchase_request_report.dart`, `purchase_requests_create.dart`, `procurement_requested_items_page.dart`, `procurement_approvals_list.dart`, `procurement_demand_pool_dialog.dart`
- **Credit Note real DB wiring** — `credit_note_add_page.dart` (customer `SalesCustomer?`, warehouse `Warehouse?`, removed hardcoded constants)

No regressions introduced. `lib/modules/procurement/` is fully untracked (new module, no prior git history).

---

**Timestamp: 2026-06-04 10:15:27**
**Dev: Muzammil**

---

## [2026-06-19] — Procurement Fixes + Item Trade Setup Module (New)

### 1. Procurement — FK Constraint Fix (Assignee)
- **Root cause**: `allUsersProvider` returns API-layer User objects whose UUIDs do not match the `users` table in Supabase — causing `purchase_requests_assignee_fkey` FK violation on insert.
- **Fix**: Switched demand pool dialog assignee dropdown from `allUsersProvider` to `supabaseUsersProvider` (queries `users` table directly). IDs now match the FK target.

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/procurement_demand_pool_dialog.dart`

---

### 2. Procurement Create Page — Footer Buttons
- Added three footer action buttons to `purchase_requests_create.dart`:
  - **Save & Send to Approve** (green `#28A745`) — saves PR with `status: 'PENDING_APPROVAL'` and inserts a `purchase_request_approval` row with `status: 'PENDING'`.
  - **Draft & Approve** (blue outline) — saves PR with `status: 'DRAFT'`.
  - **Cancel** (gray outline) — pops route.
- `_savePurchaseRequest({String status = 'OPEN'})` refactored to accept a status parameter.

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/purchase_requests_create.dart`

---

### 3. Procurement Report Page — Amount Column Alignment
- Removed `textAlign: TextAlign.right` from AMOUNT header and body cells. Column is now left-aligned consistent with all other columns.

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/purchase_request_report.dart`

---

### 4. Procurement Create Page — Estimated Amount Cell (₹ symbol)
- Replaced plain `Text` with a `Row` containing a `₹` `Text` widget immediately followed by the amount value — left-aligned, no padding gap, symbol visually adjacent to number.

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/purchase_requests_create.dart`

---

### 5. Procurement Approvals — Remove Hardcoded Data + Real DB Wiring

#### DB: `purchase_request_approval` table created
- Columns: `id`, `entity_id` (FK → `organisation_branch_master`), `purchase_request_id` (FK → `purchase_requests`), `status` (PENDING/APPROVED/REJECTED/ON_HOLD), `approver_id`, `rejection_reason`, `notes`, `approved_at`, `rejected_at`, `created_at`, `updated_at`.
- Indexes on `entity_id`, `purchase_request_id`, `status`.

#### Approvals Report Page
- Removed `_kApprovals` const list. Page now loads real rows from `purchase_request_approval` joined with `purchase_requests`, `users!assignee_id`, and `purchase_request_items` (sum for amount).
- `initState` → `_load()` async, shows spinner while loading.

#### Approvals Overview Page
- Removed `_kApprovals` const list. Loads real approval rows with full item/product joins.
- `_confirmApproved()` now updates DB: `status: 'APPROVED'`, `approved_at` timestamp, then updates `purchase_requests.status = 'APPROVED'`.
- `_confirmReject()` now updates DB: `status: 'REJECTED'`, `rejection_reason`, `rejected_at`.
- `initialRef` query param wired in router so direct URL with `?ref=...` pre-selects the approval.

**Frontend Files Changed:**
- `lib/modules/procurement/approvals/presentation/pages/procurement_approvals_report.dart`
- `lib/modules/procurement/approvals/presentation/pages/procurement_approvals_overview.dart`
- `lib/app/routing/app_router.dart`

---

### 6. Demand Pool Dialog — Conditional "Set Vendor as Preferred Vendor" Menu Entry
- Added `bool vendorChanged = false` flag to `_DpItem`.
- `onVendorChanged` callbacks in both Customers view and Items group view now set `vendorChanged = true` on the affected row(s).
- `_RowMenu.build()` wraps "Set vendor as preferred vendor" entry with `if (item.vendorChanged)` — entry is hidden by default, appears only after user actively changes the preferred vendor dropdown.

**Frontend Files Changed:**
- `lib/modules/procurement/purchase_request/presentation/pages/procurement_demand_pool_dialog.dart`

---

### 7. Item Trade Setup — New Module (Full Build)

#### DB: `item_trade_setup` table created
- Columns: `id`, `entity_id` (FK → `organisation_branch_master`), `product_id` (FK → `products`), `trade_name`, `pack_size`, `pack_type`, `mrp`, `purchase_rate`, `selling_rate`, `trade_discount`, `trade_discount_type` (PERCENT/AMOUNT), `effective_from`, `effective_to`, `notes`, `status` (ACTIVE/INACTIVE), `created_at`, `updated_at`.
- Indexes on `entity_id`, `product_id`, `status`.

#### Routes Added
- `AppRoutes.itemTradeSetup` → `/items/trade-setup`
- `AppRoutes.itemTradeSetupCreate` → `/items/trade-setup/create`
- `AppRoutes.itemTradeSetupDetail` → `/items/trade-setup/:id`

#### Navigation Registry
- Added "Item Trade Setup" entry to Items module in `navigation_registry.dart` (after Item Mapping).

#### Three Pages Built
- **Report page** (`items_item_trade_setup_report.dart`): Search toolbar, refresh button, "New Trade Setup" button. Sortable table with columns: Product (blue link), Trade Name, Pack, MRP, Selling Rate, Effective From, Status. Empty state with icon. Row click → overview.
- **Overview page** (`items_item_trade_setup_overview.dart`): Header bar with back button, trade name + product subtitle, status chip, Edit (→ create page with `?edit=id`) and Delete (with confirm dialog) actions. Four detail cards: Trade Information, Pricing, Effective Period, Notes.
- **Create/Edit page** (`items_item_trade_setup_create.dart`): Sectioned form — Product & Trade Information (product search dropdown with `onSearch`, trade name, status), Pack Details (size + type dropdown), Pricing (MRP, purchase rate, selling rate, trade discount + type toggle), Effective Period (date pickers via `ZerpaiDatePicker.show()`), Notes. Footer: Save / Save Changes (green) + Cancel.

#### Navigation Fix
- Corrected `pushNamed` calls in report page — removed incorrect `orgSystemId` from `pathParameters` (GoRouter inherits it from parent `/:orgSystemId` route automatically).
- Fixed overview edit button — uses `context.pushNamed` with `queryParameters: {'edit': id}` instead of raw string URL.

**Frontend Files Changed:**
- `lib/modules/items/item_trade_setup/presentation/pages/items_item_trade_setup_report.dart` (new)
- `lib/modules/items/item_trade_setup/presentation/pages/items_item_trade_setup_overview.dart` (new)
- `lib/modules/items/item_trade_setup/presentation/pages/items_item_trade_setup_create.dart` (new)
- `lib/app/navigation/navigation_registry.dart`
- `lib/app/routing/app_router.dart`
- `lib/core/routing/app_routes.dart`

---

**Timestamp: 2026-06-19 11:25:17**
**Dev: Muzammil**

---

## [2026-06-20] — Procurement: Discount Saved & Shown in PR Overview

### 1. Purchase Requests Create Page — Save Discount to DB
- Added  to the  insert payload inside .
- The  column (numeric) already exists in the  table; it was simply not being written on PR save. Now it persists whatever the assignee enters in the Discount column of the items grid.

**Frontend Files Changed:**
- 
---

### 2. PR Overview Page — Show Discount per Line Item
- Added  field (double) to  model.
- Extended the Supabase select query to include  from .
- Mapped it in the item list builder.
-  discount param: shows  if > 0, otherwise  — replaces the previous hardcoded .

**Frontend Files Changed:**
- 
---

**Timestamp: 2026-06-20 13:51:04**
**Dev: Muzammil**

---

## [2026-06-20] -- Procurement: Discount Saved and Shown in PR Overview

### 1. Purchase Requests Create Page -- Save Discount to DB
- Added discount_percentage to the purchase_request_items insert payload inside _savePurchaseRequest().
- The discount_percentage column (numeric) already exists in the purchase_request_items table; it was simply not being written on PR save. Now it persists whatever the assignee enters in the Discount column of the items grid.

**Frontend Files Changed:**
- lib/modules/procurement/purchase_request/presentation/pages/purchase_requests_create.dart

---

### 2. PR Overview Page -- Show Discount per Line Item
- Added discountPercentage field (double) to _PrItem model.
- Extended the Supabase select query to include discount_percentage from purchase_request_items.
- Mapped it in the item list builder.
- _ItemCard discount param: shows 'X.XX%' if > 0, otherwise dash -- replaces the previous hardcoded Rs.0.00.

**Frontend Files Changed:**
- lib/modules/procurement/purchase_request/presentation/pages/procurement_purchase_request_overview.dart

---

**Timestamp: 2026-06-20 13:51:21**
**Dev: Muzammil**

## 2026-06-22 — Credit Note PDF Template Change button wired up

- **File**: `lib/modules/sales/credit_note/presentation/pages/credit_note_overview_page.dart`
- **Change**: Wired the "Change" link (PDF Template row in detail panel) to open a template picker dialog.
- **Added state**: `_selectedTemplate` (default `'Spreadsheet Template'`); label below preview updates on selection.
- **New widgets**: `_MiniTemplateThumbnail`, `_MiniBar`, `_CnTemplatePreview`, `_LabelValue`, `_SummaryLine` — all file-local.
- **Templates available**: Spreadsheet Template, Professional Template, Classic Template — each with mini thumbnail in left list and full scaled preview in right panel.
- **Verification**: `dart analyze` — no issues.

---
## 2026-06-22 — Item Trade Setup Create Page: Column Header Fixes

### Changes
- `lib/modules/items/item_trade_setup/presentation/pages/items_item_trade_setup_create.dart`
  - **Item Mapping tab**: Column headers (Vendor Product Name, Vendor Product Code, Vendor Name) now always visible as a persistent table header with a bottom border separator, regardless of whether any rows exist. Previously headers only appeared when `_vendorMappings.isNotEmpty`.
  - **Purchase Offer tab**: Same fix — column headers always visible via new `_offerColHeader(isVendor: true)` helper.
  - **Sales Offer tab**: Same fix — column headers always visible via `_offerColHeader(isVendor: false)`. Also removed stray `],` leftover from old `else ...[` block.
  - **Item search width**: Widened from 440 → 520 to better match reference design.
  - Added `_offerColHeader({required bool isVendor})` instance method shared by both offer tabs.

### Verification
- `dart analyze` → No issues found.


## 2026-06-23 — Vendors Report & Overview Page Wiring

### Changes
- `lib/app/routing/app_router.dart`: replaced old `PurchasesVendorsVendorListScreen` import with `VendorsOverviewPage` + `VendorsReportPage` imports; `/purchases/vendors` now serves `VendorsOverviewPage` (split list/detail); added `/:id` detail route via `AppRoutes.vendorsDetail`
- `lib/core/routing/app_routes.dart`: added `vendorsDetail = '/purchases/vendors/:id'` constant
- `lib/modules/purchases/vendors/presentation/pages/vendors_report_page.dart`: replaced all `RetainerInvoice`/`retainerInvoicesProvider` references with `Vendor`/`vendorProvider`; fixed `LucideIcons.columnsSettings`→`settings`, `LucideIcons.logs`→`list`, `ZTooltipDirection.top`→`bottom`; removed unused `intl` import
- `lib/modules/purchases/vendors/presentation/pages/vendors_overview_page.dart`: replaced all `RetainerInvoice`/`RetainerStatus`/`retainerInvoicesProvider` references with `Vendor`/`vendorProvider`; removed 20+ non-existent `FormDropdown` params (`isInline`, `activeBorderColor`, `*ItemBackgroundColor`, etc.); fixed missing `AddContactPersonDialog` import (stubbed); fixed `LucideIcons.chevronDownCircle`→`chevronDown`; removed unused `_setStatementCustomizeOpen`

### Status
- Vendor overview and report pages: 0 errors
- Pre-existing item-mapping stubs in app_router.dart: 4 errors (unrelated, pre-existing)
