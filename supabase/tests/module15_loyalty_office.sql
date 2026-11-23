-- Module 15: welcome deal, stamp card + ledger + catch-up, order timeline, activity log,
-- the manager's office numbers, prep forecast, hostile callers. Always rolls back.
-- Run: psql "$DB_URL" -X -q -v ON_ERROR_STOP=1 -f supabase/tests/module15_loyalty_office.sql
begin;

create function pg_temp.expect_error(p_sql text, p_message text) returns void
language plpgsql as $$
begin
  execute p_sql;
  raise exception 'FAIL: expected "%" from: %', p_message, p_sql;
exception when others then
  if sqlerrm like 'FAIL:%' then raise; end if;
  if sqlerrm not like p_message then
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

create function pg_temp.order_(p_plates integer, p_extra jsonb default '{}')
returns jsonb language sql as $$
  select public.place_order(jsonb_build_object(
    'order_type', 'PICKUP', 'payment_method', 'counter',
    'plates', (select jsonb_agg(jsonb_build_object('volume', 'STANDARD', 'protein_id', 'zz_t.protein',
        'carb_id', 'zz_t.carb', 'fiber_id', 'zz_t.fiber', 'title', 'طبقي',
        'nutrition', jsonb_build_object('calories', 550, 'protein_g', 45, 'carbs_g', 50, 'fats_g', 15)))
      from generate_series(1, p_plates))) || p_extra,
    gen_random_uuid(), (select catalogue_fingerprint from public.pricing));
$$;

-- Paid at the counter by the cashier, then through the kitchen to the guest's hands.
create function pg_temp.hand_over(p_answer jsonb) returns void language plpgsql as $$
declare v_me text := current_setting('request.jwt.claims', true); v_id uuid := (p_answer ->> 'order_id')::uuid;
begin
  perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
  if (select status from public.orders where id = v_id) = 'AWAITING_PAYMENT' then
    perform public.mark_paid_counter(v_id);
  end if;
  update public.orders set status = 'ACCEPTED' where id = v_id;
  update public.orders set status = 'ASSEMBLING' where id = v_id;
  update public.orders set status = 'READY' where id = v_id;
  update public.orders set status = 'COMPLETED' where id = v_id;
  perform set_config('request.jwt.claims', v_me, true);
end $$;

create function pg_temp.card(p_phone text) returns public.loyalty_cards language sql as $$
  select * from public.loyalty_cards where phone = p_phone;
$$;

create function pg_temp.as_manager(p_sql text) returns jsonb language plpgsql as $$
declare v_me text := current_setting('request.jwt.claims', true); v jsonb;
begin
  perform pg_temp.act_as('dddddddd-0000-0000-0000-00000000000d');
  execute p_sql into v;
  perform set_config('request.jwt.claims', v_me, true);
  return v;
end $$;

-- n1 new, n2 orders before verifying, n3 typed this phone on an anonymous order,
-- anon never verifies, cashier is staff, boss is the manager.
insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('a1a1a1a1-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', false, '972511111111', now()),
  ('a2a2a2a2-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated', true, null, null),
  ('a3a3a3a3-0000-0000-0000-0000000000a3', 'authenticated', 'authenticated', false, '972533333333', now()),
  ('a4a4a4a4-0000-0000-0000-0000000000a4', 'authenticated', 'authenticated', true, null, null),
  ('a5a5a5a5-0000-0000-0000-0000000000a5', 'authenticated', 'authenticated', false, '972555555555', now()),
  ('a6a6a6a6-0000-0000-0000-0000000000a6', 'authenticated', 'authenticated', false, '972566666666', now()),
  ('a7a7a7a7-0000-0000-0000-0000000000a7', 'authenticated', 'authenticated', false, '972577777777', now()),
  ('cccccccc-0000-0000-0000-00000000000c', 'authenticated', 'authenticated', false, null, null),
  ('dddddddd-0000-0000-0000-00000000000d', 'authenticated', 'authenticated', false, null, null);
update public.profiles set is_staff = true, full_name = 'نادين' where id = 'cccccccc-0000-0000-0000-00000000000c';
update public.profiles set is_staff = true, is_manager = true, full_name = 'أحمد'
 where id = 'dddddddd-0000-0000-0000-00000000000d';
