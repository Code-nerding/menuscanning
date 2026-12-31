-- Business rules.
--
-- Privileged implementations live in app_private; public.* holds thin
-- SECURITY INVOKER wrappers, which are all the Data API can see. Failures raise
-- a stable, machine-readable code as the message (e.g. 'dish_unavailable') that
-- the app translates.

create function app_private.fail(code text) returns void
language plpgsql set search_path = '' as $$
begin
  raise exception using errcode = 'P0001', message = code;
end $$;

create function app_private.require_user() returns uuid
language plpgsql stable set search_path = '' as $$
begin
  if auth.uid() is null then perform app_private.fail('not_authenticated'); end if;
  return auth.uid();
end $$;

-- For actions that need a real account, not an anonymous diner session.
create function app_private.require_account() returns uuid
language plpgsql stable set search_path = '' as $$
begin
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    perform app_private.fail('account_required');
  end if;
  return app_private.require_user();
end $$;

create function app_private.require_restaurant(p_restaurant uuid, min_role public.member_role)
returns void language plpgsql stable set search_path = '' as $$
begin
  if p_restaurant is null
     or p_restaurant not in (select app_private.my_restaurant_ids(min_role)) then
    perform app_private.fail('forbidden');
  end if;
end $$;

-- Profiles ------------------------------------------------------------------

create function app_private.create_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, left(coalesce(new.raw_user_meta_data ->> 'display_name', ''), 80));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function app_private.create_profile();

create function app_private.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare v_user uuid := app_private.require_user();
begin
  if exists (
    select 1 from public.memberships m
    where m.user_id = v_user and m.role = 'owner' and not exists (
      select 1 from public.memberships o
      where o.organization_id = m.organization_id and o.role = 'owner' and o.user_id <> v_user)
  ) then
    perform app_private.fail('last_owner');
  end if;
  delete from auth.users where id = v_user;
end $$;

-- Validation ----------------------------------------------------------------

create function app_private.check_restaurant() returns trigger
language plpgsql set search_path = '' as $$
begin
  if not exists (select 1 from pg_catalog.pg_timezone_names where name = new.timezone) then
    perform app_private.fail('invalid_timezone');
  end if;
  return new;
end $$;
create trigger check_restaurant before insert or update of timezone on public.restaurants
  for each row execute function app_private.check_restaurant();

create function app_private.check_dish() returns trigger
language plpgsql set search_path = '' as $$
declare
  g jsonb;
  o jsonb;
  n int;
begin
  if jsonb_typeof(new.option_groups) <> 'array' or jsonb_array_length(new.option_groups) > 20 then
    perform app_private.fail('invalid_options');
  end if;
  for g in select * from jsonb_array_elements(new.option_groups) loop
    if coalesce(g ->> 'id', '') = '' or coalesce(btrim(g ->> 'name'), '') = ''
       or jsonb_typeof(g -> 'options') is distinct from 'array'
       or jsonb_typeof(g -> 'min') is distinct from 'number'
       or jsonb_typeof(g -> 'max') is distinct from 'number' then
      perform app_private.fail('invalid_options');
    end if;
    n := jsonb_array_length(g -> 'options');
    if n not between 1 and 50 or (g ->> 'min')::int < 0 or (g ->> 'max')::int < 1
       or (g ->> 'min')::int > (g ->> 'max')::int or (g ->> 'min')::int > n then
      perform app_private.fail('invalid_options');
    end if;
    for o in select * from jsonb_array_elements(g -> 'options') loop
      if coalesce(o ->> 'id', '') = '' or coalesce(btrim(o ->> 'name'), '') = ''
         or jsonb_typeof(o -> 'price_minor') is distinct from 'number'
         or (o ->> 'price_minor')::numeric not between 0 and 1000000000
         or (o ->> 'price_minor')::numeric % 1 <> 0 then
        perform app_private.fail('invalid_options');
      end if;
    end loop;
  end loop;
  -- Orders refer to options by id alone, so ids must be unique within a dish.
  if exists (
    select 1 from jsonb_array_elements(new.option_groups) gr,
                  jsonb_array_elements(gr -> 'options') op
    group by op ->> 'id' having count(*) > 1) then
    perform app_private.fail('invalid_options');
  end if;
  return new;
end $$;
create trigger check_dish before insert or update of option_groups on public.dishes
  for each row execute function app_private.check_dish();

