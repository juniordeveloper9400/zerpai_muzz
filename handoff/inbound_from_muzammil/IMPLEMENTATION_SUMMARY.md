# Implementation Summary

## Module
Procurement — Purchase Request + Approvals

---

## What Was Implemented

### 1. Purchase Request Create / Edit Form (`purchase_requests_create.dart`)

**Entry modes (3):**
- **Blank create** — default, opens empty form
- **Edit** — triggered by `editId` query param; loads existing PR from Supabase and populates the form
- **From Demand Pool** — triggered by `fromDemandPool: DemandPoolPayload` constructor param; pre-fills line items from selected demand pool entries

**Form fields:**
- Expected date (uses `ZerpaiDatePicker`)
- Assignee (dropdown backed by `users` table)
- Delivery address (6 sub-fields: name, street1, street2, city/state, zip, country, phone)
- Line item table (multi-row):
  - Item name (autocomplete backed by `itemsController`)
  - Description
  - Category (dropdown)
  - Preferred vendor (dropdown)
  - Required qty / Planned qty / Pending qty
  - Estimated rate (numeric, blocks non-numeric input)
  - Discount (amount or %)
  - Currency (default INR)
  - Expandable section: ADGF, Schedule, Demo Reporting Tag

**Persistence flow (`_savePr()`):**
1. Upsert to `purchase_requests` (creates or updates by `request_number`)
2. Delete existing `purchase_request_items` for this PR then re-insert all current line items
3. Insert record to `purchase_request_approval` (status `PENDING_APPROVAL`)
4. If line items came from demand pool: bulk-update `demand_pool` rows matching `demandPoolIds` to status `'PR_CREATED'`

**Keyboard shortcuts:** `Ctrl+S` (save draft), `Ctrl+Enter` (save + submit), `Esc` (discard guard), `Alt+N` (new entry visual indicator)

---

### 2. Demand Pool Dialog (`procurement_demand_pool_dialog.dart`)

**Purpose:** Allows a buyer to browse the demand pool (unfulfilled sales order demand) and generate a Purchase Request pre-filled with those items.

**Flow:**
1. Dialog opens via `showDemandPoolDialog(context)` — returns `DemandPoolPayload?`
2. Loads demand pool items from Supabase with cross-table joins (products, warehouses, sales orders, branches, customers)
3. User selects items, optionally edits qty, optionally substitutes products
4. User sets assignee + expected date
5. Dialog returns `DemandPoolPayload(lineItems, assigneeId, assigneeName, expectedDate)` to the caller
6. Caller (`purchase_request_report.dart`) passes payload to `ProcurementPurchaseRequestsCreatePage(fromDemandPool: payload)`

**Transfer models (`DemandPoolLineItem`, `DemandPoolPayload`):**
These are defined in `purchase_requests_create.dart` and re-exported via `show DemandPoolLineItem, DemandPoolPayload` in the demand pool dialog. This avoids circular imports — the dialog depends on the create page's public models, not the reverse.

**Cross-module dependencies:**
- `warehouseProvider` (inventory module)
- `userProvider` (auth module)
- `itemsController` (items module)
- `vendorProvider` (purchases module)
- `salesOrderController` (sales module)
- `entityProvider` (core — imported but **not yet used**, see Precautions)

---

### 3. Purchase Request Overview (`procurement_purchase_request_overview.dart`)

**Two-panel layout:** Left panel (360px fixed) lists all PRs from Supabase. Right panel shows detail for the selected PR.

**Detail panel sections:**
- 64px header: Status sub-label + PR number + Edit button + Create dropdown (if APPROVED) + More menu + Close
- Status bar: colored status text + "Show PDF View" toggle
- When PDF view OFF: Status banner (if ON_HOLD) + Processing Summary card + Info card (Approver, Notes, Delivery Address, Reference, Documents) + Tabs (Items / Associated Transactions / History)
- When PDF view ON: `ZerpaiDocumentView` with org logo, company letterhead, `ZerpaiDocumentMetaRow`, `ZerpaiDocumentTableHeader`, item rows, total

**Supabase queries:**
- Left panel: `purchase_requests` joined to `purchase_request_items` (amount sum)
- Right panel: `purchase_requests` joined to `users` (assignee) + separate `purchase_request_items` query

**Status transitions (UI-only — not yet persisted to DB):**
- Mark As Processed / Undo Processed
- Mark As On Hold / Undo On Hold (with reason dialog)

---

### 4. Purchase Request Report / List (`purchase_request_report.dart`)

**Features:**
- Supabase-backed list of all PRs with status, submitter, expected date, approver, assignee, amount
- Column resize via `ColResizeHandle`
- Column visibility toggle via `TableHeaderMenu`
- CSV export (`dart:html` — web only)
- Row tap → navigate to PR overview
- "From Demand Pool" button → open demand pool dialog → navigate to create form with payload
- Status filter tabs

---

### 5. Approvals Overview (`procurement_approvals_overview.dart`)

**Purpose:** Dedicated approval queue for managers/approvers.