insert into public.menu_components values ('zz_t.protein', 'protein', 0, 100),
  ('zz_t.carb', 'smartCarb', 0, 100), ('zz_t.fiber', 'vitalFiber', 0, 100);
insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units) values
  ('zz_t.side', 'جانب', 'Side', 'gram', 'dryStore', 100000000);
insert into public.recipe_lines values ('zz_t.protein', 'zz_t.side', 1000),
  ('zz_t.carb', 'zz_t.side', 1000), ('zz_t.fiber', 'zz_t.side', 1000);

-- ── Welcome: who gets it ─────────────────────────────────────────────────────
do $$
declare a jsonb; b jsonb;
begin
  perform pg_temp.act_as('a2a2a2a2-0000-0000-0000-0000000000a2');
  a := public.claim_member_perks();
  perform pg_temp.ok(a = '{"eligible": false, "reason": "phone_unverified"}', 'unverified: ' || a::text);
  perform pg_temp.ok(not exists (select 1 from public.loyalty_cards), 'no card without a phone');

  perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
  a := public.claim_member_perks();
  perform pg_temp.ok(a ->> 'welcome' = 'ready' and (a -> 'welcome_coupon' ->> 'value')::int = 1500
    and a -> 'welcome_coupon' ->> 'code' like 'WL-%', 'new guest gets the welcome: ' || a::text);
  perform pg_temp.ok((a -> 'card' ->> 'stamps')::int = 1 and (a -> 'card' ->> 'target')::int = 8,
    'card starts with the bonus stamp: ' || a::text);
  b := public.claim_member_perks();
  perform pg_temp.ok(b -> 'welcome_coupon' ->> 'code' = a -> 'welcome_coupon' ->> 'code', 'claim is idempotent');
  perform pg_temp.ok((select count(*) from public.coupons where owner_phone = '972511111111'
    and reward_kind = 'welcome') = 1, 'one welcome per phone');
  perform pg_temp.ok(private.mint_reward('972511111111', 'welcome', 'WL-', 1500, 30, true) is null,
    'the database refuses a second welcome for a phone');
  perform pg_temp.ok((select count(*) from public.loyalty_events e join public.loyalty_cards c on c.id = e.card_id
    where c.phone = '972511111111' and e.kind = 'bonus') = 1, 'one bonus per card');
  perform pg_temp.ok((select first_order_only and max_redemptions = 1 and ends_at > now() + interval '29 days'
    from public.coupons where owner_phone = '972511111111' and reward_kind = 'welcome'),
    'welcome is first-order, single use, 30 days');

  a := public.my_offers();
  perform pg_temp.ok((a -> 'loyalty' ->> 'stamps')::int = 1
    and (a -> 'programs' ->> 'welcome_minor_units')::int = 1500
    and (a -> 'programs' ->> 'stamp_target')::int = 8
    and a -> 'rewards' -> 0 ->> 'kind' = 'welcome', 'my_offers carries it all: ' || a::text);

  -- Ordered before confirming the number: not new.
  perform pg_temp.act_as('a3a3a3a3-0000-0000-0000-0000000000a3');
  perform pg_temp.order_(1);
  a := public.claim_member_perks();
  perform pg_temp.ok(a ->> 'welcome' = 'not_new' and a -> 'welcome_coupon' = 'null'::jsonb,
    'had an order: ' || a::text);
  perform pg_temp.ok((a -> 'card' ->> 'stamps')::int = 1, 'not new still gets a card');

  -- A stranger typing this phone on their own order can't spoil its welcome.
  perform pg_temp.act_as('a4a4a4a4-0000-0000-0000-0000000000a4');
  perform pg_temp.order_(1, '{"customer_phone": "055-555-5555"}');
  perform pg_temp.act_as('a5a5a5a5-0000-0000-0000-0000000000a5');
  a := public.claim_member_perks();
  perform pg_temp.ok(a ->> 'welcome' = 'ready', 'a typed phone elsewhere doesn''t block: ' || a::text);

  -- Program off: no new welcome, and the answer says so.
  perform pg_temp.as_manager($q$select to_jsonb(public.set_offer_settings('{"welcome_minor_units": 0}'))$q$);
  perform pg_temp.act_as('a6a6a6a6-0000-0000-0000-0000000000a6');
  a := public.claim_member_perks();
  perform pg_temp.ok(a ->> 'welcome' = 'off', 'welcome off: ' || a::text);
  perform pg_temp.as_manager($q$select to_jsonb(public.set_offer_settings('{"welcome_minor_units": 1500}'))$q$);
  a := public.claim_member_perks();
  perform pg_temp.ok(a ->> 'welcome' = 'ready', 'back on, still new: ' || a::text);
