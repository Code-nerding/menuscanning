-- Assertion helpers shared by the test files.
create schema test;
grant usage on schema test to public;

create function test.new_user(p_email text) returns uuid language sql security definer as
  $$ insert into auth.users (email, email_confirmed_at) values (p_email, now()) returning id $$;
-- Impersonate a user (null = signed-out visitor), as the Data API would.
create function test.login(p_user uuid, p_anonymous boolean default false) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', case when p_user is null then ''
    else jsonb_build_object('sub', p_user, 'is_anonymous', p_anonymous)::text end, false);
  perform set_config('role', case when p_user is null then 'anon' else 'authenticated' end, false);
end $$;
create function test.eq(p_label text, p_actual anyelement, p_expected anyelement) returns void
language plpgsql as $$
begin
  if p_actual is distinct from p_expected then
    raise exception 'FAILED: % (got %, expected %)', p_label, p_actual, p_expected;
  end if;
  raise notice 'ok: %', p_label;
end $$;
-- Runs a statement that must fail with a message containing p_message.
create function test.fails(p_label text, p_sql text, p_message text) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlerrm not like '%' || p_message || '%' then
      raise exception 'FAILED: % (error was "%", expected "%")', p_label, sqlerrm, p_message;
    end if;
    raise notice 'ok: %', p_label;
    return;
  end;
  raise exception 'FAILED: % (statement succeeded)', p_label;
end $$;
create function test.affected(p_sql text) returns int language plpgsql as $$
declare n int; begin execute p_sql; get diagnostics n = row_count; return n; end $$;

-- Two tenants, A and B, each with an owner, a restaurant, a table and a dish.
create table test.ids (key text primary key, id uuid not null);
grant select on test.ids to public;
create function test.id(p_key text) returns uuid language sql stable as
  $$ select id from test.ids where key = p_key $$;
do $$
declare t text; v_org uuid; v_rest uuid; v_cat uuid;
begin
  foreach t in array array['a', 'b'] loop
    insert into test.ids values ('owner_' || t, test.new_user('owner_' || t || '@example.test'));
    insert into public.organizations (name) values ('Org ' || t) returning id into v_org;
    insert into public.memberships values (v_org, test.id('owner_' || t), 'owner');
    insert into public.restaurants (organization_id, name, slug, currency, tax_rate_bp, loyalty_earn_bp)
      values (v_org, 'Rest ' || t, 'rest-' || t, 'USD', 1800, 1000) returning id into v_rest;
    insert into public.categories (restaurant_id, name) values (v_rest, 'Mains') returning id into v_cat;
    insert into test.ids values ('org_' || t, v_org), ('rest_' || t, v_rest), ('cat_' || t, v_cat),
      ('dish_' || t, gen_random_uuid()), ('table_' || t, gen_random_uuid());
    insert into public.dining_tables (id, restaurant_id, label, qr_token)
      values (test.id('table_' || t), v_rest, 'T1', test.id('table_' || t));
    insert into public.dishes (id, restaurant_id, category_id, name, price_minor, option_groups)
      values (test.id('dish_' || t), v_rest, v_cat, 'Dish ' || t, 1000,
        '[{"id":"size","name":"Size","min":1,"max":1,"options":[
            {"id":"s","name":"Small","price_minor":0},{"id":"l","name":"Large","price_minor":250}]},
          {"id":"extra","name":"Extras","min":0,"max":2,"options":[
            {"id":"egg","name":"Egg","price_minor":100}]}]');
  end loop;
  insert into test.ids values ('diner', test.new_user(null)), ('other', test.new_user('other@example.test')),
    ('staff', test.new_user('staff@example.test')), ('manager', test.new_user('manager@example.test'));
  insert into public.memberships values (test.id('org_a'), test.id('staff'), 'staff'),
    (test.id('org_a'), test.id('manager'), 'manager');
end $$;
