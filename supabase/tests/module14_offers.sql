-- Module 14: coupons, prepaid plates, card, early access, refunds, hostile guests.
-- Plays guests A and B, verified members M and N, and staff S. Always rolls back.
-- Money rules run as the owner (functions read the caller from the JWT); the last
-- section drops to the authenticated and anon roles to test what they may touch.
-- Run: psql "$(cat ~/.config/mawzoon/db_url)" -X -q -v ON_ERROR_STOP=1 -f supabase/tests/module14_offers.sql
begin;

create function pg_temp.expect_error(p_sql text, p_message text) returns void
language plpgsql as $$
begin
  execute p_sql;
  raise exception 'FAIL: expected "%" from: %', p_message, p_sql;
exception when others then
  if sqlerrm like 'FAIL:%' then raise; end if;
  if sqlerrm <> p_message then
    raise exception 'FAIL: expected "%", got "%" (%) from: %', p_message, sqlerrm, sqlstate, p_sql;
  end if;
end $$;

create function pg_temp.act_as(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
$$;

create function pg_temp.ok(p_ok boolean, p_what text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception 'FAIL: %', p_what; end if;
end $$;

create function pg_temp.order_(p_extra jsonb default '{}', p_protein text default 'zz_t.protein',
  p_key uuid default gen_random_uuid())
returns jsonb language sql as $$
  select public.place_order(jsonb_build_object(
    'order_type', 'PICKUP', 'payment_method', 'counter', 'volume', 'STANDARD',
    'protein_id', p_protein, 'carb_id', 'zz_t.carb', 'fiber_id', 'zz_t.fiber',
    'title', 'طبقي', 'nutrition',
    jsonb_build_object('calories', 550, 'protein_g', 45, 'carbs_g', 50, 'fats_g', 15)) || p_extra,
    p_key, (select catalogue_fingerprint from public.pricing));
$$;

-- A refused coupon: no order, and the reason in the answer.
create function pg_temp.refused(p_code text) returns text language sql as $$
  select pg_temp.order_(jsonb_build_object('coupon_code', p_code)) ->> 'detail';
$$;

create function pg_temp.credits() returns integer language sql as $$
  select (public.my_offers() ->> 'credits')::integer;
$$;

-- The guest's order leaves the "one open unpaid order" slot.
create function pg_temp.drop_(p_answer jsonb) returns void language sql as $$
  select public.cancel_order((p_answer ->> 'order_id')::uuid);
$$;

create function pg_temp.sell(p_phone text, p_plan text, p_key uuid default gen_random_uuid())
returns jsonb language plpgsql as $$
declare v_me text := current_setting('request.jwt.claims', true); v jsonb;
begin
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  v := public.sell_plan(p_phone, p_plan, p_key);
  perform set_config('request.jwt.claims', v_me, true);
  return v;
end $$;

insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'authenticated', 'authenticated', true, null, null),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'authenticated', 'authenticated', true, '972500000099', null),
  ('11111111-0000-0000-0000-000000000001', 'authenticated', 'authenticated', false, '972500000001', now()),
  ('22222222-0000-0000-0000-000000000002', 'authenticated', 'authenticated', false, '972500000002', now()),
  ('33333333-0000-0000-0000-000000000003', 'authenticated', 'authenticated', false, '972500000003', now()),
  ('44444444-0000-0000-0000-000000000004', 'authenticated', 'authenticated', false, '972500000004', now()),
  ('55555555-0000-0000-0000-000000000005', 'authenticated', 'authenticated', false, null, null);
update public.profiles set is_staff = true, is_manager = true where id = '55555555-0000-0000-0000-000000000005';
-- A kitchen tablet: staff, not a manager.
insert into auth.users (id, aud, role) values ('66666666-0000-0000-0000-000000000006', 'authenticated', 'authenticated');
update public.profiles set is_staff = true where id = '66666666-0000-0000-0000-000000000006';
insert into public.menu_components values ('zz_t.protein', 'protein', 0, 100),
  ('zz_t.salmon', 'protein', 600, 100), ('zz_t.new', 'protein', 0, 100),
  ('zz_t.carb', 'smartCarb', 0, 100), ('zz_t.fiber', 'vitalFiber', 0, 100);