**Supabase query:** `purchase_request_approval` joined to `purchase_requests`, `users` (assignee), `purchase_request_items`, and `products`.

**Actions:**
- Approve (updates `purchase_request_approval.status` + `purchase_requests.status` to `APPROVED`)
- Reject (with reason — updates to `REJECTED`, stores rejection reason)
- Mark On Hold (with reason)
- Undo On Hold

**UI Features:**
- Status filter: All / Pending / Approved / Rejected
- Left list + right detail panels
- Approval flow overlay (submitter → approver chain visualization)
- Toast notifications on approval/rejection actions
- Items tab, Associated Transactions tab, History tab

---

### 6. Approvals Report (`procurement_approvals_report.dart`)

**Purpose:** Read-only tabular report of all approval records.

**Filters:** Status (All/Pending/Approved/Rejected) + Request Type (All/PR/PO/Bill)

**Data:** Loaded from Supabase `purchase_request_approval` joined to `purchase_requests`.

---

### 7. Provider (`purchase_request_provider.dart`)

**Purpose:** In-memory Riverpod `StateNotifierProvider` for client-side PR state during the create flow.

**Usage:** `nextNumber()` generates sequential PR numbers before Supabase generates the real sequence. `add()` stores locally created records. This is a **transient/local** provider — it is NOT the source of truth for persisted data. Persisted PRs are always fetched directly from Supabase.

---

## Architecture Decisions

1. **Transfer models defined in consumer, exported from dependency.** `DemandPoolLineItem` / `DemandPoolPayload` live in `purchase_requests_create.dart` (the consumer). The demand pool dialog imports them via `show` re-export. This avoids having a separate `models/` file for two small transfer objects, and keeps the direction of dependency correct (dialog depends on create page's public API, not vice-versa).

2. **Approval status updates are Supabase direct writes, not through a service layer.** The approvals overview calls `Supabase.instance.client.from('purchase_request_approval').update(...)` inline in the widget. This was a deliberate shortcut for speed; it should be extracted to a `ProcurementApprovalRepository` in a future refactor.

3. **`purchase_request_provider.dart` is parallel to, not replacing, Supabase.** The local provider is used for sequence number generation and temporary list state during navigation. The `_loadApprovals()` / `_loadItems()` always re-fetches from Supabase on mount.

4. **CSV export uses `dart:html` (web-only).** `purchase_request_report.dart` suppresses `avoid_web_libraries_in_flutter`. If Android/iOS targets are added, this must be replaced with `path_provider` + `share_plus` or a platform-agnostic approach.

5. **Config stubs (`permissions.dart`, `routes.dart`) are intentionally empty.** They reserve the namespace for future permission guard and route constant extraction. Do not delete them.

---

## New Flows Introduced

1. **Demand Pool → Purchase Request flow:** Demand Pool Dialog → DemandPoolPayload → Create Page prefill → Supabase save → demand_pool status update
2. **PR Approval flow:** Create Page saves to `purchase_request_approval` → Approvals Overview lists pending → Approve/Reject/Hold actions → status propagated to `purchase_requests`
3. **PR Edit flow:** Overview page Edit button → Create page with `editId` → loads existing PR → re-saves (upsert)

---

## Existing Flows Affected

- **Purchase Request Overview PDF view** now depends on `orgSettingsProvider` (shared). If that provider's data contract changes, the PR overview is affected.
- **Demand pool item status** is mutated when a PR is saved. Downstream demand pool views must account for items in `'PR_CREATED'` status.

---

## Security Considerations

- All Supabase queries run under the authenticated user's session. RLS policies on `purchase_requests`, `purchase_request_approval`, and `demand_pool` must permit the logged-in user's entity scope.
- No raw SQL is written; all queries use the Supabase Dart client's `select/insert/update/upsert` fluent API.
- No secrets or credentials are hardcoded anywhere.

---

## Performance Impact

- `procurement_approvals_overview.dart` runs a single deep join on load (approval → PR → user + items → products). For large datasets this may be slow. Consider pagination or a server-side aggregate endpoint if the approval queue exceeds ~500 records.
- `purchase_request_report.dart` loads all PRs on mount. Server-side pagination should be added before production at scale.

---

## Pending Work

1. **`procurement_requested_items_page.dart` uses hardcoded static data** — must be replaced with a real Supabase query before production use.
2. **Approval status writes are inline in the widget** — should be extracted to `ProcurementApprovalRepository`.
3. **`entityProvider` import in `procurement_demand_pool_dialog.dart` is unused** — entity-scoped demand pool filtering was planned but not implemented. Either implement or remove.
4. **Config stubs** (`permissions.dart` × 2, `routes.dart` × 2) need implementation before permission guards and module-local routing are wired up.
5. **CSV export is web-only** — needs `path_provider` / `share_plus` path for mobile targets.
6. **PR status transitions (Mark As Processed, On Hold) in overview page are UI-only** — not persisted to DB yet. Must call `purchase_requests.update(status: ...)` when those flows are finalised.