end $$;

-- ── Welcome: used once, then gone ────────────────────────────────────────────
do $$
declare a jsonb; v_code text;
begin
  perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
  v_code := (select code from public.coupons where owner_phone = '972511111111' and reward_kind = 'welcome');
  a := pg_temp.order_(1, jsonb_build_object('coupon_code', v_code));
  perform pg_temp.ok((a ->> 'discount_minor_units')::int = 1500 and a ->> 'discount_source' = 'coupon',
    'welcome applies: ' || a::text);
  perform pg_temp.ok(public.claim_member_perks() ->> 'welcome' = 'used', 'welcome used');
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(public.my_offers() -> 'rewards') r
    where r ->> 'kind' = 'welcome'), 'used welcome leaves the rewards list');
  perform pg_temp.hand_over(a);
  -- 1 bonus + 1 plate (a coupon-discounted plate was still paid for).
  perform pg_temp.ok((pg_temp.card('972511111111')).stamps = 2, 'welcome plate earns a stamp');
end $$;

-- ── Stamps: earning, once only, the reward, spending it ──────────────────────
do $$
declare a jsonb; v_before public.loyalty_cards; v_reward text;
begin
  perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
  a := pg_temp.order_(3);
  perform pg_temp.hand_over(a);
  perform pg_temp.ok((pg_temp.card('972511111111')).stamps = 5, '3 plates, 3 stamps (Duo/Family plates earn)');
  v_before := pg_temp.card('972511111111');
  perform pg_temp.ok(private.award_stamps((a ->> 'order_id')::uuid) = 0, 'second award is a no-op');
  perform pg_temp.ok((pg_temp.card('972511111111')).stamps = v_before.stamps, 'card unchanged by the replay');
  perform pg_temp.ok((select count(*) from public.loyalty_events where order_id = (a ->> 'order_id')::uuid
    and kind = 'earn') = 1, 'one earn row per order');

  -- 5 + 4 = 9 → one reward, 1 left over.
  a := pg_temp.order_(4);
  perform pg_temp.hand_over(a);
  perform pg_temp.ok((pg_temp.card('972511111111')).stamps = 1
    and (pg_temp.card('972511111111')).rewards_earned = 1
    and (pg_temp.card('972511111111')).lifetime_stamps = 9, 'reward at the target: ' ||
      row_to_json(pg_temp.card('972511111111'))::text);
  select code into v_reward from public.coupons where owner_phone = '972511111111' and reward_kind = 'stamp';
  perform pg_temp.ok(v_reward like 'FR-%' and (select value = (select base_plate_minor_units from public.pricing)
    and not first_order_only and max_redemptions = 1 and ends_at > now() + interval '59 days'
    from public.coupons where code = v_reward), 'free plate is worth one base plate, 60 days');
  perform pg_temp.ok((select sum(e.stamps) from public.loyalty_events e join public.loyalty_cards c
    on c.id = e.card_id where c.phone = '972511111111') = (pg_temp.card('972511111111')).stamps,
    'the card equals its ledger');

  -- The free plate earns nothing, and pays the whole bill.
  a := pg_temp.order_(1, jsonb_build_object('coupon_code', v_reward));
  perform pg_temp.ok((a ->> 'total_minor_units')::int = 0 and a ->> 'status' = 'PENDING',
    'free plate goes straight to the kitchen: ' || a::text);
  perform pg_temp.hand_over(a);
  perform pg_temp.ok((pg_temp.card('972511111111')).stamps = 1, 'the free plate earns no stamp');
end $$;