insert into public.signature_plates (id, protein_id, carb_id, fiber_id) values ('zz_t.chef', 'zz_t.protein', 'zz_t.carb', 'zz_t.fiber');
insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units)
values ('zz_t.side', 'جانب', 'Side', 'gram', 'dryStore', 100000000);
insert into public.recipe_lines values ('zz_t.protein', 'zz_t.side', 1000),
  ('zz_t.salmon', 'zz_t.side', 1000), ('zz_t.new', 'zz_t.side', 1000),
  ('zz_t.carb', 'zz_t.side', 1000), ('zz_t.fiber', 'zz_t.side', 1000);
insert into public.coupons (code, kind, value, first_order_only, max_redemptions, min_plate_minor_units, ends_at) values
  ('WELCOME', 'percent', 2000, true, null, 0, null),
  ('ONCE', 'fixed', 1500, false, 1, 0, null),
  ('BIGPLATE', 'fixed', 1000, false, null, 5000, null),
  ('HUGE', 'fixed', 99900, false, null, 0, null),
  ('SMALL', 'fixed', 100, false, null, 0, null),
  ('OLD', 'fixed', 100, false, null, 0, now() - interval '1 day');

-- ── Coupons need a proven phone ──────────────────────────────────────────────
do $$ begin
  perform pg_temp.act_as('aaaaaaaa-0000-0000-0000-00000000000a');
  perform pg_temp.expect_error($s$select pg_temp.order_('{"coupon_code":"WELCOME"}')$s$, 'phone_unverified');
  perform pg_temp.ok(public.check_coupon('WELCOME') ->> 'reason' = 'phone_unverified', 'anon coupon check');
  -- A number typed in, or unconfirmed on the account, proves nothing.
  perform pg_temp.act_as('bbbbbbbb-0000-0000-0000-00000000000b');
  perform pg_temp.expect_error($s$select pg_temp.order_('{"coupon_code":"WELCOME","customer_phone":"0500000001"}')$s$, 'phone_unverified');
end $$;

-- ── First-order coupon: 20%, once, back only if the order dies ───────────────
do $$
declare k uuid := gen_random_uuid(); a jsonb; b jsonb;
begin
  perform pg_temp.act_as('11111111-0000-0000-0000-000000000001');
  perform pg_temp.ok(public.check_coupon(' welcome ') ->> 'ok' = 'true', 'coupon terms, any case');
  perform pg_temp.ok(public.check_coupon('NOPE') ->> 'reason' = 'unknown', 'unknown coupon');
  perform pg_temp.ok(public.check_coupon('OLD') ->> 'reason' = 'expired', 'expired coupon');
  a := pg_temp.order_('{"coupon_code":"WELCOME"}', p_key => k);
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 3920, '20% off 49: ' || a::text);
  perform pg_temp.ok(a ->> 'discount_source' = 'coupon', 'source is coupon');
  b := pg_temp.order_('{"coupon_code":"WELCOME"}', p_key => k);
  perform pg_temp.ok(b ->> 'replayed' = 'true', 'same key replays');
  perform pg_temp.ok((select count(*) from public.coupon_redemptions r join public.coupons c on c.id = r.coupon_id
    where c.code = 'WELCOME') = 1, 'a replay redeems once');
  perform pg_temp.drop_(a);
  a := pg_temp.order_('{"coupon_code":"WELCOME"}');
  perform pg_temp.ok(a ->> 'discount_source' = 'coupon', 'cancel frees the coupon');
  -- Paid and alive: used up, and no longer a first order.
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  perform public.mark_paid_counter((a ->> 'order_id')::uuid);
  perform pg_temp.act_as('11111111-0000-0000-0000-000000000001');
  perform pg_temp.ok(pg_temp.refused('WELCOME') = 'already_used', 'place_order refuses a used coupon');
  perform pg_temp.ok(public.check_coupon('WELCOME') ->> 'reason' = 'already_used', 'used coupon says so');
  -- max_redemptions, across people.
  a := pg_temp.order_('{"coupon_code":"ONCE"}');
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 3400, 'fixed coupon');
  perform pg_temp.act_as('22222222-0000-0000-0000-000000000002');
  perform pg_temp.ok(pg_temp.refused('ONCE') = 'used_up', 'one use, gone');
  perform pg_temp.ok(public.check_coupon('ONCE') ->> 'reason' = 'used_up', 'used up');
  perform pg_temp.ok(pg_temp.refused('BIGPLATE') = 'too_small', 'under the minimum');
  a := pg_temp.order_('{"coupon_code":"HUGE"}');
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 0 and a ->> 'status' = 'PENDING',
    'a coupon bigger than the plate clamps at 0 and goes to the kitchen: ' || a::text);
  perform pg_temp.ok((a ->> 'discount_minor_units')::int = 4900, 'never below zero');
