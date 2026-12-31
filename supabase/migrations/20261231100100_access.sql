-- Access control: tenant lookup helpers, row-level security and grants.

-- Helpers are SECURITY DEFINER because they read memberships, whose own policy
-- depends on them. They live in an unexposed schema and only ever answer
-- questions about the calling user. Being set-returning and row-independent,
-- they run once per statement rather than once per row.

create function app_private.my_organization_ids(min_role public.member_role)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select m.organization_id from public.memberships m
  where m.user_id = (select auth.uid()) and m.role >= min_role;
$$;

create function app_private.my_restaurant_ids(min_role public.member_role)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select r.id from public.restaurants r
  join public.memberships m on m.organization_id = r.organization_id
  where m.user_id = (select auth.uid()) and m.role >= min_role;
$$;

create function app_private.public_restaurant_ids()
returns setof uuid language sql stable security definer set search_path = '' as $$
  select r.id from public.restaurants r
  join public.organizations o on o.id = r.organization_id
  where r.is_published and not o.is_suspended;
$$;

-- Start from nothing, then grant exactly what the clients use.
revoke all on all tables in schema public from anon, authenticated;
revoke all on all functions in schema app_private from public;
grant usage on schema app_private to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to service_role;
grant select, insert, update, delete on all tables in schema app_private to service_role;
grant execute on function app_private.public_restaurant_ids() to anon, authenticated;
grant execute on function
  app_private.my_organization_ids(public.member_role),
  app_private.my_restaurant_ids(public.member_role) to authenticated;

alter table app_private.order_counters enable row level security;
alter table public.plans                enable row level security;
alter table public.profiles             enable row level security;
alter table public.organizations        enable row level security;
alter table public.memberships          enable row level security;
alter table public.invitations          enable row level security;
alter table public.restaurants          enable row level security;
alter table public.dining_tables        enable row level security;
alter table public.categories           enable row level security;
alter table public.dishes               enable row level security;
alter table public.orders               enable row level security;
alter table public.order_items          enable row level security;
alter table public.order_events         enable row level security;
alter table public.loyalty_transactions enable row level security;
alter table public.reviews              enable row level security;
alter table public.notifications        enable row level security;

-- Platform
grant select on public.plans to anon, authenticated;
create policy "plans are public" on public.plans for select to anon, authenticated using (true);

grant select, update (display_name, preferences, marketing_opt_in) on public.profiles to authenticated;
create policy "read own profile" on public.profiles for select to authenticated
  using (id = (select auth.uid()));
create policy "update own profile" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- plan_code and is_suspended are deliberately not updatable by tenants.
grant select, update (name) on public.organizations to authenticated;
create policy "members read organization" on public.organizations for select to authenticated
  using (id in (select app_private.my_organization_ids('staff')));
create policy "owners rename organization" on public.organizations for update to authenticated
  using (id in (select app_private.my_organization_ids('owner')))
  with check (id in (select app_private.my_organization_ids('owner')));

grant select, delete, update (role) on public.memberships to authenticated;
create policy "read memberships" on public.memberships for select to authenticated
  using (user_id = (select auth.uid())
         or organization_id in (select app_private.my_organization_ids('manager')));
create policy "owners change roles" on public.memberships for update to authenticated
  using (organization_id in (select app_private.my_organization_ids('owner')))
  with check (organization_id in (select app_private.my_organization_ids('owner')));
create policy "owners remove members, members leave" on public.memberships for delete to authenticated
  using (user_id = (select auth.uid())
         or organization_id in (select app_private.my_organization_ids('owner')));

grant select, insert, delete on public.invitations to authenticated;
create policy "owners read invitations" on public.invitations for select to authenticated
  using (organization_id in (select app_private.my_organization_ids('owner')));
create policy "owners invite" on public.invitations for insert to authenticated
  with check (organization_id in (select app_private.my_organization_ids('owner')));
create policy "owners revoke invitations" on public.invitations for delete to authenticated
  using (organization_id in (select app_private.my_organization_ids('owner')));

-- Restaurants
grant select on public.restaurants to anon, authenticated;
grant insert, delete on public.restaurants to authenticated;
grant update (name, slug, description, address, phone, currency, timezone, brand_color, logo_url,
              tax_rate_bp, prices_include_tax, loyalty_earn_bp, accepts_orders, is_published)
  on public.restaurants to authenticated;
create policy "published restaurants are public" on public.restaurants for select to anon, authenticated
  using (id in (select app_private.public_restaurant_ids()));