-- A stamp reward on a 2-plate order: only the paid plate earns.
do $$
declare a jsonb; v_reward uuid;
begin
  perform pg_temp.act_as('a7a7a7a7-0000-0000-0000-0000000000a7');
  perform public.claim_member_perks();
  v_reward := private.mint_reward('972577777777', 'stamp', 'FR-', 4900, 60, false);
  a := pg_temp.order_(2, jsonb_build_object('coupon_code',
    (select code from public.coupons where id = v_reward)));
  perform pg_temp.ok(a ->> 'discount_source' = 'coupon', 'free plate beats Duo: ' || a::text);
  perform pg_temp.hand_over(a);
  perform pg_temp.ok((pg_temp.card('972577777777')).stamps = 2, 'bonus + 1 paid plate');
end $$;

-- Plan-credit plates earn nothing.
do $$
declare a jsonb; v_me text;
begin
  perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
  update public.profiles set is_manager = true where id = 'cccccccc-0000-0000-0000-00000000000c';
  perform public.sell_plan('972566666666', 'week_pack', gen_random_uuid());
  update public.profiles set is_manager = false where id = 'cccccccc-0000-0000-0000-00000000000c';
  perform pg_temp.act_as('a6a6a6a6-0000-0000-0000-0000000000a6');
  a := pg_temp.order_(2);
  perform pg_temp.ok((a ->> 'discount_plates')::int = 2, 'plan pays both plates: ' || a::text);
  perform pg_temp.hand_over(a);
  perform pg_temp.ok((pg_temp.card('972566666666')).stamps = 1, 'plan plates earn nothing (bonus only)');
end $$;

-- Unverified guest: nothing, and no card appears.
do $$
declare a jsonb;
begin
  perform pg_temp.act_as('a2a2a2a2-0000-0000-0000-0000000000a2');
  a := pg_temp.order_(1);
  perform pg_temp.hand_over(a);
  perform pg_temp.ok(not exists (select 1 from public.loyalty_events where order_id = (a ->> 'order_id')::uuid),
    'no stamps without a phone');
end $$;

-- ── Completed is final; cards keep their target ──────────────────────────────
do $$
declare v_id uuid;
begin
  select id into v_id from public.orders where status = 'COMPLETED' limit 1;
  perform set_config('mawzoon.cancelling', 'on', true);
  perform pg_temp.expect_error(format('update public.orders set status = %L where id = %L', 'CANCELLED', v_id),
    'order % cannot go from COMPLETED to CANCELLED');
  perform set_config('mawzoon.cancelling', 'off', true);

  perform pg_temp.as_manager($q$select to_jsonb(public.set_offer_settings('{"stamp_target": 10, "stamp_signup_bonus": 2}'))$q$);
  perform pg_temp.ok((pg_temp.card('972511111111')).target = 8, 'existing card keeps 8');
  perform pg_temp.act_as('a2a2a2a2-0000-0000-0000-0000000000a2');
  update auth.users set phone = '972522222222', phone_confirmed_at = now()
   where id = 'a2a2a2a2-0000-0000-0000-0000000000a2';
  perform public.claim_member_perks();
  perform pg_temp.ok((pg_temp.card('972522222222')).target = 10, 'new card gets 10');
  -- Ordered (and finished) a minute before confirming: the catch-up counts it.
  perform pg_temp.ok((pg_temp.card('972522222222')).stamps = 3, 'bonus 2 + last week''s plate: ' ||
    row_to_json(pg_temp.card('972522222222'))::text);

  perform pg_temp.as_manager($q$select to_jsonb(public.set_offer_settings('{"stamp_target": 0, "stamp_signup_bonus": 0}'))$q$);
  insert into auth.users (id, aud, role, phone, phone_confirmed_at) values
    ('a8a8a8a8-0000-0000-0000-0000000000a8', 'authenticated', 'authenticated', '972588888888', now());
  perform pg_temp.act_as('a8a8a8a8-0000-0000-0000-0000000000a8');
  perform pg_temp.ok(public.claim_member_perks() -> 'card' = 'null'::jsonb, 'program off: no new card');
  perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
  perform pg_temp.hand_over(pg_temp.order_(1));
  perform pg_temp.ok((pg_temp.card('972511111111')).stamps = 2, 'program off: existing card still earns');
  perform pg_temp.as_manager($q$select to_jsonb(public.set_offer_settings('{"stamp_target": 8, "stamp_signup_bonus": 1}'))$q$);
end $$;

