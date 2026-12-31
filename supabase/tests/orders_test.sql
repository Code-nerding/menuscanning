-- Pricing, order lifecycle, loyalty and reviews.
create function test.order(p_items text, p_redeem bigint default 0, p_ref uuid default gen_random_uuid(), p_tip bigint default 0)
returns uuid language sql as
$$ select public.place_order(test.id('table_a'), p_items::jsonb, 'cash', p_tip, p_redeem, '', p_ref) $$;
create function test.item(p_options text, p_dish text default 'dish_a', p_qty int default 1) returns text language sql as
$$ select format('[{"dish_id":"%s","quantity":%s,"option_ids":%s}]', test.id(p_dish), p_qty, p_options) $$;
create function test.points() returns int language sql as
$$ select coalesce((select points from public.my_points() where restaurant_id = test.id('rest_a')), 0)::int $$;

select test.login(test.id('diner'), true);
select test.order(test.item('["l","egg"]', p_qty => 2), p_ref => '00000000-0000-0000-0000-000000000001', p_tip => 300) as o1 \gset
select test.order(test.item('["l","egg"]', p_qty => 2), p_ref => '00000000-0000-0000-0000-000000000001') as o1_retry \gset
select test.eq('retry returns the same order', :'o1_retry'::uuid, :'o1'::uuid);
select test.eq('server prices options', (select subtotal_minor from public.orders where id = :'o1'), 2700::bigint);
select test.eq('included tax is extracted', (select tax_minor from public.orders where id = :'o1'), 412::bigint);
select test.eq('total = subtotal + tip', (select total_minor from public.orders where id = :'o1'), 3000::bigint);
select test.eq('options snapshot', (select options -> 1 ->> 'name' from public.order_items where order_id = :'o1'), 'Egg');
select test.fails('required option enforced', format('select test.order(%L)', test.item('[]')), 'invalid_options');
select test.fails('max selections enforced', format('select test.order(%L)', test.item('["s","l"]')), 'invalid_options');
select test.fails('unknown option rejected', format('select test.order(%L)', test.item('["s","free"]')), 'invalid_options');
select test.fails('cross-tenant dish rejected', format('select test.order(%L)', test.item('["s"]', 'dish_b')), 'dish_unavailable');
select test.fails('negative quantity rejected', format('select test.order(%L)', test.item('["s"]', p_qty => -1)), 'invalid_cart');
select test.fails('empty cart rejected', 'select test.order(''[]'')', 'invalid_cart');
select test.fails('negative tip rejected', format('select test.order(%L, p_tip => -5)', test.item('["s"]')), 'invalid_cart');
select test.fails('cannot spend missing points', format('select test.order(%L, 10)', test.item('["s"]')), 'insufficient_points');
select test.fails('diner cannot advance order', format('select public.set_order_status(%L, ''confirmed'')', :'o1'), 'forbidden');
select test.fails('diner cannot mark paid', format('select public.record_payment(%L, ''cash'')', :'o1'), 'forbidden');
select test.fails('anonymous cannot open a business', 'select public.create_organization(''Nope'')', 'account_required');

select test.login(test.id('other'));
select test.eq('other diner sees no orders', (select count(*) from public.orders)::int, 0);
select test.fails('other diner cannot cancel', format('select public.set_order_status(%L, ''cancelled'')', :'o1'), 'order_not_found');
select test.login(test.id('owner_b'));
select test.fails('other tenant cannot touch order', format('select public.set_order_status(%L, ''confirmed'')', :'o1'), 'order_not_found');

select test.login(test.id('staff'));
select test.eq('staff sees the order', (select count(*) from public.orders)::int, 1);
select test.fails('steps cannot be skipped', format('select public.set_order_status(%L, ''served'')', :'o1'), 'invalid_transition');
select public.set_order_status(:'o1', s::public.order_status) from unnest(array['confirmed', 'preparing', 'ready', 'served']) s;
select test.login(test.id('diner'), true);
select test.eq('no points before payment', test.points(), 0);
select test.login(test.id('staff'));
select public.record_payment(:'o1', 'momo');
select test.fails('cannot pay twice', format('select public.record_payment(%L, ''cash'')', :'o1'), 'payment_not_allowed');
select test.fails('staff cannot refund', format('select public.set_order_status(%L, ''refunded'')', :'o1'), 'forbidden');