create policy "members read restaurants" on public.restaurants for select to authenticated
  using (organization_id in (select app_private.my_organization_ids('staff')));
create policy "owners add restaurants" on public.restaurants for insert to authenticated
  with check (organization_id in (select app_private.my_organization_ids('owner')));
create policy "managers edit restaurants" on public.restaurants for update to authenticated
  using (organization_id in (select app_private.my_organization_ids('manager')))
  with check (organization_id in (select app_private.my_organization_ids('manager')));
create policy "owners delete restaurants" on public.restaurants for delete to authenticated
  using (organization_id in (select app_private.my_organization_ids('owner')));

-- Tables: QR tokens are secrets, so diners go through resolve_table().
grant select, insert, delete, update (label, qr_token, is_active) on public.dining_tables to authenticated;
create policy "staff read tables" on public.dining_tables for select to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('staff')));
create policy "managers add tables" on public.dining_tables for insert to authenticated
  with check (restaurant_id in (select app_private.my_restaurant_ids('manager')));
create policy "managers edit tables" on public.dining_tables for update to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('manager')))
  with check (restaurant_id in (select app_private.my_restaurant_ids('manager')));
create policy "managers delete tables" on public.dining_tables for delete to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('manager')));

-- Menu
grant select on public.categories, public.dishes to anon, authenticated;
grant insert, delete, update (name, translations, sort_order, is_active)
  on public.categories to authenticated;
-- Ratings are maintained by trigger and must not be writable by tenants.
grant delete,
  insert (id, restaurant_id, category_id, name, description, translations, price_minor, image_url,
          video_url, dietary, allergens, calories, option_groups, is_available, is_popular, sort_order),
  update (category_id, name, description, translations, price_minor, image_url,
          video_url, dietary, allergens, calories, option_groups, is_available, is_popular, sort_order)
  on public.dishes to authenticated;

create policy "public categories" on public.categories for select to anon, authenticated
  using (is_active and restaurant_id in (select app_private.public_restaurant_ids()));
create policy "staff read categories" on public.categories for select to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('staff')));
create policy "managers add categories" on public.categories for insert to authenticated
  with check (restaurant_id in (select app_private.my_restaurant_ids('manager')));
create policy "managers edit categories" on public.categories for update to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('manager')))
  with check (restaurant_id in (select app_private.my_restaurant_ids('manager')));
create policy "managers delete categories" on public.categories for delete to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('manager')));

create policy "public dishes" on public.dishes for select to anon, authenticated
  using (restaurant_id in (select app_private.public_restaurant_ids()));
create policy "staff read dishes" on public.dishes for select to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('staff')));
create policy "managers add dishes" on public.dishes for insert to authenticated
  with check (restaurant_id in (select app_private.my_restaurant_ids('manager')));
create policy "managers edit dishes" on public.dishes for update to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('manager')))
  with check (restaurant_id in (select app_private.my_restaurant_ids('manager')));
create policy "managers delete dishes" on public.dishes for delete to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('manager')));

-- Orders are written only by the functions in the next migration.
grant select on public.orders, public.order_items, public.order_events,
  public.loyalty_transactions to authenticated;
create policy "managers read the audit trail" on public.order_events for select to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('manager')));
create policy "diners and staff read orders" on public.orders for select to authenticated
  using (user_id = (select auth.uid())
         or restaurant_id in (select app_private.my_restaurant_ids('staff')));
create policy "read items of visible orders" on public.order_items for select to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('staff'))
         or order_id in (select o.id from public.orders o where o.user_id = (select auth.uid())));
create policy "read own points" on public.loyalty_transactions for select to authenticated
  using (user_id = (select auth.uid()));

-- Reviews are public, but who wrote them (user_id, order_id) is not.
grant select (id, restaurant_id, dish_id, author_name, rating, comment, reply, created_at)
  on public.reviews to anon, authenticated;
grant update (reply) on public.reviews to authenticated;
create policy "public reviews" on public.reviews for select to anon, authenticated
  using (restaurant_id in (select app_private.public_restaurant_ids()));
create policy "staff read reviews" on public.reviews for select to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('staff')));
create policy "managers reply to reviews" on public.reviews for update to authenticated
  using (restaurant_id in (select app_private.my_restaurant_ids('manager')))
  with check (restaurant_id in (select app_private.my_restaurant_ids('manager')));

grant select, update (is_read) on public.notifications to authenticated;
create policy "read own notifications" on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));
create policy "mark own notifications" on public.notifications for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
