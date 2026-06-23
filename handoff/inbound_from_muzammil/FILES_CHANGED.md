# Files Changed

## Frontend

---

### `lib/modules/procurement/approvals/config/permissions.dart`
- **Added:** Stub file (PATH comment only — no implementation)
- **Modified:** Nothing
- **Removed:** Nothing
- **Reason:** Placeholder for future role/permission guard wiring for the Approvals sub-module. Must be populated before any permission-gated routes go live.

---

### `lib/modules/procurement/approvals/config/routes.dart`
- **Added:** Stub file (PATH comment only — no implementation)
- **Modified:** Nothing
- **Removed:** Nothing
- **Reason:** Placeholder for Approvals route constant definitions. Routes are currently defined directly in the main `app_router.dart`; this file is reserved for future module-local route extraction.

---

### `lib/modules/procurement/approvals/presentation/pages/procurement_approvals_overview.dart`
- **Added:**
  - Full `ProcurementApprovalsOverviewPage` (`ConsumerStatefulWidget`) — two-panel layout (left list, right detail)
  - Three private enums: `_ApprovalStatus`, `_EntityType`, `_StatusFilter`
  - Three private models: `_ProcessingStatus`, `_ApprovalItem`, `_ApprovalDetail`
  - `_loadApprovals()` — Supabase query on `purchase_request_approval` joined to `purchase_requests`, `users` (assignee), and `purchase_request_items` with nested `products`
  - Approve / Reject / On-Hold / Undo flows with overlay dialogs
  - Processing Summary widget showing RFQ / PO / Receive / Bill statuses
  - Status filter tab bar (All / Pending / Approved / Rejected)
  - Approval flow overlay (`_ApprovalFlowOverlay`) showing submitter → approver chain
  - Toast notification overlay for approval/rejection confirmations
  - Left panel compact list with hover + selection state
  - Right panel detail: header with action buttons, tabs (Items / Associated Transactions / History)
- **Modified:** Nothing (new file)
- **Removed:** Nothing
- **Reason:** Implements the Procurement Approvals overview screen — approvers can view, approve, reject, or put on hold purchase requests submitted for approval.

---

### `lib/modules/procurement/approvals/presentation/pages/procurement_approvals_report.dart`
- **Added:**
  - Full `ProcurementApprovalsReportPage` (`ConsumerStatefulWidget`)
  - Private enums: `_ApprovalStatus`, `_RequestType`, `_ApprovalStatusFilter`
  - Private model `_Approval`
  - `_loadApprovals()` — Supabase query on `purchase_request_approval` joined to `purchase_requests`
  - Filter bar (Status filter + Request Type filter chips)
  - Tabular list with approval ID, submitter, date, type, reference, amount, status
  - Color-coded status badges (Approved / Pending / Rejected)
- **Modified:** Nothing (new file)
- **Removed:** Nothing
- **Reason:** Read-only report view of all approval records with filtering by status and request type.

---

### `lib/modules/procurement/purchase_request/config/permissions.dart`
- **Added:** Stub file (PATH comment only)
- **Modified:** Nothing
- **Removed:** Nothing
- **Reason:** Reserved for Purchase Request permission guard wiring.

---

### `lib/modules/procurement/purchase_request/config/routes.dart`
- **Added:** Stub file (PATH comment only)
- **Modified:** Nothing
- **Removed:** Nothing
- **Reason:** Reserved for Purchase Request module-local route constants.

---

### `lib/modules/procurement/purchase_request/presentation/pages/procurement_demand_pool_dialog.dart`
- **Added:**
  - `showDemandPoolDialog(BuildContext)` — public entry point returning `Future<DemandPoolPayload?>`
  - `_normaliseDpStatus(String)` — status string normaliser for demand pool statuses
  - `_DpItem` model with substitution chain support
  - `_DemandPoolDialog` full-screen overlay dialog (`ConsumerStatefulWidget`)
  - Multi-step demand pool flow: item list (from Supabase `demand_pool` table) → selection → assignee + expected date → returns `DemandPoolPayload` to caller
  - Cross-module data loading: warehouse list (`warehouseProvider`), users (`userProvider`), items (`itemsController`), vendors (`vendorProvider`), sales orders (`salesOrderController`)
  - Substitution flow: user can replace a selected product with an alternative
  - Row-level selection with qty overrides
  - Tab bar: All Items / Selected
  - `DemandPoolLineItem` and `DemandPoolPayload` transfer models (exported and consumed by `purchase_requests_create.dart`)
- **Modified:** Nothing (new file)
- **Removed:** Nothing
- **Reason:** Allows creating a Purchase Request pre-filled from the demand pool — selecting unfulfilled demand items and assigning to an approver in one flow.

  **⚠ Pre-existing analyzer warning:**
  `unused_import: 'package:zerpai_erp/core/providers/entity_provider.dart'` at line 24. This import was brought in for a planned entity-scoped filter that was not yet implemented. Do not remove unless the entity-scoped demand pool filter is confirmed out of scope.

---

### `lib/modules/procurement/purchase_request/presentation/pages/procurement_purchase_request_overview.dart`
- **Added:**
  - `import 'package:zerpai_erp/shared/widgets/document/zerpai_document_view.dart'`
