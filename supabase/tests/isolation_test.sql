-- One tenant must never read or change another's data.
select test.login(test.id('owner_b'));
select test.eq('B sees only its org', (select count(*) from public.organizations)::int, 1);
select test.eq('B cannot see A tables', (select count(*) from public.dining_tables where restaurant_id = test.id('rest_a'))::int, 0);
select test.eq('B cannot see A members', (select count(*) from public.memberships where organization_id = test.id('org_a'))::int, 0);
select test.eq('B list_members on A is empty', (select count(*) from public.list_members(test.id('org_a')))::int, 0);
select test.eq('B cannot edit A dish', test.affected(format('update public.dishes set price_minor = 1 where id = %L', test.id('dish_a'))), 0);
select test.eq('B cannot delete A category', test.affected(format('delete from public.categories where id = %L', test.id('cat_a'))), 0);
select test.eq('B cannot edit A restaurant', test.affected(format('update public.restaurants set name = ''Hacked'' where id = %L', test.id('rest_a'))), 0);
select test.fails('B cannot add dish to A', format('insert into public.dishes (restaurant_id, category_id, name, price_minor) values (%L, %L, ''x'', 1)', test.id('rest_a'), test.id('cat_a')), 'row-level security');
select test.fails('B cannot file dish under A category', format('insert into public.dishes (restaurant_id, category_id, name, price_minor) values (%L, %L, ''x'', 1)', test.id('rest_b'), test.id('cat_a')), 'foreign key');
select test.fails('B cannot upload into A folder', format('insert into storage.objects (bucket_id, name) values (''menu-media'', %L)', test.id('rest_a') || '/x.png'), 'row-level security');
select test.eq('B uploads into own folder', test.affected(format('insert into storage.objects (bucket_id, name) values (''menu-media'', %L)', test.id('rest_b') || '/x.png')), 1);
select test.fails('B cannot read A analytics', format('select public.restaurant_analytics(%L, 7)', test.id('rest_a')), 'forbidden');
select test.fails('B cannot toggle A dish', format('select public.set_dish_availability(%L, false)', test.id('dish_a')), 'forbidden');
select test.fails('no self-upgrade', format('update public.organizations set plan_code = ''scale'' where id = %L', test.id('org_b')), 'permission denied');
select test.fails('no rating tampering', format('update public.dishes set rating_sum = 5 where id = %L', test.id('dish_b')), 'permission denied');
select test.fails('no moving restaurants', format('update public.restaurants set organization_id = %L where id = %L', test.id('org_a'), test.id('rest_b')), 'permission denied');
select test.fails('no direct order inserts', 'insert into public.orders default values', 'permission denied');
select test.fails('no direct membership inserts', format('insert into public.memberships values (%L, %L, ''owner'')', test.id('org_a'), test.id('owner_b')), 'permission denied');
select test.fails('private helpers are closed', format('select app_private.points_balance(%L, %L)', test.id('rest_a'), test.id('diner')), 'permission denied');

-- Roles inside one organization.
select test.login(test.id('staff'));
select test.eq('staff cannot edit menu', test.affected(format('update public.dishes set price_minor = 1 where id = %L', test.id('dish_a'))), 0);
select test.eq('staff cannot promote self', test.affected(format('update public.memberships set role = ''owner'' where user_id = %L', test.id('staff'))), 0);
select public.set_dish_availability(test.id('dish_a'), false);
select test.eq('staff can 86 a dish', (select is_available from public.dishes where id = test.id('dish_a')), false);
select test.login(test.id('manager'));
select test.eq('manager edits menu', test.affected(format('update public.dishes set is_available = true where id = %L', test.id('dish_a'))), 1);
select test.eq('manager cannot promote self', test.affected(format('update public.memberships set role = ''owner'' where user_id = %L', test.id('manager'))), 0);
select test.fails('manager cannot invite', format('insert into public.invitations (organization_id, email, role) values (%L, ''x@example.test'', ''staff'')', test.id('org_a')), 'row-level security');

-- Signed-out visitors.
select test.login(null);
select test.eq('visitor reads menus', (select count(*) from public.dishes)::int, 2);
select test.fails('visitor cannot list tables', 'select * from public.dining_tables', 'permission denied');
select test.fails('visitor cannot read orders', 'select * from public.orders', 'permission denied');
select test.fails('review authors are private', 'select user_id from public.reviews', 'permission denied');
select test.fails('visitor cannot order', format('select public.place_order(%L, ''[]'', ''cash'', 0, 0, '''', gen_random_uuid())', test.id('table_a')), 'permission denied');
select test.eq('visitor resolves a QR code', (select restaurant_slug from public.resolve_table(test.id('table_a'))), 'rest-a');
reset role;
update public.organizations set is_suspended = true where id = test.id('org_b');
select test.login(null);
select test.eq('suspended tenant is hidden', (select count(*) from public.restaurants)::int, 1);
select test.eq('suspended QR is dead', (select count(*) from public.resolve_table(test.id('table_b')))::int, 0);
