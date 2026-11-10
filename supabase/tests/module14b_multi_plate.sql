-- Module 14b: several plates per order, Duo/Family pricing, plan plates across lots,
-- referral codes and rewards, hostile guests. Always rolls back.
-- Run: psql "$DB_URL" -X -q -v ON_ERROR_STOP=1 -f supabase/tests/module14b_multi_plate.sql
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

create function pg_temp.plate(p_protein text default 'zz_t.protein') returns jsonb language sql as $$
  select jsonb_build_object('volume', 'STANDARD', 'protein_id', p_protein, 'carb_id', 'zz_t.carb',
    'fiber_id', 'zz_t.fiber', 'title', 'طبقي',
    'nutrition', jsonb_build_object('calories', 550, 'protein_g', 45, 'carbs_g', 50, 'fats_g', 15));
$$;

-- An order of the given plates (proteins), plus order-level extras.
create function pg_temp.order_(p_proteins text[], p_extra jsonb default '{}')
returns jsonb language sql as $$
  select public.place_order(jsonb_build_object(
    'order_type', 'PICKUP', 'payment_method', 'counter',
    'plates', (select jsonb_agg(pg_temp.plate(p)) from unnest(p_proteins) p)) || p_extra,
    gen_random_uuid(), (select catalogue_fingerprint from public.pricing));
$$;

create function pg_temp.drop_(p_answer jsonb) returns void language sql as $$
  select public.cancel_order((p_answer ->> 'order_id')::uuid);
$$;

create function pg_temp.sell(p_phone text, p_plan text) returns jsonb language plpgsql as $$
declare v_me text := current_setting('request.jwt.claims', true); v jsonb;
begin
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  v := public.sell_plan(p_phone, p_plan, gen_random_uuid());
  perform set_config('request.jwt.claims', v_me, true);
  return v;
end $$;

-- Paid at the counter, then through the kitchen to the guest's hands.
create function pg_temp.hand_over(p_answer jsonb) returns void language plpgsql as $$
declare v_me text := current_setting('request.jwt.claims', true); v_id uuid := (p_answer ->> 'order_id')::uuid;
begin
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  if (select status from public.orders where id = v_id) = 'AWAITING_PAYMENT' then
    perform public.mark_paid_counter(v_id);
  end if;
  update public.orders set status = 'ACCEPTED' where id = v_id;
  update public.orders set status = 'ASSEMBLING' where id = v_id;
  update public.orders set status = 'READY' where id = v_id;
  update public.orders set status = 'COMPLETED' where id = v_id;
  perform set_config('request.jwt.claims', v_me, true);
end $$;

insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'authenticated', 'authenticated', true, null, null),
  ('11111111-0000-0000-0000-000000000001', 'authenticated', 'authenticated', false, '972500000001', now()),
  ('22222222-0000-0000-0000-000000000002', 'authenticated', 'authenticated', false, '972500000002', now()),
  ('33333333-0000-0000-0000-000000000003', 'authenticated', 'authenticated', false, '972500000003', now()),
  ('44444444-0000-0000-0000-000000000004', 'authenticated', 'authenticated', false, '972500000004', now()),
  ('77777777-0000-0000-0000-000000000007', 'authenticated', 'authenticated', false, '972500000007', now()),
  ('88888888-0000-0000-0000-000000000008', 'authenticated', 'authenticated', false, '972500000008', now()),
  ('55555555-0000-0000-0000-000000000005', 'authenticated', 'authenticated', false, null, null),
  ('66666666-0000-0000-0000-000000000006', 'authenticated', 'authenticated', false, null, null);
update public.profiles set is_staff = true, is_manager = true where id = '55555555-0000-0000-0000-000000000005';
update public.profiles set is_staff = true where id = '66666666-0000-0000-0000-000000000006';
insert into public.menu_components values ('zz_t.protein', 'protein', 0, 100),
  ('zz_t.salmon', 'protein', 600, 100), ('zz_t.new', 'protein', 0, 100),
  ('zz_t.last', 'protein', 0, 100),
  ('zz_t.carb', 'smartCarb', 0, 100), ('zz_t.fiber', 'vitalFiber', 0, 100);
insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units) values
  ('zz_t.side', 'جانب', 'Side', 'gram', 'dryStore', 100000000),
  -- 5 portions: exactly the safety buffer, so one more plate makes it sold out.
  ('zz_t.lastbit', 'آخر', 'Last', 'gram', 'dryStore', 5000);
insert into public.recipe_lines values ('zz_t.protein', 'zz_t.side', 1000),
  ('zz_t.salmon', 'zz_t.side', 1000), ('zz_t.new', 'zz_t.side', 1000),
  ('zz_t.last', 'zz_t.lastbit', 1000),
  ('zz_t.carb', 'zz_t.side', 1000), ('zz_t.fiber', 'zz_t.side', 1000);
insert into public.coupons (code, kind, value, min_plate_minor_units) values ('BIGORDER', 'fixed', 1000, 9000);

-- ── Two plates: Duo price, one row per plate, draws summed ───────────────────
do $$
declare a jsonb; v_before bigint; v_one bigint;
begin
  perform pg_temp.act_as('aaaaaaaa-0000-0000-0000-00000000000a');
  select sum(amount_minor_units) into v_one from private.plate_draw('zz_t.protein', 'zz_t.carb', 'zz_t.fiber', 'STANDARD');
  select stock_minor_units into v_before from public.raw_ingredients where id = 'zz_t.side';
  a := pg_temp.order_(array['zz_t.salmon', 'zz_t.protein']);
  -- 55 + 49 = 104, Duo saves 2*49 - 89 = 9.
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 9500 and a ->> 'discount_source' = 'bundle'
    and (a ->> 'discount_minor_units')::int = 900, 'duo price: ' || a::text);
  perform pg_temp.ok((select count(*) from public.order_items where order_id = (a ->> 'order_id')::uuid) = 2,
    'one item per plate');
  perform pg_temp.ok((select total_calories from public.orders where id = (a ->> 'order_id')::uuid) = 1100,
    'nutrition summed');
  perform pg_temp.ok((select amount_minor_units from public.order_draws
    where order_id = (a ->> 'order_id')::uuid and ingredient_id = 'zz_t.side') = 2 * v_one, 'draws summed per ingredient');
  perform pg_temp.ok((select stock_minor_units from public.raw_ingredients where id = 'zz_t.side') = v_before - 2 * v_one,
    'stock drawn for both plates');
  perform pg_temp.drop_(a);
  perform pg_temp.ok((select stock_minor_units from public.raw_ingredients where id = 'zz_t.side') = v_before,
    'cancel returns both plates of stock');

  a := pg_temp.order_(array['zz_t.protein', 'zz_t.protein', 'zz_t.protein']);
  perform pg_temp.ok((a ->> 'discount_minor_units')::int = 900, '3 plates: one Duo');
  perform pg_temp.drop_(a);
  a := pg_temp.order_(array['zz_t.protein', 'zz_t.protein', 'zz_t.protein', 'zz_t.protein']);
  perform pg_temp.ok((a ->> 'discount_minor_units')::int = 2100 and (a ->> 'total_minor_units')::int = 17500,
    '4 plates: Family price ' || a::text);
  perform pg_temp.drop_(a);

  perform pg_temp.expect_error($s$select pg_temp.order_(array['zz_t.protein','zz_t.protein','zz_t.protein','zz_t.protein','zz_t.protein'])$s$,
    'invalid_payload');
  perform pg_temp.expect_error($s$select pg_temp.order_(array[]::text[])$s$, 'invalid_payload');
  perform pg_temp.expect_error($s$select public.place_order('{"order_type":"PICKUP","payment_method":"counter","plates":[]}',
    gen_random_uuid(), (select catalogue_fingerprint from public.pricing))$s$, 'invalid_payload');
  -- A bad second plate refuses the order, naming nothing placed.
  perform pg_temp.expect_error($s$select public.place_order(jsonb_build_object('order_type','PICKUP','payment_method','counter',
    'plates', jsonb_build_array(pg_temp.plate(), pg_temp.plate() - 'title')),
    gen_random_uuid(), (select catalogue_fingerprint from public.pricing))$s$, 'invalid_payload');
  perform pg_temp.expect_error($s$select pg_temp.order_(array['zz_t.protein','zz_t.nope'])$s$, 'invalid_plate');