end $$;

-- ── Selling ──────────────────────────────────────────────────────────────────
do $$
declare k uuid := gen_random_uuid(); a jsonb; b jsonb;
begin
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  perform pg_temp.expect_error($s$select public.sell_plan('0500000003', 'plates_12', gen_random_uuid())$s$, 'staff only');
  perform pg_temp.expect_error($s$select pg_temp.sell('0500000099', 'plates_12')$s$, 'needs_verified_phone');
  perform pg_temp.expect_error($s$select pg_temp.sell('0500000003', 'nope')$s$, 'unknown_plan');
  a := pg_temp.sell('+972 50-000-0003', 'plates_12', k);
  b := pg_temp.sell('0500000003', 'plates_12', k);
  perform pg_temp.ok(b ->> 'replayed' = 'true' and a ->> 'sale_id' = b ->> 'sale_id', 'sale replays');
  perform pg_temp.ok(pg_temp.credits() = 12, 'a replayed sale gives plates once: ' || pg_temp.credits());
  perform pg_temp.ok(public.my_offers() #>> '{subscription,plan_code}' = 'plates_12', 'member sees plan');
end $$;

-- ── Spending a plate ─────────────────────────────────────────────────────────
do $$
declare k uuid := gen_random_uuid(); a jsonb; b jsonb;
begin
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  a := pg_temp.order_(p_key => k);
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 0, 'plain plate is free on a credit');
  perform pg_temp.ok(a ->> 'status' = 'PENDING', 'nothing to pay: straight to the kitchen');
  perform pg_temp.ok(pg_temp.credits() = 11, 'one plate spent');
  perform pg_temp.ok((select provider from public.payments where order_id = (a ->> 'order_id')::uuid) = 'plan', 'zero payment row');
  b := pg_temp.order_(p_key => k);
  perform pg_temp.ok(pg_temp.credits() = 11, 'a retry spends nothing');

  -- Salmon: credit covers the base, guest pays the ₪6 difference, unpaid until then.
  a := pg_temp.order_(p_protein => 'zz_t.salmon');
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 600 and a ->> 'status' = 'AWAITING_PAYMENT', 'surcharge is paid: ' || a::text);
  perform pg_temp.ok(pg_temp.credits() = 10, 'held while unpaid');
  perform pg_temp.drop_(a);
  perform pg_temp.ok(pg_temp.credits() = 11, 'guest cancel returns it');
  perform pg_temp.drop_(a);
  perform pg_temp.ok(pg_temp.credits() = 11, 'a second cancel returns nothing');

  -- Expiry returns it too.
  a := pg_temp.order_(p_protein => 'zz_t.salmon');
  update public.orders set payment_due_at = now() - interval '1 minute' where id = (a ->> 'order_id')::uuid;
  perform private.expire_unpaid_orders();
  perform pg_temp.ok(pg_temp.credits() = 11, 'expiry returns it');
  -- A late card payment on that dead order is a refund, and the plate isn't spent again.
  perform public.mark_paid_card((a ->> 'order_id')::uuid, 'x', 'late', 600, 'ILS');
  perform pg_temp.ok(pg_temp.credits() = 11, 'late payment leaves the plate alone');

  -- Staff cancels a ₪0 order already in the kitchen.
  a := pg_temp.order_();
  perform pg_temp.ok(pg_temp.credits() = 10, 'spent');
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  perform public.cancel_order((a ->> 'order_id')::uuid);
  perform pg_temp.ok((select status from public.payments where order_id = (a ->> 'order_id')::uuid) = 'refunded', 'nothing to refund');
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  perform pg_temp.ok(pg_temp.credits() = 11, 'staff cancel returns it');

  -- use_credit false keeps the plate.
  a := pg_temp.order_('{"use_credit":false}');
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 4900 and pg_temp.credits() = 11, 'guest can save the plate');
  perform pg_temp.drop_(a);

  -- A typed coupon that a credit beats isn't spent.
  a := pg_temp.order_('{"coupon_code":"SMALL"}');
  perform pg_temp.ok(a ->> 'discount_source' = 'credit', 'best discount wins');
  perform pg_temp.ok(not exists (select 1 from public.coupon_redemptions where order_id = (a ->> 'order_id')::uuid), 'loser coupon not redeemed');
