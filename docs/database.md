# Database

The schema lives in `supabase/migrations`, in order:

| File | Contents |
| --- | --- |
| `…_schema.sql` | Tables, constraints, indexes, plans |
| `…_access.sql` | Row-level security and column grants |
| `…_functions.sql` | Business rules and the functions the app calls |
| `…_platform.sql` | Realtime publication and image storage |

## Tables

```mermaid
erDiagram
  plans ||--o{ organizations : "limits"
  organizations ||--o{ memberships : has
  organizations ||--o{ invitations : sends
  organizations ||--o{ restaurants : owns
  restaurants ||--o{ dining_tables : has
  restaurants ||--o{ categories : has
  categories ||--o{ dishes : contains
  restaurants ||--o{ orders : receives
  orders ||--o{ order_items : contains
  orders ||--o{ order_events : "audited by"
  orders ||--o{ loyalty_transactions : "earns and spends"
  dishes ||--o{ reviews : receives
```

`profiles` and `notifications` belong to users. Choices on a dish (size, sides,
extras) are a validated JSON column, `dishes.option_groups`, so a dish and its
choices are always saved together.

## Tenant isolation

- Every tenant-owned row carries `restaurant_id` or `organization_id`, and
  policies compare it with the caller's memberships.
- Composite foreign keys stop a row from pointing into another tenant: a dish
  cannot be filed under someone else's category.
- Column grants protect what row policies cannot. Tenants cannot write
  `plan_code`, `is_suspended`, `rating_sum` or a restaurant's `organization_id`.
- Table tokens are visible only to staff. Diners exchange a token through
  `resolve_table`.
- Reviews are public, but the author's `user_id` and `order_id` are not.

Privileged code is in the `app_private` schema, which the Data API does not
expose. `public` holds thin wrappers with explicit `EXECUTE` grants.

## Functions the app calls

| Function | Who | Does |
| --- | --- | --- |
| `resolve_table` | anyone | Turns a scanned token into a table |
| `place_order` | diner | Prices the cart from the database and creates the order |
| `set_order_status` | staff, diner | Moves an order one step; diners may only withdraw a pending, unpaid one |
| `record_payment` | staff | Marks an order paid |
| `set_dish_availability` | staff | Marks a dish sold out |
| `submit_review` | diner | Reviews a dish they were served |
| `my_points` | diner | Points per restaurant |
| `create_organization` | account | Opens a business; the caller becomes owner |
| `my_invitations`, `answer_invitation` | account | Joins a team by verified email |
| `list_members` | manager | Team with names and emails |
| `restaurant_analytics` | manager, paid plan | Sales figures in the restaurant's timezone |
| `send_promotion` | manager, paid plan | Notifies opted-in past diners, once a day |
| `delete_my_account` | anyone signed in | Erases the account; blocked for a sole owner |

## Order rules

```mermaid
stateDiagram-v2
  [*] --> pending
  pending --> confirmed
  confirmed --> preparing
  preparing --> ready
  ready --> served
  served --> refunded
  pending --> cancelled
  confirmed --> cancelled
  preparing --> cancelled
  ready --> cancelled
```

- Undoing a **paid** order needs a manager, whether by refund or cancellation.
- One loyalty point is worth one minor currency unit. Points are earned on spend
  after discounts, without tips, once an order is both served and paid.
- Cancelling or refunding returns spent points and takes back earned ones.
- Team members earn no points and cannot review at their own restaurants.
- `order_events` records every step and payment with who made it. Managers can
  read it; nobody can edit it. Staff emails stay in it after an account is
  deleted, so that payments remain attributable. Mention this in your staff
  privacy notice.

## Errors

Rule violations raise a short code as the message, such as `dish_unavailable`
or `plan_limit_dishes`. `lib/src/core/l10n.dart` turns codes into sentences.
A new code needs an entry there, or users see the generic message.

## Tests

`supabase/tests/run.sh` applies the migrations to throwaway databases on any
PostgreSQL 15+ server and runs three suites side by side: `isolation`,
`orders` and `tenancy`. `shim.sql` stands in for the parts of Supabase the
migrations use. It does not cover Realtime, Storage or Auth themselves.
