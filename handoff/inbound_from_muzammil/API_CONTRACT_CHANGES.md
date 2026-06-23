# API Contract Changes

No API contract changes.

No backend endpoints were added, modified, or removed.
No NestJS controllers, DTOs, or routes were touched.
No request/response structure changes.
No authentication or authorization middleware was changed.

---

## Supabase Direct Client Usage (Not REST API — Internal Only)

The procurement module uses the Supabase Dart client directly. These are not REST API contracts visible to external consumers — they are internal database queries scoped to the frontend. Documented here for merge awareness:

### Tables Written To

| Table | Operation | Trigger |
|---|---|---|
| `purchase_requests` | UPSERT | PR save (create or edit) |
| `purchase_request_items` | DELETE then INSERT | PR save (full line item replacement) |
| `purchase_request_approval` | INSERT | PR save (creates approval record on submit) |
| `purchase_request_approval` | UPDATE (status, rejection_reason) | Approve / Reject / On Hold actions in approvals overview |
| `demand_pool` | UPDATE (status → 'PR_CREATED') | PR save when line items originated from demand pool |

### Tables Read From

| Table | Join Depth | Consumer |
|---|---|---|
| `purchase_requests` | + `users` + `purchase_request_items` + `products` | Overview, Report, Approvals |
| `purchase_request_approval` | + `purchase_requests` + `users` + `purchase_request_items` + `products` | Approvals Overview, Approvals Report |
| `demand_pool` | + `products` + `branches` + `sales_orders` | Demand Pool Dialog |
| `categories` | none | Create form category dropdown |
| `users` | none | Create form assignee dropdown, Approvals Overview |
| `vendors` | none | Create form vendor dropdown |

### No NestJS Backend Endpoints Were Touched

All procurement functionality in this handoff uses Supabase PostgREST directly. If a future iteration moves these queries to a NestJS service layer, this document must be updated with the new endpoint contracts.