end $$;

-- ── The last portion can't go to two plates ──────────────────────────────────
do $$
declare a jsonb;
begin
  perform pg_temp.act_as('aaaaaaaa-0000-0000-0000-00000000000a');
  perform pg_temp.expect_error($s$select pg_temp.order_(array['zz_t.last', 'zz_t.last'])$s$, 'sold_out');
  perform pg_temp.ok((select stock_minor_units from public.raw_ingredients where id = 'zz_t.lastbit') = 5000,
    'refused order drew nothing');
  perform pg_temp.ok(not exists (select 1 from public.orders where customer_id = 'aaaaaaaa-0000-0000-0000-00000000000a'
    and status = 'AWAITING_PAYMENT'), 'refused order left no row');
  a := pg_temp.order_(array['zz_t.last']);
  perform pg_temp.ok(a ? 'order_id', 'one plate still fits');
  perform pg_temp.drop_(a);
end $$;

-- ── Early access on the second plate ─────────────────────────────────────────
do $$ begin
  insert into public.dish_drops (item_id, public_from) values ('zz_t.new', now() + interval '10 days');
  perform pg_temp.act_as('aaaaaaaa-0000-0000-0000-00000000000a');
  perform pg_temp.expect_error($s$select pg_temp.order_(array['zz_t.protein', 'zz_t.new'])$s$, 'not_released');
  delete from public.dish_drops where item_id = 'zz_t.new';
end $$;

-- ── A coupon on the order subtotal beats the Duo when bigger ─────────────────
do $$
declare a jsonb;
begin
  perform pg_temp.act_as('22222222-0000-0000-0000-000000000002');
  -- 98 >= 90 minimum, so the coupon counts; 10 off beats the Duo's 9.
  a := pg_temp.order_(array['zz_t.protein', 'zz_t.protein'], '{"coupon_code":"BIGORDER"}');
  perform pg_temp.ok(a ->> 'discount_source' = 'coupon' and (a ->> 'total_minor_units')::int = 8800,
    'coupon on the subtotal: ' || a::text);
  perform pg_temp.drop_(a);
  -- One plate (49) is under the 90 minimum.
  a := pg_temp.order_(array['zz_t.protein'], '{"coupon_code":"BIGORDER"}');
  perform pg_temp.ok(a ->> 'detail' = 'too_small', 'minimum is per order: ' || a::text);
end $$;

-- ── Plan plates: one per plate, across lots, each back to its own lot ────────
do $$
declare a jsonb; v_a uuid; v_b uuid;
begin
  -- Two packs: two lots of 5. Lot A sorts first (same expiry, made first).
  perform pg_temp.sell('972500000003', 'week_pack');
  perform pg_temp.sell('972500000003', 'week_pack');
  select id into v_a from public.credit_lots where customer_id = '33333333-0000-0000-0000-000000000003'
   order by expires_at, created_at limit 1;
  select id into v_b from public.credit_lots where customer_id = '33333333-0000-0000-0000-000000000003'
   and id <> v_a;
  -- One transaction gives both the same times; B expiring later makes the order real.
  update public.credit_lots set expires_at = expires_at + interval '1 day' where id = v_b;
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');

  a := pg_temp.order_(array['zz_t.protein', 'zz_t.protein', 'zz_t.protein', 'zz_t.protein']);
  perform pg_temp.ok(a ->> 'discount_source' = 'credit' and (a ->> 'discount_plates')::int = 4
    and (a ->> 'total_minor_units')::int = 0 and a ->> 'status' = 'PENDING', '4 plates from the plan: ' || a::text);
  perform pg_temp.ok((select plates_left from public.credit_lots where id = v_a) = 1
    and (select plates_left from public.credit_lots where id = v_b) = 5, 'earliest lot spent first');

  -- 2 plates, 1 left in A: one from A, one from B.
  a := pg_temp.order_(array['zz_t.salmon', 'zz_t.protein']);
  perform pg_temp.ok((a ->> 'discount_plates')::int = 2 and (a ->> 'total_minor_units')::int = 600,
    'two plates covered, salmon extra paid: ' || a::text);
  perform pg_temp.ok((select plates_left from public.credit_lots where id = v_a) = 0
    and (select plates_left from public.credit_lots where id = v_b) = 4, 'spent across two lots');
  perform pg_temp.ok((select count(*) from public.credit_events
    where order_id = (a ->> 'order_id')::uuid and reason = 'spend') = 2, 'one spend row per lot');
  perform pg_temp.drop_(a);
  perform pg_temp.ok((select plates_left from public.credit_lots where id = v_a) = 1
    and (select plates_left from public.credit_lots where id = v_b) = 5, 'each plate back to its own lot');
  -- A second cancel path over the same order returns nothing more.
  perform private.cancel_orders(array[(a ->> 'order_id')::uuid], 'again');
  perform pg_temp.ok((select sum(plates_left) from public.credit_lots
    where customer_id = '33333333-0000-0000-0000-000000000003') = 6, 'no double return');

  -- Plates kept for later: the Duo applies instead.
  a := pg_temp.order_(array['zz_t.protein', 'zz_t.protein'], '{"use_credit":false}');
  perform pg_temp.ok(a ->> 'discount_source' = 'bundle', 'credit off: Duo price');
  perform pg_temp.drop_(a);