-- ── A failed trigger is healed by the catch-up ───────────────────────────────
create function pg_temp.fail_ledger() returns trigger language plpgsql as $$
begin
  if current_setting('zz.fail', true) = 'on' then raise exception 'injected'; end if;
  return new;
end $$;
create trigger zz_fail before insert on public.loyalty_events
  for each row execute function pg_temp.fail_ledger();
do $$
declare a jsonb;
begin
  perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
  a := pg_temp.order_(1);
  perform set_config('zz.fail', 'on', true);
  perform pg_temp.hand_over(a);
  perform set_config('zz.fail', 'off', true);
  perform pg_temp.ok((select status from public.orders where id = (a ->> 'order_id')::uuid) = 'COMPLETED',
    'a ledger failure never blocks handing over');
  perform pg_temp.ok((pg_temp.card('972511111111')).stamps = 2, 'stamp missing after the failure');
  perform private.reconcile_stamps();
  perform pg_temp.ok((select count(*) from public.loyalty_events where order_id = (a ->> 'order_id')::uuid
    and kind = 'earn') = 1 and (pg_temp.card('972511111111')).stamps = 3, 'catch-up awards it once');
  perform private.reconcile_stamps();
  perform pg_temp.ok((pg_temp.card('972511111111')).stamps = 3, 'second catch-up changes nothing');
end $$;
drop trigger zz_fail on public.loyalty_events;

-- ── Hostile guests ───────────────────────────────────────────────────────────
do $$
declare v_other text;
begin
  perform pg_temp.act_as('a5a5a5a5-0000-0000-0000-0000000000a5');
  -- Someone else's free plate is unknown to them.
  select code into v_other from public.coupons where owner_phone = '972511111111' and reward_kind = 'welcome';
  perform pg_temp.ok(pg_temp.order_(1, jsonb_build_object('coupon_code', v_other)) ->> 'detail' = 'unknown',
    'another phone''s reward is unknown');
  set local role authenticated;
  perform pg_temp.expect_error('select * from public.loyalty_cards', 'permission denied for table loyalty_cards');
  perform pg_temp.expect_error('select * from public.audit_log', 'permission denied for table audit_log');
  perform pg_temp.expect_error('select * from public.order_events', 'permission denied for table order_events');
  perform pg_temp.expect_error('select private.award_stamps(gen_random_uuid())', 'permission denied for schema private');
  reset role;
end $$;

-- ── Order timeline ───────────────────────────────────────────────────────────
do $$
declare a jsonb; v_id uuid;
begin
  perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
  a := pg_temp.order_(1);
  v_id := (a ->> 'order_id')::uuid;
  perform pg_temp.hand_over(a);
  perform pg_temp.ok((select string_agg(coalesce(to_status::text, kind), ',' order by id)
    from public.order_events where order_id = v_id)
    = 'AWAITING_PAYMENT,PENDING,paid,ACCEPTED,ASSEMBLING,READY,COMPLETED', 'every step recorded: ' ||
      (select string_agg(coalesce(to_status::text, kind), ',' order by id) from public.order_events where order_id = v_id));
  perform pg_temp.ok((select actor from public.order_events where order_id = v_id and kind = 'paid')
    = 'cccccccc-0000-0000-0000-00000000000c', 'the cashier is on the payment');
  perform pg_temp.ok((select actor from public.order_events where order_id = v_id and kind = 'placed')
    = 'a1a1a1a1-0000-0000-0000-0000000000a1', 'the guest placed it');
end $$;