end $$;

-- ── The last plate, then full price ──────────────────────────────────────────
do $$
declare a jsonb; v_lot uuid;
begin
  perform pg_temp.act_as('44444444-0000-0000-0000-000000000004');
  perform pg_temp.sell('0500000004', 'week_pack');
  perform pg_temp.ok(public.my_offers() -> 'subscription' = 'null'::jsonb, 'a pack is not a membership');
  update public.credit_lots set plates_left = 1
   where customer_id = '44444444-0000-0000-0000-000000000004';
  a := pg_temp.order_();
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 0, 'last plate');
  a := pg_temp.order_();
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 4900 and a ->> 'discount_source' = 'none', 'none left: full price');
  perform pg_temp.drop_(a);
  -- Expired plates are worth nothing.
  update public.credit_lots set plates_left = 3, expires_at = now() - interval '1 second'
   where customer_id = '44444444-0000-0000-0000-000000000004';
  perform pg_temp.ok(pg_temp.credits() = 0, 'expired plates do not count');
end $$;

-- ── The card, and the perks switching off ────────────────────────────────────
do $$
declare a jsonb;
begin
  perform pg_temp.act_as('44444444-0000-0000-0000-000000000004');
  perform pg_temp.sell('0500000004', 'card');
  a := pg_temp.order_();
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 4410 and a ->> 'discount_source' = 'member', 'card 10%: ' || a::text);
  perform pg_temp.drop_(a);
  a := pg_temp.order_(p_protein => 'zz_t.salmon');
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 4950, 'card takes 10% of the whole plate: ' || a::text);
  perform pg_temp.drop_(a);
  a := pg_temp.order_('{"coupon_code":"SMALL"}');
  perform pg_temp.ok(a ->> 'discount_source' = 'member', 'one discount, the biggest');
  perform pg_temp.drop_(a);
  -- Lapsed: no discount.
  update public.subscriptions set period_end = now() - interval '1 second'
   where customer_id = '44444444-0000-0000-0000-000000000004';
  a := pg_temp.order_();
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 4900, 'a lapsed card gives nothing');
  perform pg_temp.drop_(a);
end $$;

