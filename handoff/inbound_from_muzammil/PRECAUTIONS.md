# Precautions

---

## RISK 1 — `procurement_requested_items_page.dart` uses hardcoded static data [CRITICAL — PRODUCTION BLOCKER]

**File:** `procurement_requested_items_page.dart`

**Issue:** The `_kItems` list is a hardcoded constant containing 6 demo items. There is no Supabase query. This page is fully non-functional with real data.

**Action required before production:** Replace `_kItems` with a `_loadRequestedItems()` method querying `purchase_request_items` joined to `purchase_requests`, filtered by entity.

---

## RISK 2 — PR status transitions (Mark As Processed, On Hold) are UI-only — not persisted [HIGH]

**File:** `procurement_purchase_request_overview.dart`

**Issue:** `_showMarkAsProcessedDialog`, `_showMarkAsOnHoldDialog`, `_showUndoProcessedDialog`, `_showUndoOnHoldDialog` update `_isProcessed` and `_isOnHold` local state only. No `Supabase.instance.client.from('purchase_requests').update(...)` call is made.

**Consequence:** Status changes made in the overview page are lost on page reload.

**Action required:** Wire the `onConfirm` callbacks to a Supabase `update` call before enabling these actions in production.

---

## RISK 3 — Unused import in `procurement_demand_pool_dialog.dart` (`entityProvider`) [MEDIUM]

**File:** `procurement_demand_pool_dialog.dart`, line 24

**Issue:** `import 'package:zerpai_erp/core/providers/entity_provider.dart'` is imported but never referenced. `dart analyze` emits a warning: `unused_import`.

**Action:** Either implement entity-scoped filtering in the demand pool query (filter `demand_pool` rows by the active branch/entity), or remove the import. Do not silently suppress the warning.

---

## RISK 4 — `purchase_request_approval` table dependency not confirmed in all environments [HIGH]

**Files:** `procurement_approvals_overview.dart`, `purchase_requests_create.dart`

**Issue:** The `purchase_request_approval` table is queried and written to in multiple places. If this table does not exist in a target environment's Supabase project (dev/staging/prod), all approval flows will throw a `PostgrestException` at runtime.

**Action:** Confirm the table exists and has the correct schema in all Supabase environments before merging. See `MIGRATIONS_OR_SQL.md` for the expected schema.

---

## RISK 5 — `demand_pool` status mutation on PR save [MEDIUM]

**File:** `purchase_requests_create.dart`, `_savePr()` method

**Issue:** When a PR is saved with items that originated from the demand pool, the matching `demand_pool` rows are bulk-updated to status `'PR_CREATED'`. If the PR save to `purchase_requests` succeeds but the demand pool update fails (network timeout, RLS policy), the data is inconsistent: the PR exists but the demand pool items still show as `OPEN`.

**Action:** Wrap both operations in a Supabase database function / RPC call (transactional) rather than two separate client calls, or add a retry/compensation mechanism.

---

## RISK 6 — CSV export is web-only (`dart:html`) [MEDIUM — mobile blocker]

**File:** `purchase_request_report.dart`

**Issue:** The CSV download uses `html.AnchorElement().click()` which only works in a browser. The file suppresses `avoid_web_libraries_in_flutter`. If this codebase is ever compiled for Android or iOS, this will fail to compile or crash at runtime.

**Action:** If mobile support is planned, replace with `path_provider` + `share_plus` gated behind a `kIsWeb` check.

---

## RISK 7 — Deep Supabase join in `procurement_approvals_overview.dart` — no pagination [LOW-MEDIUM at scale]

**File:** `procurement_approvals_overview.dart`, `_loadApprovals()`

**Issue:** The query loads ALL approval records in a single request with no `.range()` / `.limit()` pagination. For organisations with >200 PRs, this may exceed the Supabase default row limit (1000) or be slow.

**Action:** Add `.range(0, 99)` pagination and a "Load More" or infinite-scroll pattern before production at scale.

---

## RISK 8 — `orgSettingsProvider` null in PR PDF view [LOW]

**File:** `procurement_purchase_request_overview.dart` → `ZerpaiDocumentView`

**Issue:** `ZerpaiDocumentView` watches `orgSettingsProvider`. If the provider is loading or returns null (org settings not configured), the document header shows placeholder text and no logo. This is gracefully handled but will look degraded in a fresh Supabase project with no org settings configured.

**Action:** Ensure org settings (name, address, logo URL) are seeded before demoing or going live.

---

## RISK 9 — `PurchaseRequestNotifier` in-memory state is not persisted [LOW]

**File:** `purchase_request_provider.dart`

**Issue:** `purchaseRequestProvider` is a `StateNotifierProvider` that holds an in-memory list. This list is lost on hot-restart and is NOT the source of truth. It is used only for local sequence number generation and temporary navigation state.

**Action:** Do not rely on this provider for any persistent or cross-session state. All real data must come from Supabase queries.

---

## RISK 10 — Cross-module imports in `procurement_demand_pool_dialog.dart` [LOW]

**File:** `procurement_demand_pool_dialog.dart`

**Issue:** The demand pool dialog imports from 6 different modules:
- `inventory` (warehouse)
- `auth` (user)
- `items` (items controller + model)
- `purchases/vendors` (vendor provider + model)
- `sales/customers` (customer model)
- `sales/sales_orders` (sales order model + controller)

Any breaking change in the public API of these modules (model field rename, provider rename) will break the demand pool dialog at compile time.

**Action:** When refactoring any of these cross-module dependencies, check `procurement_demand_pool_dialog.dart` for usage impact.