select test.login(test.id('diner'), true);
select test.eq('10% earned on spend, not tip', test.points(), 270);
select test.eq('diner notified of each step', (select count(*) from public.notifications)::int, 4);
select public.submit_review(:'o1', test.id('dish_a'), 4, 'Good');
select test.fails('one review per dish per order', format('select public.submit_review(%L, %L, 5, '''')', :'o1', test.id('dish_a')), 'already_reviewed');
select test.eq('rating aggregated', (select rating_sum from public.dishes where id = test.id('dish_a')), 4);
select test.order(test.item('["s"]'), 200) as o2 \gset
select test.eq('points become a discount', (select total_minor from public.orders where id = :'o2'), 800::bigint);
select test.eq('points are spent', test.points(), 70);
select test.fails('review needs a served order', format('select public.submit_review(%L, %L, 5, '''')', :'o2', test.id('dish_a')), 'review_not_allowed');
select public.set_order_status(:'o2', 'cancelled');
select test.eq('cancelling restores points', test.points(), 270);

select test.login(test.id('manager'));
select public.set_order_status(:'o1', 'refunded');
select test.eq('refund flips payment', (select payment_status::text from public.orders where id = :'o1'), 'refunded');
select test.eq('manager pauses orders', test.affected('update public.restaurants set accepts_orders = false'), 1);
select test.login(test.id('diner'), true);
select test.eq('refund reverses points', test.points(), 0);
select test.fails('paused restaurant refuses orders', format('select test.order(%L)', test.item('["s"]')), 'orders_paused');

-- Staff can neither refund by cancelling nor farm points on their own orders.
select test.login(test.id('manager'));
update public.restaurants set accepts_orders = true;
select test.login(test.id('diner'), true);
select test.order(test.item('["s"]')) as o3 \gset
select test.login(test.id('staff'));
select public.record_payment(:'o3', 'cash');
select test.fails('staff cannot cancel a paid order', format('select public.set_order_status(%L, ''cancelled'')', :'o3'), 'forbidden');
select test.login(test.id('diner'), true);
select test.fails('diner cannot cancel a paid order', format('select public.set_order_status(%L, ''cancelled'')', :'o3'), 'forbidden');
select test.login(test.id('manager'));
select public.set_order_status(:'o3', 'cancelled');
select test.eq('manager cancel refunds', (select payment_status::text from public.orders where id = :'o3'), 'refunded');
select test.login(test.id('staff'));
select test.order(test.item('["s"]')) as o4 \gset
select public.record_payment(:'o4', 'cash');
select public.set_order_status(:'o4', s::public.order_status) from unnest(array['confirmed', 'preparing', 'ready', 'served']) s;
select test.eq('team earns no points at its own restaurant', test.points(), 0);
select test.fails('team cannot review its own dishes', format('select public.submit_review(%L, %L, 5, '''')', :'o4', test.id('dish_a')), 'review_not_allowed');

-- Every change is attributable, and only managers can see by whom.
select test.eq('staff cannot read the audit trail', (select count(*) from public.order_events)::int, 0);
select test.fails('the audit trail is append-only', 'delete from public.order_events', 'permission denied');
select test.login(test.id('manager'));
select test.eq('audit names who took payment', (select actor_id from public.order_events
  where order_id = :'o3' and payment_status = 'completed'), test.id('staff'));
select test.eq('diners are not named', (select actor_label from public.order_events
  where order_id = :'o3' and status = 'pending' and payment_status = 'pending'), '');
select test.login(test.id('staff'));
select public.delete_my_account();
select test.login(test.id('manager'));
select test.eq('attribution survives account deletion', (select actor_label from public.order_events
  where order_id = :'o3' and payment_status = 'completed'), 'staff@example.test (staff)');
select test.eq('a team member ordering as a diner is not named', (select actor_label from public.order_events
  where order_id = :'o4' and status = 'pending' and payment_status = 'pending'), '');

-- Withdrawing one's own unpaid order is private; refunding oneself is not.
select test.order(test.item('["s"]')) as o5 \gset
select public.set_order_status(:'o5', 'cancelled');
select test.eq('own unpaid withdrawal is not named', (select actor_label from public.order_events
  where order_id = :'o5' and status = 'cancelled'), '');
select test.order(test.item('["s"]')) as o6 \gset
select public.record_payment(:'o6', 'cash');
select public.set_order_status(:'o6', 'cancelled');
select test.eq('own paid cancellation is named', (select actor_label from public.order_events
  where order_id = :'o6' and status = 'cancelled'), 'manager@example.test (manager)');