-- ── Activity log ─────────────────────────────────────────────────────────────
do $$
declare v_n bigint; a jsonb;
begin
  perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
  -- The orders above drew from this line, so read where it stands.
  select stock_minor_units into v_n from public.raw_ingredients where id = 'zz_t.side';
  perform public.adjust_stock('zz_t.side', 500);
  perform pg_temp.ok((select action = 'delivery' and actor = 'cccccccc-0000-0000-0000-00000000000c'
    and changes -> 'stock_minor_units' = jsonb_build_array(v_n, v_n + 500)
    from public.audit_log where target = 'zz_t.side' order by id desc limit 1), 'delivery logged with old -> new');
  v_n := v_n + 500;
  perform public.adjust_stock('zz_t.side', -200);
  perform pg_temp.ok((select action from public.audit_log order by id desc limit 1) = 'write_off', 'write-off logged');
  perform public.set_stock_count('zz_t.side', 42);
  perform pg_temp.ok((select action = 'count' and changes -> 'stock_minor_units' = jsonb_build_array(v_n - 200, 42)
    from public.audit_log order by id desc limit 1), 'count logged with old -> new');

  set local role authenticated;
  perform pg_temp.expect_error($q$update public.raw_ingredients set stock_minor_units = 1 where id = 'zz_t.side'$q$,
    'permission denied for table raw_ingredients');
  update public.raw_ingredients set shelf_life_days = 3 where id = 'zz_t.side';
  insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units)
  values ('zz_t.sneak', 'خفي', 'Sneak', 'gram', 'dryStore', 99999);
  perform pg_temp.expect_error('truncate public.raw_ingredients', 'permission denied for table raw_ingredients');
  reset role;
  perform pg_temp.ok(exists (select 1 from public.audit_log where target = 'zz_t.sneak'
    and changes -> 'stock_minor_units' = '[null, 99999]'::jsonb), 'stock on a new ingredient is logged');
  perform pg_temp.expect_error($q$select public.set_stock_count('zz_t.side', -5)$q$, 'invalid_amount');
  perform pg_temp.ok(exists (select 1 from public.audit_log where target = 'zz_t.side'
    and changes -> 'shelf_life_days' = '[null, 3]'::jsonb and area = 'stock'), 'staff edit of an ingredient logged');

  update public.raw_ingredients set stock_minor_units = 1000000 where id = 'zz_t.side';
  select count(*) into v_n from public.audit_log;
  perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
  a := pg_temp.order_(2);
  perform pg_temp.ok((select count(*) from public.audit_log) = v_n, 'an order''s stock draw is not logged');

  perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
  perform public.cancel_order((a ->> 'order_id')::uuid);
  perform pg_temp.ok((select area = 'orders' and action = 'cancel' and target = (a ->> 'order_number')
    from public.audit_log order by id desc limit 1), 'staff cancel logged');

  a := pg_temp.order_(1);
  select count(*) into v_n from public.audit_log;
  perform private.cancel_orders(array[(a ->> 'order_id')::uuid], 'expired');
  perform pg_temp.ok((select count(*) from public.audit_log) = v_n, 'the unpaid timer is not logged');

  perform pg_temp.as_manager($q$select to_jsonb(public.upsert_coupon('{"code": "ZZIFTAR", "kind": "percent", "value": 2000}'))$q$);
  perform pg_temp.ok((select area = 'offers' and target = 'ZZIFTAR' and changes -> 'value' = '[null, 2000]'::jsonb
    from public.audit_log order by id desc limit 1), 'manager coupon logged');
  perform pg_temp.as_manager($q$select to_jsonb(public.set_offer_settings('{"welcome_minor_units": 1000, "duo_minor_units": 8900}'))$q$);
  perform pg_temp.ok((select changes = '{"welcome_minor_units": [1500, 1000]}'::jsonb
    from public.audit_log order by id desc limit 1), 'only the changed setting is logged');
  perform pg_temp.as_manager($q$select to_jsonb(public.set_offer_settings('{"welcome_minor_units": 1500}'))$q$);
  update public.profiles set is_manager = true where id = 'cccccccc-0000-0000-0000-00000000000c';
  perform pg_temp.ok((select area = 'staff' and changes = '{"is_manager": [false, true]}'::jsonb
    from public.audit_log order by id desc limit 1), 'promotion to manager logged');
  update public.profiles set is_manager = false where id = 'cccccccc-0000-0000-0000-00000000000c';

  perform pg_temp.ok(not exists (select 1 from public.audit_log where changes ?| array['owner_phone',
    'customer_phone', 'customer_name', 'delivery_address', 'phone', 'full_name']), 'no personal data in the log');
  perform pg_temp.ok(not exists (select 1 from public.audit_log where area = 'offers'
    and (target like 'WL-%' or target like 'FR-%' or target like 'RW-%' or target like 'MZ-%')),
    'system-made coupons are not logged');
end $$;

-- ── The office: managers only ────────────────────────────────────────────────
do $$
declare
  v_fn text;