-- ── Early access: server clock, per plan ─────────────────────────────────────
do $$
declare a jsonb;
begin
  insert into public.dish_drops (item_id, public_from) values ('zz_t.new', now() + interval '24 hours');
  perform pg_temp.act_as('22222222-0000-0000-0000-000000000002');
  perform pg_temp.expect_error($s$select pg_temp.order_(p_protein => 'zz_t.new')$s$, 'not_released');
  perform pg_temp.ok(public.my_offers() #>> '{drops,0,open_to_me}' = 'false', 'closed to non-members');
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  perform pg_temp.ok(public.my_offers() #>> '{drops,0,open_to_me}' = 'true', 'open to a 48h member');
  a := pg_temp.order_(p_protein => 'zz_t.new');
  perform pg_temp.ok(a ->> 'order_id' is not null, 'member orders early');
  update public.dish_drops set public_from = now() + interval '49 hours' where item_id = 'zz_t.new';
  perform pg_temp.expect_error($s$select pg_temp.order_(p_protein => 'zz_t.new')$s$, 'not_released');
  -- Public time reached: everyone.
  update public.dish_drops set public_from = now() - interval '1 second' where item_id = 'zz_t.new';
  perform pg_temp.act_as('22222222-0000-0000-0000-000000000002');
  a := pg_temp.order_(p_protein => 'zz_t.new');
  perform pg_temp.drop_(a);
  update public.dish_drops set public_from = now() + interval '24 hours' where item_id = 'zz_t.new';
end $$;

-- ── Pause and resume ─────────────────────────────────────────────────────────
do $$
declare v_before timestamptz; v_after timestamptz; a jsonb;
begin
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  select period_end into v_before from public.subscriptions
   where customer_id = '33333333-0000-0000-0000-000000000003' and status = 'active';
  perform public.pause_my_plan();
  perform pg_temp.ok(pg_temp.credits() = 0, 'paused plates wait');
  perform pg_temp.expect_error($s$select pg_temp.order_(p_protein => 'zz_t.new')$s$, 'not_released');
  a := pg_temp.order_();
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 4900, 'paused plan gives no discount');
  perform pg_temp.drop_(a);
  perform pg_temp.expect_error($s$select public.pause_my_plan()$s$, 'pause_used');
  perform public.resume_my_plan();
  select period_end into v_after from public.subscriptions
   where customer_id = '33333333-0000-0000-0000-000000000003' and status = 'active';
  -- now() is fixed inside one transaction, so the unused days come off exactly.
  perform pg_temp.ok(v_after = v_before, 'resuming at once gives the days back');
  perform pg_temp.ok(pg_temp.credits() > 0, 'plates are back');
  perform pg_temp.expect_error($s$select public.resume_my_plan()$s$, 'not_paused');
end $$;

-- ── Renewal rollover, then refund ────────────────────────────────────────────
do $$
declare a jsonb; v_sale jsonb; v_left integer;
begin
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  update public.credit_lots set plates_left = 9
   where customer_id = '33333333-0000-0000-0000-000000000003' and plates_left > 0;
  v_sale := pg_temp.sell('0500000003', 'plates_12');
  perform pg_temp.ok(pg_temp.credits() = 16, '12 new + 4 carried (cap), not 21: ' || pg_temp.credits());
  perform pg_temp.ok((select count(*) from public.subscriptions
    where customer_id = '33333333-0000-0000-0000-000000000003' and status = 'active') = 1, 'one live plan');
  a := pg_temp.order_();  -- 15 left
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  a := public.refund_plan_sale((v_sale ->> 'sale_id')::uuid) || jsonb_build_object('order', a);
  perform pg_temp.ok((a ->> 'refund_minor_units')::int = 51600, 'carried plates are capped out of the refund: ' || a::text);
  perform pg_temp.ok((public.refund_plan_sale((v_sale ->> 'sale_id')::uuid) ->> 'already_refunded') = 'true', 'refund once');
  -- The order placed before the refund is cancelled: the plate can't come back to life.
  perform public.cancel_order((a #>> '{order,order_id}')::uuid);
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  perform pg_temp.ok(pg_temp.credits() = 0, 'a refunded plan gives no free plate: ' || pg_temp.credits());
  perform pg_temp.ok(public.my_offers() -> 'subscription' = 'null'::jsonb, 'plan ended');
end $$;

-- Coupon guessing stops after 20 misses in an hour, through either door.
do $$
declare i integer;
begin
  perform pg_temp.act_as('22222222-0000-0000-0000-000000000002');
  delete from private.coupon_attempts where user_id = auth.uid();
  for i in 1..20 loop
    perform pg_temp.ok(pg_temp.refused('GUESS' || i) = 'unknown', 'guess ' || i);
  end loop;
  perform pg_temp.ok(pg_temp.refused('HUGE') = 'too_many_tries', 'place_order guessing brake');
  perform pg_temp.ok(public.check_coupon('HUGE') ->> 'reason' = 'too_many_tries', 'check_coupon shares the brake');
end $$;

-- Buying the card keeps the plates a guest already paid for.
do $$
declare v_sale jsonb;
begin
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  v_sale := pg_temp.sell('0500000003', 'plates_12');
  perform pg_temp.ok(pg_temp.credits() = 12, 'fresh plan');
  perform pg_temp.sell('0500000003', 'card');
  perform pg_temp.ok(pg_temp.credits() = 12, 'the card must not wipe plates: ' || pg_temp.credits());
  perform pg_temp.ok(public.my_offers() #>> '{subscription,plan_code}' = 'card', 'now on the card');
end $$;

-- A chef plate's drop can't be skipped by leaving its id out.
do $$
begin
  insert into public.dish_drops (item_id, public_from) values ('zz_t.chef', now() + interval '100 hours');
  perform pg_temp.act_as('22222222-0000-0000-0000-000000000002');
  perform pg_temp.expect_error($s$select pg_temp.order_()$s$, 'not_released');
  delete from public.dish_drops where item_id = 'zz_t.chef';
end $$;

-- A kitchen tablet can't make money rules or refunds. A cashier can still sell.
do $$
begin
  perform pg_temp.act_as('66666666-0000-0000-0000-000000000006');
  perform pg_temp.expect_error($s$select public.upsert_coupon('{"code":"FREE","kind":"percent","value":10000}')$s$, 'manager only');
  perform pg_temp.expect_error($s$select public.upsert_plan('{"code":"plates_20","price_minor_units":1}')$s$, 'manager only');
  perform pg_temp.expect_error($s$select public.refund_plan_sale(gen_random_uuid())$s$, 'manager only');
  perform pg_temp.expect_error($s$select public.set_dish_drop('x', null)$s$, 'manager only');
  perform pg_temp.ok((public.sell_plan('0500000002', 'week_pack', gen_random_uuid())) ->> 'sale_id' is not null, 'staff sells');
end $$;

-- A price change never touches what members paid.
do $$
begin
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  perform public.upsert_plan((select to_jsonb(p) || '{"price_minor_units":99900}' from public.plans p where code = 'plates_12'));
  perform pg_temp.ok((select price_minor_units from public.plans where code = 'plates_12') = 99900, 'price changed');
  perform pg_temp.ok((select bool_and(price_minor_units = 51600) from public.subscriptions where plan_code = 'plates_12'), 'locked price');
  perform public.upsert_coupon('{"code":"new10","kind":"percent","value":1000}');
  perform pg_temp.ok(exists (select 1 from public.coupons where code = 'NEW10'), 'manager makes a coupon');
end $$;

-- ── Hostile guest, with real roles ───────────────────────────────────────────
set local role authenticated;
select pg_temp.act_as('22222222-0000-0000-0000-000000000002');
do $$
declare t text;
begin
  foreach t in array array['plans', 'subscriptions', 'plan_sales', 'credit_lots', 'credit_events',
                           'coupons', 'coupon_redemptions', 'dish_drops'] loop
    perform pg_temp.ok(not exists (select 1 from information_schema.role_table_grants
      where table_name = t and grantee = 'authenticated' and privilege_type <> 'SELECT'), t || ' writable');
    execute format('select count(*) from public.%I', t) into strict t;
    perform pg_temp.ok(t = '0', 'guest reads a staff table: ' || t);
  end loop;
  perform pg_temp.expect_error($s$update public.credit_lots set plates_left = 99$s$, 'permission denied for table credit_lots');
  perform pg_temp.expect_error($s$insert into public.subscriptions (customer_id, plan_code, price_minor_units, period_end) values (auth.uid(), 'plates_20', 0, now() + interval '1 year')$s$, 'permission denied for table subscriptions');
  perform pg_temp.expect_error($s$update public.orders set discount_minor_units = 4900$s$, 'permission denied for table orders');
  perform pg_temp.expect_error($s$update public.profiles set is_manager = true where id = auth.uid()$s$, 'permission denied for table profiles');
  perform pg_temp.expect_error($s$select private.live_plan(auth.uid())$s$, 'permission denied for schema private');
  perform pg_temp.expect_error($s$select public.sell_plan('0500000002', 'plates_20', gen_random_uuid())$s$, 'staff only');
  perform pg_temp.expect_error($s$select public.refund_plan_sale(gen_random_uuid())$s$, 'manager only');
  perform pg_temp.expect_error($s$select public.upsert_coupon('{"code":"FREE","kind":"percent","value":10000}')$s$, 'manager only');
  perform pg_temp.expect_error($s$select public.upsert_plan('{"code":"plates_20","price_minor_units":1}')$s$, 'manager only');
  perform pg_temp.expect_error($s$select public.set_dish_drop('zz_t.new', null)$s$, 'manager only');
end $$;
reset role;
set local role anon;
do $$ begin
  perform pg_temp.expect_error($s$select public.my_offers()$s$, 'permission denied for function my_offers');
  perform pg_temp.expect_error($s$select public.check_coupon('X')$s$, 'permission denied for function check_coupon');
  perform pg_temp.expect_error($s$select public.sell_plan('0', 'card', gen_random_uuid())$s$, 'permission denied for function sell_plan');
end $$;
reset role;

select 'MODULE 14 OFFERS OK' as result;
rollback;
