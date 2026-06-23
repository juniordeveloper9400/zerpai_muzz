# Migrations or SQL

No new migrations were created in this handoff. No schema changes were made.

---

## Supabase Tables Consumed (Must Exist Before Deploying)

The procurement module reads and writes the following tables. Confirm all exist with the correct schema in every target environment (dev / staging / prod) before merging.

---

### `purchase_requests`

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | auto-generated |
| `request_number` | text UNIQUE | e.g. PR-00066 |
| `status` | text | OPEN / PENDING_APPROVAL / APPROVED / ON_HOLD / REJECTED / PROCESSED |
| `expected_date` | date | ISO 8601 |
| `assignee_id` | uuid FK → `users.id` | nullable |
| `reason` | text | on-hold or rejection reason, nullable |
| `entity_id` | uuid FK → `organisation_branch_master.id` | multi-tenancy key |
| `created_at` | timestamptz | |

---

### `purchase_request_items`

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | |
| `purchase_request_id` | uuid FK → `purchase_requests.id` | |
| `product_id` | uuid FK → `products.id` | |
| `required_qty` | integer | |
| `planned_qty` | integer | |
| `pending_qty` | integer | |
| `estimated_rate` | numeric | |
| `discount_percentage` | numeric | |
| `estimated_amount` | numeric | |
| `line_status` | text | PENDING / ORDERED / RECEIVED |
| `vendor_id` | uuid FK → `vendors.id` | nullable |
| `entity_id` | uuid FK → `organisation_branch_master.id` | |

---

### `purchase_request_approval`

**⚠ This table is critical — approvals flow will crash at runtime if it does not exist.**

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | |
| `purchase_request_id` | uuid FK → `purchase_requests.id` | |
| `status` | text | PENDING_APPROVAL / APPROVED / REJECTED / ON_HOLD |
| `rejection_reason` | text | nullable |
| `notes` | text | nullable |
| `created_at` | timestamptz | |
| `entity_id` | uuid FK → `organisation_branch_master.id` | |

**Rollback note:** If this table does not exist, comment out the `_savePr()` insertion block and the `_loadApprovals()` query in the approvals overview until the table is created.

---

### `demand_pool`

Read and updated (status → `'PR_CREATED'`) by `purchase_requests_create.dart`.

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | |
| `product_id` | uuid FK → `products.id` | |
| `entity_id` | uuid FK → `organisation_branch_master.id` | |
| `status` | text | OPEN / PR_CREATED / PO_CREATED / FULFILLED / CANCELLED / etc. |
| `req_qty` | integer | |
| `planned_qty` | integer | |
| `pending_qty` | integer | |
| `vendor_id` | uuid | nullable |

---

## RLS Considerations

- `purchase_requests`, `purchase_request_items`, `purchase_request_approval`, `demand_pool` are business-owned tables and must have RLS policies scoped by `entity_id`.
- The logged-in user must have SELECT + INSERT + UPDATE permissions on all four tables.
- `users` and `products` are global tables — no entity_id filter; RLS should allow SELECT for authenticated users.

---

## No Migration Files Were Created

If `purchase_request_approval` does not exist in a target environment, use the following SQL to create it:

```sql
-- Run only if purchase_request_approval does not exist
CREATE TABLE purchase_request_approval (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  purchase_request_id uuid NOT NULL REFERENCES purchase_requests(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'PENDING_APPROVAL',
  rejection_reason text,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  entity_id uuid NOT NULL REFERENCES organisation_branch_master(id)
);

-- RLS
ALTER TABLE purchase_request_approval ENABLE ROW LEVEL SECURITY;

CREATE POLICY "entity_scoped_select" ON purchase_request_approval
  FOR SELECT USING (entity_id = current_setting('app.entity_id')::uuid);

CREATE POLICY "entity_scoped_insert" ON purchase_request_approval
  FOR INSERT WITH CHECK (entity_id = current_setting('app.entity_id')::uuid);

CREATE POLICY "entity_scoped_update" ON purchase_request_approval
  FOR UPDATE USING (entity_id = current_setting('app.entity_id')::uuid);
```

**Rollback:** `DROP TABLE purchase_request_approval;`

**Execution order:** Must run after `purchase_requests` table exists.