begin
  foreach v_fn in array array[
    'select public.office_summary(current_date, current_date)',
    'select public.office_funnel(current_date, current_date)',
    'select public.office_orders(current_date, current_date)',
    'select public.office_order(gen_random_uuid())',
    'select public.office_customers()',
    'select public.office_activity()'] loop
    perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
    perform pg_temp.expect_error(v_fn, 'manager only');
    perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
    perform pg_temp.expect_error(v_fn, 'manager only');
  end loop;
  set local role anon;
  perform pg_temp.expect_error('select public.office_summary(current_date, current_date)',
    'permission denied for function office_summary');
  reset role;
end $$;

do $$
declare
  v_today date := (now() at time zone 'Asia/Jerusalem')::date;
  a jsonb; v_id uuid; v_num bigint;
begin
  a := pg_temp.as_manager(format('select public.office_summary(%L, %L)', v_today, v_today));
  perform pg_temp.ok((a -> 'current' ->> 'collected_minor_units')::bigint = (select sum(total_price_minor_units)
    from public.orders where paid_at is not null and status <> 'CANCELLED'
      and (paid_at at time zone 'Asia/Jerusalem')::date = v_today), 'collected = paid, not cancelled: ' || a::text);
  perform pg_temp.ok((a -> 'current' ->> 'unpaid_orders')::int = (select count(*) from public.orders
    where paid_at is null and status <> 'CANCELLED'), 'unpaid counted apart');
  perform pg_temp.ok(jsonb_array_length(a -> 'by_hour') = 24 and (select sum(x::int) from
    jsonb_array_elements_text(a -> 'by_hour') x) = (select count(*) from public.orders where status <> 'CANCELLED'),
    'by_hour: 24 slots covering every live order');
  perform pg_temp.ok((a -> 'discounts' ->> 'welcome')::int = 1500 and (a -> 'discounts' ->> 'stamp')::int > 0
    and (a -> 'discounts' ->> 'credit') is not null, 'discounts split by kind: ' || (a -> 'discounts')::text);
  perform pg_temp.ok((a -> 'welcome' ->> 'redeemed')::int = 1 and (a -> 'welcome' ->> 'ordered_again')::int = 1,
    'welcome cohort: ' || (a -> 'welcome')::text);
  perform pg_temp.ok((a -> 'current' ->> 'returning_customers')::int >= 1
    and (a -> 'current' ->> 'new_customers')::int = (a -> 'current' ->> 'customers')::int,
    'everyone is new today, some came back: ' || (a -> 'current')::text);
  perform pg_temp.ok((a -> 'previous' ->> 'collected_orders')::int = 0, 'last week was empty');
  perform pg_temp.ok((a -> 'cancelled' ->> 'orders')::int >= 1 and (a -> 'cancelled' ->> 'expired_orders')::int = 1,
    'cancels split from expiries: ' || (a -> 'cancelled')::text);
  perform pg_temp.expect_error(format('select pg_temp.as_manager(%L)',
    format('select public.office_summary(%L, %L)', v_today, v_today - 1)), 'invalid_range');

  a := pg_temp.as_manager(format('select public.office_orders(%L, %L, %L, null, null, 2)', v_today, v_today, 'all'));
  perform pg_temp.ok(jsonb_array_length(a -> 'rows') = 2 and (a ->> 'next_before')::bigint
    = (a -> 'rows' -> 1 ->> 'order_number')::bigint, 'page of 2 with a cursor');
  v_num := (a ->> 'next_before')::bigint;
  a := pg_temp.as_manager(format('select public.office_orders(%L, %L, %L, null, %s, 100)', v_today, v_today, 'all', v_num));
  perform pg_temp.ok((select bool_and((r ->> 'order_number')::bigint < v_num) from jsonb_array_elements(a -> 'rows') r),
    'next page is older');
  a := pg_temp.as_manager(format('select public.office_orders(%L, %L, %L, %L)', v_today, v_today, 'completed', '11'));
  perform pg_temp.ok(jsonb_array_length(a -> 'rows') > 0 and (select bool_and(r ->> 'phone_tail' = '11'
    and r ->> 'status' = 'COMPLETED') from jsonb_array_elements(a -> 'rows') r), 'search by phone tail');
  perform pg_temp.ok(position('511111111' in a::text) = 0, 'the full phone never leaves the server');
  perform pg_temp.ok(jsonb_array_length(pg_temp.as_manager(format('select public.office_orders(%L, %L, %L, %L)',
    v_today, v_today, 'all', '1111')) -> 'rows') = 0, 'a 4-digit phone search finds nothing');
  perform pg_temp.expect_error(format('select pg_temp.as_manager(%L)',
    format('select public.office_orders(%L, %L, %L)', v_today, v_today, 'everything')), 'invalid_status');

  v_id := (a -> 'rows' -> 0 ->> 'id')::uuid;
  a := pg_temp.as_manager(format('select public.office_order(%L)', v_id));
  perform pg_temp.ok(jsonb_array_length(a -> 'events') = 7 and a -> 'payments' -> 0 ->> 'staff_name' = 'نادين'
    and jsonb_array_length(a -> 'plates') >= 1 and position('511111111' in a::text) = 0,
    'one order with timeline and cashier: ' || a::text);

  a := pg_temp.as_manager('select public.office_customers(''spend'')');
  perform pg_temp.ok((select bool_and(true) from jsonb_array_elements(a) r) and jsonb_array_length(a) >= 5
    and (a -> 0 ->> 'spent_minor_units')::bigint >= (a -> 1 ->> 'spent_minor_units')::bigint, 'customers by spend');
  perform pg_temp.ok(exists (select 1 from jsonb_array_elements(a) r where r ->> 'phone_tail' = '11'
    and (r -> 'stamps' ->> 'target')::int = 8), 'customer row carries the card');
  perform pg_temp.ok(jsonb_array_length(pg_temp.as_manager('select public.office_customers(''away'')')) = 0,
    'nobody is away yet');

  a := pg_temp.as_manager('select public.office_activity(''stock'', null, 2)');
  perform pg_temp.ok(jsonb_array_length(a -> 'rows') = 2 and a -> 'rows' -> 0 ->> 'actor_name' is not null
    and (select bool_and(r ->> 'area' = 'stock') from jsonb_array_elements(a -> 'rows') r), 'activity filtered');
  perform pg_temp.expect_error('select pg_temp.as_manager(''select public.office_activity(''''nope'''')'')', 'invalid_area');

  insert into public.app_events (anon_id, event) values
    ('a1a1a1a1-0000-0000-0000-0000000000a1', 'app_open'), ('a1a1a1a1-0000-0000-0000-0000000000a1', 'app_open'),
    ('a5a5a5a5-0000-0000-0000-0000000000a5', 'app_open'), ('a1a1a1a1-0000-0000-0000-0000000000a1', 'order_placed');
  a := pg_temp.as_manager(format('select public.office_funnel(%L, %L)', v_today, v_today));
  perform pg_temp.ok((a ->> 'app_open')::int = 2 and (a ->> 'order_placed')::int = 1, 'funnel counts people: ' || a::text);