- **Modified:**
  - `_buildPdfPreview()` — replaced inline custom PDF card with `ZerpaiDocumentView` (shared letterhead widget). Now auto-loads org logo, company name, address, GSTIN from `orgSettingsProvider`. Document body uses `ZerpaiDocumentMetaRow`, `ZerpaiDocumentInfoBlock`, `ZerpaiDocumentTableHeader`, `ZerpaiDocumentHeaderCell`, `ZerpaiDocumentTableRow`, `ZerpaiDocumentDataCell`.
- **Removed:**
  - Hardcoded "ZERPAI ERP" title text, inline status pill, plain gray header cells, and custom item row containers from the old `_buildPdfPreview()`
- **Reason:** Align PR PDF document view with Sales Orders / Picklist document style — real org logo, company letterhead, diagonal status ribbon.

---

### `lib/modules/procurement/purchase_request/presentation/pages/procurement_requested_items_page.dart`
- **Added:**
  - Full `ProcurementRequestedItemsPage` (`ConsumerStatefulWidget`)
  - `_RequestedItem` model
  - Static hardcoded `_kItems` list (placeholder data — see Pending Work)
  - List view grouped by request number with quantity + remaining quantity display
  - "Create PR" action button navigating to `AppRoutes.procurementPurchaseRequestsCreate`
- **Modified:** Nothing (new file)
- **Removed:** Nothing
- **Reason:** Shows all items that have been raised in purchase requests with their fulfillment status. Currently uses static demo data.

---

### `lib/modules/procurement/purchase_request/presentation/pages/purchase_request_report.dart`
- **Added:**
  - Full `ProcurementPurchaseRequestsListPage` (`ConsumerStatefulWidget`)
  - `_PurchaseRequest` model, `_PrStatus` enum, `_parsePrStatus()` and `_fmtDate()` helpers
  - `_loadPurchaseRequests()` — Supabase query on `purchase_requests` joined to `users` (assignee) and `purchase_request_items` (amount aggregation)
  - Column-resizable table (uses `ColResizeHandle` shared widget)
  - Column visibility customisation via `TableHeaderMenu`
  - CSV export via `dart:html` `AnchorElement` (web-only — `avoid_web_libraries_in_flutter` suppressed)
  - Row-level navigation to PR overview on tap
  - Status color-coding (Approved / On Hold / Awaiting Approval / Rejected)
  - Import of `procurement_demand_pool_dialog.dart` for "From Demand Pool" PR creation flow
- **Modified:** Nothing (new file)
- **Removed:** Nothing
- **Reason:** Full PR list/report page with Supabase-backed data, column customisation, and CSV export.

---

### `lib/modules/procurement/purchase_request/presentation/pages/purchase_requests_create.dart`
- **Added:**
  - Full `ProcurementPurchaseRequestsCreatePage` (`ConsumerStatefulWidget`)
  - Public transfer models: `DemandPoolLineItem`, `DemandPoolPayload` (exported; consumed by demand pool dialog)
  - `_LineItem` mutable line model with 7 `TextEditingController`s + computed `estimatedAmount`
  - `_DeliveryAddress`, `_AssigneeOption`, `_VendorOption` value models
  - Full Create/Edit form: expected date picker, assignee dropdown, delivery address, multi-line item table (item name, description, category, preferred vendor, qty, planned qty, pending qty, rate, discount, currency, reporting tags, substitution chain)
  - `_loadCategories()`, `_loadAssignees()`, `_loadVendors()` — Supabase queries
  - `_loadExistingPr()` — populates form when `editId` is provided (edit mode)
  - `_prefillFromDemandPool()` — maps `DemandPoolPayload` into line items when `fromDemandPool` is set
  - `_savePr()` — upsert to `purchase_requests` + `purchase_request_items`; inserts approval record to `purchase_request_approval`; updates demand pool item statuses to `'PR_CREATED'`
  - Keyboard shortcut handler: `Ctrl+S` → save draft, `Ctrl+Enter` → save & submit
  - Discard Guard dialog on unsaved changes + `Esc` key
  - `Alt+N` indicator for new-entry action
  - Expandable line-item rows for reporting tags (ADGF, Schedule, Demo Reporting Tag)
  - Vendor substitution tracking (substitution chain per line item)
- **Modified:** Nothing (new file)
- **Removed:** Nothing
- **Reason:** Full PR create/edit form supporting three entry modes: blank, edit (by PR ID), and pre-filled from demand pool.

---

### `lib/modules/procurement/purchase_request/providers/purchase_request_provider.dart`
- **Added:**
  - `PrStatus` enum (4 values: `awaitingApproval`, `approved`, `onHold`, `rejected`)
  - `PurchaseRequestRecord` model (immutable fields, mutable `status`, computed `approver` getter)
  - `PurchaseRequestNotifier extends StateNotifier<List<PurchaseRequestRecord>>` with `nextNumber()` and `add()` methods
  - `purchaseRequestProvider` — `StateNotifierProvider` registration
  - `prDateToday()` — utility returning today's date as `DD-MM-YYYY`
- **Modified:** Nothing (new file)
- **Removed:** Nothing
- **Reason:** In-memory Riverpod provider for local PR state (used for sequential number generation and temporary state during the create flow before Supabase persistence).

## Backend

No backend changes.

## Database

No database changes in this package. Supabase tables consumed (read/write) by this module:
- `purchase_requests`
- `purchase_request_items`
- `purchase_request_approval`
- `demand_pool` (read + status update to `'PR_CREATED'`)
- `products` (read via join)
- `users` (read via join on `assignee_id`)
- `categories` (read)
- `vendors` (read)
- `warehouses` / `branches` (read via inventory and auth providers)