-- Plan limits ---------------------------------------------------------------
-- Each check locks the organization row so concurrent inserts cannot overshoot.

create function app_private.lock_plan(p_org uuid) returns public.plans
language plpgsql security definer set search_path = '' as $$
declare v_plan public.plans;
begin
  perform 1 from public.organizations where id = p_org for update;
  select p.* into v_plan from public.plans p
    join public.organizations o on o.plan_code = p.code where o.id = p_org;
  return v_plan;
end $$;

create function app_private.limit_restaurants() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_plan public.plans := app_private.lock_plan(new.organization_id);
begin
  if (select count(*) from public.restaurants where organization_id = new.organization_id)
     >= v_plan.max_restaurants then
    perform app_private.fail('plan_limit_restaurants');
  end if;
  return new;
end $$;
create trigger limit_restaurants before insert on public.restaurants
  for each row execute function app_private.limit_restaurants();

create function app_private.limit_dishes() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_plan public.plans := app_private.lock_plan(
  (select organization_id from public.restaurants where id = new.restaurant_id));
begin
  if (select count(*) from public.dishes where restaurant_id = new.restaurant_id)
     >= v_plan.max_dishes then
    perform app_private.fail('plan_limit_dishes');
  end if;
  return new;
end $$;
create trigger limit_dishes before insert on public.dishes
  for each row execute function app_private.limit_dishes();

create function app_private.limit_members() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_plan public.plans := app_private.lock_plan(new.organization_id);
begin
  if (select count(*) from public.memberships where organization_id = new.organization_id)
     >= v_plan.max_members then
    perform app_private.fail('plan_limit_members');
  end if;
  return new;
end $$;
create trigger limit_members before insert on public.memberships
  for each row execute function app_private.limit_members();

-- An organization must always keep an owner. Skipped when the organization
-- itself is being deleted.
create function app_private.keep_owner() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if old.role = 'owner' and (tg_op = 'DELETE' or new.role <> 'owner') then
    perform 1 from public.organizations where id = old.organization_id for update;
    if found and not exists (
      select 1 from public.memberships
      where organization_id = old.organization_id and role = 'owner' and user_id <> old.user_id) then
      perform app_private.fail('last_owner');
    end if;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
create trigger keep_owner before update or delete on public.memberships
  for each row execute function app_private.keep_owner();

-- Organizations and teams ---------------------------------------------------