end $$;

-- ── Morning prep ─────────────────────────────────────────────────────────────
do $$
declare a jsonb; v_today date := (now() at time zone 'Asia/Jerusalem')::date;
begin
  perform pg_temp.act_as('a1a1a1a1-0000-0000-0000-0000000000a1');
  perform pg_temp.expect_error('select public.prep_forecast()', 'staff only');
  perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
  a := public.prep_forecast();
  perform pg_temp.ok(a = '{"days": 0, "enough_history": false}', 'no history: ' || a::text);
  -- Move three orders to the last three same weekdays.
  update public.orders o set created_at = x.at from (
    select id, now() - make_interval(days => 7 * row_number() over (order by order_number)::int) as at
      from public.orders where status = 'COMPLETED' order by order_number limit 3) x
   where o.id = x.id;
  a := public.prep_forecast();
  perform pg_temp.ok((a ->> 'enough_history')::boolean and (a ->> 'days')::int = 3
    and (a -> 'items' -> 0 ->> 'average_minor_units')::bigint = (select round(sum(d.amount_minor_units) / 3)::bigint
      from public.order_draws d join public.orders o on o.id = d.order_id
     where d.ingredient_id = 'zz_t.side' and o.created_at < now() - interval '6 days'),
    'average of 3 days: ' || a::text);
end $$;

select 'module15 ok';
rollback;