end $$;

-- 1 plate left, 2 plates ordered: the plate covers the dearer one's base.
do $$
declare a jsonb;
begin
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  update public.credit_lots set plates_left = 0 where customer_id = '33333333-0000-0000-0000-000000000003';
  update public.credit_lots set plates_left = 1 where id = (select id from public.credit_lots
    where customer_id = '33333333-0000-0000-0000-000000000003' limit 1);
  a := pg_temp.order_(array['zz_t.salmon', 'zz_t.protein']);
  perform pg_temp.ok(a ->> 'discount_source' = 'credit' and (a ->> 'discount_plates')::int = 1
    and (a ->> 'total_minor_units')::int = 5500, 'one plate covers 49 of 104: ' || a::text);
  perform pg_temp.drop_(a);
end $$;

-- ── Referral: code, own-code refusal, reward after hand-over, cap ────────────
do $$
declare a jsonb; r jsonb; v_code text; v_reward text;
begin
  perform pg_temp.act_as('aaaaaaaa-0000-0000-0000-00000000000a');
  perform pg_temp.ok(public.my_referral() ->> 'reason' = 'phone_unverified', 'anonymous: no code');
  perform pg_temp.act_as('11111111-0000-0000-0000-000000000001');
  perform pg_temp.ok(public.my_referral() ->> 'reason' = 'no_completed_order', 'no food yet: no code');
  a := pg_temp.order_(array['zz_t.protein']);
  perform pg_temp.hand_over(a);
  r := public.my_referral();
  v_code := r ->> 'code';
  perform pg_temp.ok(r ->> 'eligible' = 'true' and v_code ~ '^MZ-[A-HJ-NP-Z2-9]{6}$', 'a code: ' || r::text);
  perform pg_temp.ok(public.my_referral() ->> 'code' = v_code, 'same code every time');
  perform pg_temp.ok(public.check_coupon(v_code) ->> 'reason' = 'own_code', 'own code refused');
  perform pg_temp.ok((pg_temp.order_(array['zz_t.protein'], jsonb_build_object('coupon_code', v_code))) ->> 'detail' = 'own_code',
    'place_order refuses own code');

  -- The friend: 15 off a first order; nothing for the referrer until it's handed over.
  -- Guest 3 has a live order from the plan section: not a first order.
  perform pg_temp.act_as('33333333-0000-0000-0000-000000000003');
  perform pg_temp.ok(public.check_coupon(v_code) ->> 'reason' = 'not_first_order', 'not a first order');
  perform pg_temp.act_as('44444444-0000-0000-0000-000000000004');
  a := pg_temp.order_(array['zz_t.protein'], jsonb_build_object('coupon_code', v_code));
  perform pg_temp.ok(a ->> 'discount_source' = 'coupon' and (a ->> 'total_minor_units')::int = 3400, 'friend 15 off: ' || a::text);
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  perform public.mark_paid_counter((a ->> 'order_id')::uuid);
  perform pg_temp.act_as('11111111-0000-0000-0000-000000000001');
  perform pg_temp.ok(jsonb_array_length(public.my_offers() -> 'rewards') = 0, 'paid is not enough');
  perform pg_temp.hand_over(a);
  r := public.my_offers() -> 'rewards' -> 0;
  v_reward := r ->> 'code';
  perform pg_temp.ok((r ->> 'value')::int = 1500 and (r ->> 'ends_at')::timestamptz > now() + interval '59 days',
    'reward minted on hand-over: ' || coalesce(r::text, 'none'));
  perform pg_temp.ok((public.my_referral() ->> 'rewards_earned')::int = 1, 'rewards counted');

  -- Somebody else can't use it, and can't even see it exists.
  perform pg_temp.act_as('77777777-0000-0000-0000-000000000007');
  perform pg_temp.ok(public.check_coupon(v_reward) ->> 'reason' = 'unknown', 'reward is owner-only');
  -- The owner can, once.
  perform pg_temp.act_as('11111111-0000-0000-0000-000000000001');
  a := pg_temp.order_(array['zz_t.protein'], jsonb_build_object('coupon_code', v_reward));
  perform pg_temp.ok(a ->> 'discount_source' = 'coupon', 'owner spends the reward');
  perform pg_temp.ok(jsonb_array_length(public.my_offers() -> 'rewards') = 0, 'spent reward leaves the list');
  perform pg_temp.drop_(a);
  perform pg_temp.ok(jsonb_array_length(public.my_offers() -> 'rewards') = 1, 'cancel gives the reward back');

  -- A friend who cancels earns nothing.
  perform pg_temp.act_as('77777777-0000-0000-0000-000000000007');
  a := pg_temp.order_(array['zz_t.protein'], jsonb_build_object('coupon_code', v_code));
  perform pg_temp.drop_(a);
  perform pg_temp.ok((select count(*) from public.coupons where reward_for_order is not null) = 1, 'cancel: no reward');

  -- The cap: 1 this month is already reached.
  perform pg_temp.act_as('55555555-0000-0000-0000-000000000005');
  perform public.set_offer_settings('{"referral_monthly_cap": 1, "referral_friend_minor_units": 2000}');
  perform pg_temp.ok((select value from public.coupons where code = v_code) = 2000, 'friend amount updates codes');
  perform pg_temp.act_as('88888888-0000-0000-0000-000000000008');
  a := pg_temp.order_(array['zz_t.protein'], jsonb_build_object('coupon_code', v_code));
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 2900, 'friend gets the new amount');
  perform pg_temp.hand_over(a);
  perform pg_temp.ok((select count(*) from public.coupons where reward_for_order is not null) = 1, 'cap holds');
