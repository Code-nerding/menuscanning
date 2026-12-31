-- Plans, teams, promotions, analytics and account deletion.
select test.login(test.id('other'));
select public.create_organization('Fresh Org') as org \gset
insert into public.restaurants (organization_id, name, slug) values (:'org', 'First', 'first');
select test.fails('free plan: one restaurant', format('insert into public.restaurants (organization_id, name, slug) values (%L, ''Second'', ''second'')', :'org'), 'plan_limit_restaurants');
select test.fails('timezone validated', 'update public.restaurants set timezone = ''Mars/Base''', 'invalid_timezone');
select test.fails('last owner cannot leave', format('delete from public.memberships where organization_id = %L', :'org'), 'last_owner');
select test.fails('last owner cannot delete account', 'select public.delete_my_account()', 'last_owner');

select test.login(test.id('owner_a'));
insert into public.dishes (restaurant_id, category_id, name, price_minor)
  select test.id('rest_a'), test.id('cat_a'), 'D' || n, 100 from generate_series(1, 39) n;
select test.fails('free plan: 40 dishes', format('insert into public.dishes (restaurant_id, category_id, name, price_minor) values (%L, %L, ''x'', 1)', test.id('rest_a'), test.id('cat_a')), 'plan_limit_dishes');
select test.fails('malformed options rejected', format('update public.dishes set option_groups = ''[{"id":"g"}]'' where id = %L', test.id('dish_a')), 'invalid_options');
insert into public.invitations (organization_id, email, role) values (test.id('org_a'), 'other@example.test', 'staff');
select test.fails('analytics needs a paid plan', format('select public.restaurant_analytics(%L, 7)', test.id('rest_a')), 'plan_feature_analytics');

select test.login(test.id('other'));
select id as inv from public.my_invitations() \gset
select test.fails('free plan: 3 members', format('select public.answer_invitation(%L, true)', :'inv'), 'plan_limit_members');
select test.login(test.id('owner_b'));
select test.fails('invitations are personal', format('select public.answer_invitation(%L, true)', :'inv'), 'invitation_not_found');

reset role;
update public.organizations set plan_code = 'growth' where id = test.id('org_a');
select test.login(test.id('other'));
select public.answer_invitation(:'inv', true);
select test.eq('invitee joins', (select count(*) from public.memberships where organization_id = test.id('org_a'))::int, 1);
update public.profiles set marketing_opt_in = true;
select public.place_order(test.id('table_a'), format('[{"dish_id":"%s","quantity":2,"option_ids":["s"]}]', test.id('dish_a'))::jsonb, 'cash', 0, 0, '', gen_random_uuid());

select test.login(test.id('owner_a'));
select test.eq('owner lists members', (select count(*) from public.list_members(test.id('org_a')))::int, 4);
select public.restaurant_analytics(test.id('rest_a'), 7) as stats \gset
select test.eq('analytics revenue', (:'stats'::jsonb ->> 'revenue_minor')::int, 2000);
select test.eq('analytics fills empty days', jsonb_array_length(:'stats'::jsonb -> 'by_day'), 7);
select test.eq('analytics top dish', :'stats'::jsonb -> 'top_dishes' -> 0 ->> 'name', 'Dish a');
select test.eq('promotion reaches opted-in diners', public.send_promotion(test.id('rest_a'), 'Happy hour', ''), 1);
select test.fails('one promotion a day', format('select public.send_promotion(%L, ''Again'', '''')', test.id('rest_a')), 'promotion_rate_limited');

select test.login(test.id('staff'));
select public.delete_my_account();
reset role;
select test.eq('account is gone', (select count(*) from auth.users where id = test.id('staff'))::int, 0);
delete from public.organizations where id = test.id('org_a');
select test.eq('deleting an org removes its data', (select count(*) from public.orders)::int, 0);