create function app_private.create_organization(p_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := app_private.require_account();
  v_org uuid;
begin
  if (select count(*) from public.memberships where user_id = v_user and role = 'owner') >= 5 then
    perform app_private.fail('too_many_organizations');
  end if;
  insert into public.organizations (name) values (btrim(p_name)) returning id into v_org;
  insert into public.memberships (organization_id, user_id, role) values (v_org, v_user, 'owner');
  return v_org;
end $$;

create function app_private.my_verified_email() returns text
language sql stable security definer set search_path = '' as $$
  select lower(email) from auth.users
  where id = (select auth.uid()) and email_confirmed_at is not null;
$$;

create function app_private.my_invitations()
returns table (id uuid, organization_name text, role public.member_role)
language sql stable security definer set search_path = '' as $$
  select i.id, o.name, i.role from public.invitations i
  join public.organizations o on o.id = i.organization_id
  where i.email = app_private.my_verified_email() order by i.created_at;
$$;

create function app_private.answer_invitation(p_id uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := app_private.require_account();
  v_inv public.invitations;
begin
  delete from public.invitations where id = p_id and email = app_private.my_verified_email()
    returning * into v_inv;
  if v_inv.id is null then perform app_private.fail('invitation_not_found'); end if;
  if p_accept then
    insert into public.memberships (organization_id, user_id, role)
    values (v_inv.organization_id, v_user, v_inv.role) on conflict do nothing;
  end if;
end $$;

create function app_private.list_members(p_org uuid)
returns table (user_id uuid, display_name text, email text, role public.member_role)
language sql stable security definer set search_path = '' as $$
  select m.user_id, p.display_name, u.email::text, m.role
  from public.memberships m
  join auth.users u on u.id = m.user_id
  join public.profiles p on p.id = m.user_id
  where m.organization_id = p_org
    and p_org in (select app_private.my_organization_ids('manager'))
  order by m.role desc, m.created_at;
$$;

-- Ordering ------------------------------------------------------------------

create function app_private.resolve_table(p_token uuid)
returns table (table_id uuid, table_label text, restaurant_id uuid, restaurant_slug text)
language sql stable security definer set search_path = '' as $$
  select t.id, t.label, r.id, r.slug from public.dining_tables t
  join public.restaurants r on r.id = t.restaurant_id
  where t.qr_token = p_token and t.is_active
    and r.id in (select app_private.public_restaurant_ids());
$$;

create function app_private.points_balance(p_restaurant uuid, p_user uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(points), 0)::bigint from public.loyalty_transactions
  where restaurant_id = p_restaurant and user_id = p_user;
$$;

-- Prices the cart from the database (never from the client) and creates the
-- order. p_items: [{dish_id, quantity, option_ids: [], note}]
create function app_private.place_order(
  p_table_token uuid, p_items jsonb, p_payment_method public.payment_method,
  p_tip_minor bigint, p_redeem_points bigint, p_note text, p_client_ref uuid
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := app_private.require_user();
  v_table record;
  v_rest public.restaurants;
  v_order uuid;
  v_dish public.dishes;
  v_item jsonb;
  v_group jsonb;
  v_ids text[];
  v_options jsonb;
  v_unit bigint;
  v_qty int;
  v_picked int;
  v_matched int;
  v_subtotal bigint := 0;
  v_discount bigint := 0;
  v_taxable bigint;
  v_tax bigint;
  v_total bigint;
  v_number int;
  v_lines jsonb := '[]'::jsonb;
begin
  -- Serialises one diner's orders per restaurant: makes retries idempotent and
  -- stops the same points being spent twice.
  select * into v_table from app_private.resolve_table(p_table_token);
  if v_table.table_id is null then perform app_private.fail('table_not_found'); end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text || v_table.restaurant_id::text, 0));

  select id into v_order from public.orders where user_id = v_user and client_ref = p_client_ref;
  if v_order is not null then return v_order; end if;

  select * into v_rest from public.restaurants where id = v_table.restaurant_id;
  if not v_rest.accepts_orders then perform app_private.fail('orders_paused'); end if;
  if (select count(*) from public.orders
      where user_id = v_user and restaurant_id = v_rest.id and status = 'pending') >= 5 then
    perform app_private.fail('too_many_open_orders');
  end if;
  if jsonb_typeof(p_items) is distinct from 'array'
     or jsonb_array_length(p_items) not between 1 and 50 then
    perform app_private.fail('invalid_cart');
  end if;

  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := (v_item ->> 'quantity')::int;
    if v_qty is null or v_qty not between 1 and 50 then perform app_private.fail('invalid_cart'); end if;

    select d.* into v_dish from public.dishes d
      join public.categories c on c.id = d.category_id
      where d.id = (v_item ->> 'dish_id')::uuid and d.restaurant_id = v_rest.id
        and d.is_available and c.is_active;
    if v_dish.id is null then perform app_private.fail('dish_unavailable'); end if;

    select coalesce(array_agg(distinct x), '{}') into v_ids
      from jsonb_array_elements_text(coalesce(v_item -> 'option_ids', '[]'::jsonb)) x;
    v_unit := v_dish.price_minor;
    v_options := '[]'::jsonb;
    v_matched := 0;
    for v_group in select * from jsonb_array_elements(v_dish.option_groups) loop
      select count(*), v_unit + coalesce(sum((o ->> 'price_minor')::bigint), 0),
             v_options || coalesce(jsonb_agg(jsonb_build_object(
               'name', o ->> 'name', 'price_minor', (o ->> 'price_minor')::bigint)), '[]'::jsonb)
        into v_picked, v_unit, v_options
        from jsonb_array_elements(v_group -> 'options') o where o ->> 'id' = any (v_ids);
      if v_picked not between (v_group ->> 'min')::int and (v_group ->> 'max')::int then
        perform app_private.fail('invalid_options');
      end if;
      v_matched := v_matched + v_picked;
    end loop;
    if v_matched <> cardinality(v_ids) then perform app_private.fail('invalid_options'); end if;

    v_subtotal := v_subtotal + v_unit * v_qty;
    v_lines := v_lines || jsonb_build_object(
      'dish_id', v_dish.id, 'name', v_dish.name, 'options', v_options, 'unit', v_unit,
      'quantity', v_qty, 'note', left(coalesce(v_item ->> 'note', ''), 200));
  end loop;

  if coalesce(p_redeem_points, 0) < 0 or coalesce(p_tip_minor, 0) < 0
     or coalesce(p_tip_minor, 0) > greatest(v_subtotal, 1) * 10 then
    perform app_private.fail('invalid_cart');
  end if;
  if coalesce(p_redeem_points, 0) > 0 then
    if p_redeem_points > app_private.points_balance(v_rest.id, v_user) then
      perform app_private.fail('insufficient_points');
    end if;
    v_discount := least(p_redeem_points, v_subtotal);
  end if;

  v_taxable := v_subtotal - v_discount;
  if v_rest.prices_include_tax then
    v_tax := round(v_taxable * v_rest.tax_rate_bp / (10000.0 + v_rest.tax_rate_bp));
    v_total := v_taxable + coalesce(p_tip_minor, 0);
  else
    v_tax := round(v_taxable * v_rest.tax_rate_bp / 10000.0);
    v_total := v_taxable + v_tax + coalesce(p_tip_minor, 0);
  end if;

  insert into app_private.order_counters as c (restaurant_id, last_number) values (v_rest.id, 1)
    on conflict (restaurant_id) do update set last_number = c.last_number + 1
    returning last_number into v_number;

  insert into public.orders (restaurant_id, user_id, table_id, table_label, number, payment_method,
    currency, subtotal_minor, discount_minor, tax_minor, tip_minor, total_minor, note, client_ref)
  values (v_rest.id, v_user, v_table.table_id, v_table.table_label, v_number, p_payment_method,
    v_rest.currency, v_subtotal, v_discount, v_tax, coalesce(p_tip_minor, 0), v_total,
    left(coalesce(p_note, ''), 500), p_client_ref)
  returning id into v_order;

  insert into public.order_items (order_id, restaurant_id, dish_id, name, options, unit_price_minor, quantity, note)
  select v_order, v_rest.id, (l ->> 'dish_id')::uuid, l ->> 'name', l -> 'options',
         (l ->> 'unit')::bigint, (l ->> 'quantity')::int, l ->> 'note'
  from jsonb_array_elements(v_lines) l;

  if v_discount > 0 then
    insert into public.loyalty_transactions (restaurant_id, user_id, order_id, points, reason)
    values (v_rest.id, v_user, v_order, -v_discount, 'redeemed');
  end if;
  return v_order;
end $$;

create function app_private.can_transition(a public.order_status, b public.order_status)
returns boolean language sql immutable set search_path = '' as $$
  select case a
    when 'pending'   then b in ('confirmed', 'cancelled')
    when 'confirmed' then b in ('preparing', 'cancelled')
    when 'preparing' then b in ('ready', 'cancelled')
    when 'ready'     then b in ('served', 'cancelled')
    when 'served'    then b = 'refunded'
    else false end;
$$;

create function app_private.log_order_event() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  -- Team members are diners too: placing or withdrawing their own order is
  -- personal and must not leave their name behind. Once money has changed
  -- hands, cancelling is a refund and is always attributed.
  v_as_diner boolean := tg_op = 'INSERT'
    or (new.user_id = auth.uid() and old.status = 'pending' and new.status = 'cancelled'
        and old.payment_status = 'pending');
begin
  if tg_op = 'INSERT' or (new.status, new.payment_status) is distinct from (old.status, old.payment_status) then
    insert into public.order_events
      (order_id, restaurant_id, actor_id, actor_label, status, payment_status, payment_method)
    values (new.id, new.restaurant_id, auth.uid(), coalesce((
        -- Verified facts only; a display name could imitate someone else.
        select u.email || ' (' || m.role || ')'
        from public.restaurants r
        join public.memberships m on m.organization_id = r.organization_id and m.user_id = auth.uid()
        join auth.users u on u.id = m.user_id
        where r.id = new.restaurant_id and v_as_diner is not true), ''),
      new.status, new.payment_status, new.payment_method);
  end if;
  return null;
end $$;
create trigger log_order_event after insert or update on public.orders
  for each row execute function app_private.log_order_event();

-- Credits points once an order is both served and paid for. Team members are
-- excluded: they could otherwise serve and settle their own orders for points.
create function app_private.award_points(p_order uuid) returns void
language sql security definer set search_path = '' as $$
  insert into public.loyalty_transactions (restaurant_id, user_id, order_id, points, reason)
  select o.restaurant_id, o.user_id, o.id,
         (o.subtotal_minor - o.discount_minor) * r.loyalty_earn_bp / 10000, 'earned'
  from public.orders o join public.restaurants r on r.id = o.restaurant_id
  where o.id = p_order and o.status = 'served' and o.payment_status = 'completed'
    and o.user_id is not null
    and (o.subtotal_minor - o.discount_minor) * r.loyalty_earn_bp / 10000 > 0
    and not exists (select 1 from public.memberships m
                    where m.organization_id = r.organization_id and m.user_id = o.user_id)
  on conflict (order_id, reason) do nothing;
$$;

create function app_private.set_order_status(p_order uuid, p_status public.order_status)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := app_private.require_user();
  v_order public.orders;
  v_is_staff boolean;
begin
  select * into v_order from public.orders where id = p_order for update;
  v_is_staff := coalesce(v_order.restaurant_id in (select app_private.my_restaurant_ids('staff')), false);
  if v_order.id is null or not (v_is_staff or v_order.user_id is not distinct from v_user) then
    perform app_private.fail('order_not_found');
  end if;
  if v_order.status = p_status then return; end if;
  if not app_private.can_transition(v_order.status, p_status) then
    perform app_private.fail('invalid_transition');
  end if;
  -- Diners may only withdraw an order the kitchen has not accepted yet.
  if not v_is_staff and not (v_order.status = 'pending' and p_status = 'cancelled') then
    perform app_private.fail('forbidden');
  end if;
  -- Anything that gives money back needs a manager, whatever it is called.
  if p_status = 'refunded'
     or (p_status = 'cancelled' and v_order.payment_status = 'completed') then
    perform app_private.require_restaurant(v_order.restaurant_id, 'manager');
  end if;

  update public.orders set status = p_status, updated_at = now(),
    payment_status = case when p_status in ('cancelled', 'refunded') and payment_status = 'completed'
                          then 'refunded' else payment_status end
  where id = p_order;

  if v_order.user_id is null then return; end if;

  if p_status = 'served' then
    perform app_private.award_points(p_order);
  elsif p_status in ('cancelled', 'refunded') then
    insert into public.loyalty_transactions (restaurant_id, user_id, order_id, points, reason)
    select restaurant_id, user_id, order_id, -points,
           case reason when 'redeemed' then 'restored' else 'reversed' end
    from public.loyalty_transactions where order_id = p_order and reason in ('redeemed', 'earned');
  end if;

  if v_is_staff then
    insert into public.notifications (user_id, restaurant_id, order_id, type, title)
    values (v_order.user_id, v_order.restaurant_id, p_order, 'order_update',
            '#' || v_order.number || ' ' || p_status);
  end if;
end $$;

create function app_private.record_payment(p_order uuid, p_method public.payment_method)
returns void language plpgsql security definer set search_path = '' as $$
declare v_order public.orders;
begin
  select * into v_order from public.orders where id = p_order for update;
  perform app_private.require_restaurant(v_order.restaurant_id, 'staff');
  if v_order.payment_status <> 'pending' or v_order.status in ('cancelled', 'refunded') then
    perform app_private.fail('payment_not_allowed');
  end if;
  update public.orders set payment_status = 'completed', payment_method = p_method, updated_at = now()
  where id = p_order;
  perform app_private.award_points(p_order);
end $$;

-- Lets floor staff mark dishes sold out without menu-editing rights.
create function app_private.set_dish_availability(p_dish uuid, p_available boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform app_private.require_restaurant(
    (select restaurant_id from public.dishes where id = p_dish), 'staff');
  update public.dishes set is_available = p_available where id = p_dish;
end $$;

-- Reviews -------------------------------------------------------------------

create function app_private.submit_review(p_order uuid, p_dish uuid, p_rating int, p_comment text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := app_private.require_user();
  v_restaurant uuid;
begin
  select o.restaurant_id into v_restaurant from public.orders o
    join public.order_items i on i.order_id = o.id and i.dish_id = p_dish
    where o.id = p_order and o.user_id = v_user and o.status = 'served' limit 1;
  -- A restaurant's own team may not rate its dishes.
  if v_restaurant is null or v_restaurant in (select app_private.my_restaurant_ids('staff')) then
    perform app_private.fail('review_not_allowed');
  end if;
  insert into public.reviews (restaurant_id, dish_id, order_id, user_id, author_name, rating, comment)
  values (v_restaurant, p_dish, p_order, v_user,
    coalesce((select nullif(btrim(display_name), '') from public.profiles where id = v_user), 'Guest'),
    p_rating, btrim(coalesce(p_comment, '')));
exception when unique_violation then
  perform app_private.fail('already_reviewed');
end $$;

create function app_private.sync_rating() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    update public.dishes set rating_sum = rating_sum + new.rating, rating_count = rating_count + 1
    where id = new.dish_id;
  else
    update public.dishes set rating_sum = rating_sum - old.rating, rating_count = rating_count - 1
    where id = old.dish_id;
  end if;
  return null;
end $$;
create trigger sync_rating after insert or delete on public.reviews
  for each row execute function app_private.sync_rating();

-- Promotions and analytics (paid plans) -------------------------------------

create function app_private.require_feature(p_restaurant uuid, p_feature text) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (
    select 1 from public.restaurants r
    join public.organizations o on o.id = r.organization_id
    join public.plans p on p.code = o.plan_code
    where r.id = p_restaurant and not o.is_suspended
      and case p_feature when 'analytics' then p.has_analytics
                         when 'promotions' then p.has_promotions else false end) then
    perform app_private.fail('plan_feature_' || p_feature);
  end if;
end $$;

-- Reaches past diners who opted in, at most once a day per restaurant.
create function app_private.send_promotion(p_restaurant uuid, p_title text, p_message text)
returns int language plpgsql security definer set search_path = '' as $$
declare v_sent int;
begin
  perform app_private.require_restaurant(p_restaurant, 'manager');
  perform app_private.require_feature(p_restaurant, 'promotions');
  if coalesce(btrim(p_title), '') = '' then perform app_private.fail('invalid_promotion'); end if;
  perform pg_advisory_xact_lock(hashtextextended('promotion' || p_restaurant::text, 0));
  if exists (select 1 from public.notifications where restaurant_id = p_restaurant
             and type = 'promotion' and created_at > now() - interval '1 day') then
    perform app_private.fail('promotion_rate_limited');
  end if;
  insert into public.notifications (user_id, restaurant_id, type, title, message)
  select distinct o.user_id, p_restaurant, 'promotion'::public.notification_type, btrim(p_title), coalesce(p_message, '')
  from public.orders o join public.profiles p on p.id = o.user_id
  where o.restaurant_id = p_restaurant and p.marketing_opt_in;
  get diagnostics v_sent = row_count;
  return v_sent;
end $$;

create function app_private.restaurant_analytics(p_restaurant uuid, p_days int)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_tz text;
  v_first date;
  v_last date;
  v_result jsonb;
begin
  perform app_private.require_restaurant(p_restaurant, 'manager');
  perform app_private.require_feature(p_restaurant, 'analytics');
  if p_days is null or p_days not between 1 and 366 then perform app_private.fail('invalid_range'); end if;
  select timezone into v_tz from public.restaurants where id = p_restaurant;
  v_last := (now() at time zone v_tz)::date;
  v_first := v_last - (p_days - 1);

  with sales as materialized (
    select o.id, o.total_minor, o.user_id, (o.created_at at time zone v_tz) as local_at
    from public.orders o
    where o.restaurant_id = p_restaurant and o.status not in ('cancelled', 'refunded')
      and o.created_at >= (v_first::timestamp at time zone v_tz)
  )
  select jsonb_build_object(
    'revenue_minor', (select coalesce(sum(total_minor), 0) from sales),
    'order_count', (select count(*) from sales),
    'diner_count', (select count(distinct user_id) from sales),
    'by_day', (select jsonb_agg(jsonb_build_object('day', d::date,
                 'revenue_minor', coalesce(s.revenue, 0), 'order_count', coalesce(s.n, 0)) order by d)
               from generate_series(v_first::timestamp, v_last::timestamp, interval '1 day') d
               left join (select local_at::date as day, sum(total_minor) revenue, count(*) n
                          from sales group by 1) s on s.day = d::date),
    'top_dishes', (select coalesce(jsonb_agg(t order by t.quantity desc, t.name), '[]'::jsonb) from (
                 select i.name, sum(i.quantity)::int as quantity,
                        sum(i.unit_price_minor * i.quantity)::bigint as revenue_minor
                 from public.order_items i join sales on sales.id = i.order_id
                 group by i.name order by 2 desc, 1 limit 10) t)
  ) into v_result;
  return v_result;
end $$;

-- Data API surface ----------------------------------------------------------

create function public.create_organization(name text) returns uuid
language sql set search_path = '' as $$ select app_private.create_organization(name) $$;
create function public.my_invitations() returns table (id uuid, organization_name text, role public.member_role)
language sql stable set search_path = '' as $$ select * from app_private.my_invitations() $$;
create function public.answer_invitation(invitation_id uuid, accept boolean) returns void
language sql set search_path = '' as $$ select app_private.answer_invitation(invitation_id, accept) $$;
create function public.list_members(organization_id uuid)
returns table (user_id uuid, display_name text, email text, role public.member_role)
language sql stable set search_path = '' as $$ select * from app_private.list_members(organization_id) $$;
create function public.delete_my_account() returns void
language sql set search_path = '' as $$ select app_private.delete_my_account() $$;
create function public.resolve_table(token uuid)
returns table (table_id uuid, table_label text, restaurant_id uuid, restaurant_slug text)
language sql stable set search_path = '' as $$ select * from app_private.resolve_table(token) $$;
create function public.place_order(
  table_token uuid, items jsonb, payment_method public.payment_method, tip_minor bigint,
  redeem_points bigint, note text, client_ref uuid) returns uuid
language sql set search_path = '' as $$
  select app_private.place_order(table_token, items, payment_method, tip_minor, redeem_points, note, client_ref) $$;
create function public.set_order_status(order_id uuid, status public.order_status) returns void
language sql set search_path = '' as $$ select app_private.set_order_status(order_id, status) $$;
create function public.record_payment(order_id uuid, method public.payment_method) returns void
language sql set search_path = '' as $$ select app_private.record_payment(order_id, method) $$;
create function public.set_dish_availability(dish_id uuid, available boolean) returns void
language sql set search_path = '' as $$ select app_private.set_dish_availability(dish_id, available) $$;
create function public.submit_review(order_id uuid, dish_id uuid, rating int, comment text) returns void
language sql set search_path = '' as $$ select app_private.submit_review(order_id, dish_id, rating, comment) $$;
create function public.send_promotion(restaurant_id uuid, title text, message text) returns int
language sql set search_path = '' as $$ select app_private.send_promotion(restaurant_id, title, message) $$;
create function public.restaurant_analytics(restaurant_id uuid, days int) returns jsonb
language sql stable set search_path = '' as $$ select app_private.restaurant_analytics(restaurant_id, days) $$;
create function public.my_points() returns table (restaurant_id uuid, points bigint)
language sql stable set search_path = '' as $$
  select t.restaurant_id, sum(t.points)::bigint from public.loyalty_transactions t
  where t.user_id = (select auth.uid()) group by 1 $$;

-- Postgres grants EXECUTE to PUBLIC by default; take it back everywhere, then
-- open only the entry points (and the implementations they delegate to).
revoke execute on all functions in schema public from public, anon, authenticated;
revoke execute on all functions in schema app_private from public;
grant execute on function public.resolve_table(uuid), app_private.resolve_table(uuid) to anon;
grant execute on all functions in schema public to authenticated, service_role;
grant execute on function
  app_private.create_organization(text), app_private.my_invitations(),
  app_private.answer_invitation(uuid, boolean), app_private.list_members(uuid),
  app_private.delete_my_account(), app_private.resolve_table(uuid),
  app_private.place_order(uuid, jsonb, public.payment_method, bigint, bigint, text, uuid),
  app_private.set_order_status(uuid, public.order_status),
  app_private.record_payment(uuid, public.payment_method),
  app_private.set_dish_availability(uuid, boolean),
  app_private.submit_review(uuid, uuid, int, text),
  app_private.send_promotion(uuid, text, text),
  app_private.restaurant_analytics(uuid, int),
  -- Called from SECURITY INVOKER triggers.
  app_private.fail(text)
  to authenticated;
