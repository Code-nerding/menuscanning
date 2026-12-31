# Businesses, roles and plans

A **business** (`organizations`) is the paying customer. It owns one or more
**restaurants**, each with its own menu, tables, currency, tax, timezone, brand
colour and loyalty rate. A person can belong to several businesses.

## Roles

| | Staff | Manager | Owner |
| --- | :-: | :-: | :-: |
| See and advance orders, record payments | ✓ | ✓ | ✓ |
| Mark dishes sold out | ✓ | ✓ | ✓ |
| Edit menu, tables and settings | | ✓ | ✓ |
| Refund, cancel a paid order | | ✓ | ✓ |
| Reply to reviews, insights, promotions | | ✓ | ✓ |
| Add restaurants, manage the team | | | ✓ |

A business always keeps at least one owner.

Invitations are matched to the invitee's verified email. They appear under
**Account → Manage a restaurant**. No email is sent yet, so tell the person.

## Plans

| | Free | Growth | Scale |
| --- | --- | --- | --- |
| Restaurants | 1 | 5 | 100 |
| Dishes per restaurant | 40 | 300 | 2,000 |
| Team members | 3 | 25 | 500 |
| Insights and promotions | | ✓ | ✓ |

These are starting values, not market research. They are rows in `plans`, so
changing one needs no release:

```sql
update public.plans set max_dishes = 60 where code = 'free';
```

Lowering a limit does not remove anything; it only blocks new additions.

## Running the platform

There is no operator screen and no subscription billing yet. Use the Supabase
SQL editor:

```sql
-- After a customer pays
update public.organizations set plan_code = 'growth' where id = '…';

-- Hide a business's menus and stop its orders, keeping its data
update public.organizations set is_suspended = true where id = '…';
```

Tenants cannot change either column themselves.