end $$;

-- ── Settings are the manager's ───────────────────────────────────────────────
do $$ begin
  perform pg_temp.act_as('66666666-0000-0000-0000-000000000006');
  perform pg_temp.expect_error($s$select public.set_offer_settings('{"duo_minor_units": 100}')$s$, 'manager only');
  perform pg_temp.act_as('22222222-0000-0000-0000-000000000002');
  perform pg_temp.expect_error($s$select public.set_offer_settings('{"duo_minor_units": 100}')$s$, 'manager only');
  perform pg_temp.ok((public.my_offers() -> 'bundles' ->> 'duo_minor_units')::int = 8900, 'guests read bundle prices');
end $$;

-- ── Hostile guest, with real roles ───────────────────────────────────────────
set local role authenticated;
do $$ begin
  perform pg_temp.act_as('22222222-0000-0000-0000-000000000002');
  perform pg_temp.ok((select count(*) from public.offer_settings) = 0, 'guest reads no settings row');
  perform pg_temp.expect_error($s$update public.offer_settings set duo_minor_units = 1$s$,
    'permission denied for table offer_settings');
  perform pg_temp.expect_error($s$insert into public.coupons (code, kind, value, owner_phone) values ('MINE', 'fixed', 99900, '972500000002')$s$,
    'permission denied for table coupons');
  perform pg_temp.expect_error($s$select private.best_order_discount(array[4900], 4900, 9, 0, null, null, null, null, null)$s$,
    'permission denied for schema private');
end $$;
set local role anon;
do $$ begin
  perform pg_temp.expect_error($s$select public.my_referral()$s$, 'permission denied for function my_referral');
end $$;
reset role;

select 'MODULE 14B OK' as result;
rollback;
