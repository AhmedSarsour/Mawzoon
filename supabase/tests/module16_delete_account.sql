-- Module 16: delete_my_account. A member with orders, stamps, rewards, a referral code and a
-- plan deletes; a bystander, staff, a busy guest and an anonymous guest around them; then the
-- same phone rejoins. Always rolls back.
-- Run: psql "$DB_URL" -X -q -v ON_ERROR_STOP=1 -f supabase/tests/module16_delete_account.sql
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

create function pg_temp.order_(p_extra jsonb default '{}') returns jsonb language sql as $$
  select public.place_order(jsonb_build_object(
    'order_type', 'PICKUP', 'payment_method', 'counter',
    'plates', jsonb_build_array(jsonb_build_object('volume', 'STANDARD', 'protein_id', 'zz_t.protein',
        'carb_id', 'zz_t.carb', 'fiber_id', 'zz_t.fiber', 'title', 'طبقي',
        'nutrition', jsonb_build_object('calories', 550, 'protein_g', 45, 'carbs_g', 50, 'fats_g', 15))),
    'customer_name', 'دانة', 'note', 'بدون بصل') || p_extra,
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

-- d deletes, b is a bystander, f is d's referred friend, w has an order in the kitchen,
-- r is owed a refund, g is anonymous, cashier is staff, boss is the manager.
insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('d1d1d1d1-0000-0000-0000-0000000000d1', 'authenticated', 'authenticated', false, '972521111111', now()),
  ('b1b1b1b1-0000-0000-0000-0000000000b1', 'authenticated', 'authenticated', false, '972523333333', now()),
  ('f1f1f1f1-0000-0000-0000-0000000000f1', 'authenticated', 'authenticated', false, '972522222222', now()),
  ('e1e1e1e1-0000-0000-0000-0000000000e1', 'authenticated', 'authenticated', false, '972524444444', now()),
  ('a9a9a9a9-0000-0000-0000-0000000000a9', 'authenticated', 'authenticated', false, '972525555555', now()),
  ('99999999-0000-0000-0000-000000000099', 'authenticated', 'authenticated', true, null, null),
  ('cccccccc-0000-0000-0000-00000000000c', 'authenticated', 'authenticated', false, null, null),
  ('dddddddd-0000-0000-0000-00000000000d', 'authenticated', 'authenticated', false, null, null);
update public.profiles set is_staff = true where id = 'cccccccc-0000-0000-0000-00000000000c';
update public.profiles set is_staff = true, is_manager = true where id = 'dddddddd-0000-0000-0000-00000000000d';
insert into public.menu_components values ('zz_t.protein', 'protein', 0, 100),
  ('zz_t.carb', 'smartCarb', 0, 100), ('zz_t.fiber', 'vitalFiber', 0, 100);
insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units) values
  ('zz_t.side', 'جانب', 'Side', 'gram', 'dryStore', 100000000);
insert into public.recipe_lines values ('zz_t.protein', 'zz_t.side', 1000),
  ('zz_t.carb', 'zz_t.side', 1000), ('zz_t.fiber', 'zz_t.side', 1000);
insert into public.coupons (code, kind, value) values ('ONCE', 'fixed', 100);
create temp table t_before (orders integer, total bigint, sales bigint);

-- ── d builds a full history ──────────────────────────────────────────────────
do $$
declare a jsonb; v_code text;
begin
  perform pg_temp.act_as('d1d1d1d1-0000-0000-0000-0000000000d1');
  a := public.claim_member_perks();
  perform pg_temp.ok(a ->> 'welcome' = 'ready' and (a -> 'card' ->> 'stamps')::int = 1, 'd starts: ' || a::text);
  perform pg_temp.hand_over(pg_temp.order_(jsonb_build_object('coupon_code', a -> 'welcome_coupon' ->> 'code')));
  perform pg_temp.hand_over(pg_temp.order_('{"coupon_code":"ONCE"}'));
  -- d used the welcome under an older number, before changing phones.
  update public.coupon_redemptions set phone = '972529999999' where coupon_id = (select id
    from public.coupons where reward_kind = 'welcome' and owner_phone = '972521111111');
  insert into public.app_events (event) values ('app_open'), ('order_tapped');
  v_code := public.my_referral() ->> 'code';
  perform pg_temp.ok(v_code like 'MZ-%', 'd has a referral code');
  -- f uses d's code; f's finished order mints d an (unused) reward.
  perform pg_temp.act_as('f1f1f1f1-0000-0000-0000-0000000000f1');
  perform pg_temp.hand_over(pg_temp.order_(jsonb_build_object('coupon_code', v_code)));
  perform pg_temp.ok(exists (select 1 from public.coupons where owner_phone = '972521111111'
    and reward_kind = 'referral'), 'd earned a referral reward');
  -- d buys a plate pack from the cashier.
  perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
  perform public.sell_plan('0521111111', 'week_pack', gen_random_uuid());
  -- A cancelled delivery order still holds a phone and an address.
  update public.pricing set delivery_enabled = true, card_payment_enabled = true;
  perform pg_temp.act_as('d1d1d1d1-0000-0000-0000-0000000000d1');
  a := pg_temp.order_('{"order_type":"DELIVERY","payment_method":"card",'
    '"customer_phone":"052-111-1111","delivery_address":"شارع الجليل 12، الناصرة"}');
  perform private.cancel_orders(array[(a ->> 'order_id')::uuid], 'guest');
  -- b: a bystander with their own card and order.
  perform pg_temp.act_as('b1b1b1b1-0000-0000-0000-0000000000b1');
  perform public.claim_member_perks();
  perform pg_temp.hand_over(pg_temp.order_());
end $$;

create temp table t_ids as select
  (select idempotency_key from public.orders where customer_id = 'd1d1d1d1-0000-0000-0000-0000000000d1'
    order by order_number limit 1) as idem,
  (select id from public.orders where customer_id = 'd1d1d1d1-0000-0000-0000-0000000000d1'
    order by order_number limit 1) as order_id,
  (select id from public.plan_sales where customer_id = 'd1d1d1d1-0000-0000-0000-0000000000d1') as sale_id;

insert into t_before select count(*), sum(total_price_minor_units),
  (select sum(amount_minor_units) from public.plan_sales
    where customer_id = 'd1d1d1d1-0000-0000-0000-0000000000d1')
  from public.orders where customer_id = 'd1d1d1d1-0000-0000-0000-0000000000d1';

-- ── Who is refused, and refused without touching anything ───────────────────
do $$
declare a jsonb;
begin
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.expect_error('select public.delete_my_account()', 'not_signed_in');
  perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
  perform pg_temp.expect_error('select public.delete_my_account()', 'staff_account');
  perform pg_temp.act_as('dddddddd-0000-0000-0000-00000000000d');
  perform pg_temp.expect_error('select public.delete_my_account()', 'staff_account');
  -- w's order is still in the kitchen.
  perform pg_temp.act_as('e1e1e1e1-0000-0000-0000-0000000000e1');
  a := pg_temp.order_();
  perform pg_temp.expect_error('select public.delete_my_account()', 'active_order');
  perform pg_temp.ok((select customer_name from public.orders where id = (a ->> 'order_id')::uuid) = 'دانة',
    'refused delete changed nothing');
  -- r is owed money back.
  perform pg_temp.act_as('a9a9a9a9-0000-0000-0000-0000000000a9');
  a := pg_temp.order_();
  perform pg_temp.hand_over(a);
  insert into public.payments (order_id, method, provider, provider_txn_id, amount_minor_units, currency, status)
  values ((a ->> 'order_id')::uuid, 'card', 'test', 'r-1', 100, 'ILS', 'needs_refund');
  perform pg_temp.expect_error('select public.delete_my_account()', 'refund_pending');
end $$;

-- ── d deletes ────────────────────────────────────────────────────────────────
do $$
declare
  v_d uuid := 'd1d1d1d1-0000-0000-0000-0000000000d1';
  v_mark text := private.phone_mark('972521111111');
  b record;
begin
  select * into b from t_before;
  -- As if d once worked a shift: d's mark on b's order timeline is the owner's history.
  insert into public.order_events (order_id, kind, actor) select id, 'paid', v_d from public.orders
   where customer_id = 'b1b1b1b1-0000-0000-0000-0000000000b1';
  perform pg_temp.act_as(v_d);
  perform pg_temp.ok(public.delete_my_account() = '{"ok": true}', 'd deleted');

  perform pg_temp.ok(not exists (select 1 from auth.users where id = v_d), 'auth row gone');
  perform pg_temp.ok(not exists (select 1 from public.profiles where id = v_d), 'profile gone');
  perform pg_temp.ok(not exists (select 1 from public.app_events where anon_id = v_d), 'events gone');
  perform pg_temp.ok(not exists (select 1 from public.orders where customer_id = v_d), 'no order points at d');
  perform pg_temp.ok((select count(*) = b.orders and sum(total_price_minor_units) = b.total
      and bool_and(customer_name is null and customer_phone is null and delivery_address is null
                   and note is null)
    from public.orders where erased_at is not null), 'receipts kept, totals same, details wiped');
  perform pg_temp.ok((select sum(amount_minor_units) from public.plan_sales where customer_id is null) = b.sales,
    'plan sale amount kept');
  perform pg_temp.ok(not exists (select 1 from public.subscriptions where customer_id = v_d)
    and not exists (select 1 from public.credit_lots where customer_id = v_d), 'plan unlinked');
  perform pg_temp.ok(not exists (select 1 from public.loyalty_cards where phone = '972521111111'),
    'card gone');
  perform pg_temp.ok(not exists (select 1 from public.coupons where owner_phone = '972521111111')
    and not exists (select 1 from public.coupon_redemptions where phone = '972521111111'),
    'phone gone from coupons and redemptions');
  perform pg_temp.ok((select not active from public.coupons where reward_kind = 'referral'
    and owner_phone = v_mark), 'unused reward kept dead');
  perform pg_temp.ok((select count(*) from public.coupon_redemptions where phone = v_mark) = 1
    and (select count(*) from public.coupon_redemptions where phone = private.phone_mark('972529999999')) = 1
    and not exists (select 1 from public.coupon_redemptions where phone = '972529999999'),
    'used coupons counted under the hash, old number too');
  perform pg_temp.ok(v_mark <> 'erased:' || encode(sha256(convert_to('972521111111', 'UTF8')), 'hex'),
    'the hash is keyed, not a plain sha256 anyone can brute-force');
  perform pg_temp.ok((select not active from public.coupons where reward_kind = 'welcome'
    and owner_phone = v_mark), 'used welcome kept, dead');
  perform pg_temp.ok((select referrer_id is null and not active and owner_phone = v_mark
    from public.coupons where code like 'MZ-%'), 'referral code dead');
  perform pg_temp.ok(not exists (select 1 from public.order_events e join public.orders o on o.id = e.order_id
    where e.actor = v_d and o.erased_at is not null), 'own timeline unlinked');
  perform pg_temp.ok(exists (select 1 from public.order_events e join public.orders o on o.id = e.order_id
    where e.actor = v_d and o.customer_id = 'b1b1b1b1-0000-0000-0000-0000000000b1'),
    'what d did on others'' orders stays');
  perform pg_temp.ok((private.office_metrics(tstzrange(now() - interval '1 day', now() + interval '1 day'))
      ->> 'customers')::int = (select count(distinct customer_id) from public.orders
        where status <> 'CANCELLED' and customer_id is not null), 'erased orders are not an extra customer');
  perform pg_temp.ok(exists (select 1 from private.erased_phones where mark = v_mark), 'hash kept');
  -- A tap that lands twice: already gone, still fine.
  perform pg_temp.ok(public.delete_my_account() = '{"ok": true}', 'second call is harmless');

  -- Bystanders untouched.
  perform pg_temp.ok((select stamps from public.loyalty_cards where phone = '972523333333') = 2,
    'b keeps stamps');
  perform pg_temp.ok((select count(*) from public.orders
    where customer_id = 'b1b1b1b1-0000-0000-0000-0000000000b1') = 1, 'b keeps orders');
  perform pg_temp.ok(exists (select 1 from public.coupon_redemptions where phone = '972522222222'),
    'f keeps their redemption');
  perform pg_temp.act_as('dddddddd-0000-0000-0000-00000000000d');
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(public.office_customers()) c
    where c ->> 'name' is null and c ->> 'key_kind' = 'account'), 'office lists no blank customer');
  perform pg_temp.expect_error(format('select public.refund_plan_sale(%L)', (select sale_id from t_ids)),
    'customer_erased');
  -- A stranger holding d's old ids gets nothing back.
  perform pg_temp.act_as('b1b1b1b1-0000-0000-0000-0000000000b1');
  perform pg_temp.expect_error(format('select public.cancel_order(%L)', (select order_id from t_ids)),
    'not_found');
  perform pg_temp.act_as('a9a9a9a9-0000-0000-0000-0000000000a9');
  perform pg_temp.ok((public.place_order(jsonb_build_object('order_type', 'PICKUP', 'payment_method', 'counter',
      'plates', jsonb_build_array(jsonb_build_object('volume', 'STANDARD', 'protein_id', 'zz_t.protein',
        'carb_id', 'zz_t.carb', 'fiber_id', 'zz_t.fiber', 'title', 'طبقي',
        'nutrition', jsonb_build_object('calories', 550, 'protein_g', 45, 'carbs_g', 50, 'fats_g', 15)))),
      (select idem from t_ids), (select catalogue_fingerprint from public.pricing)) ->> 'order_id')::uuid
    <> (select order_id from t_ids), 'old idempotency key no longer replays d''s order');
end $$;

-- ── The web path: the manager erases f by phone ─────────────────────────────
do $$
begin
  perform pg_temp.act_as('cccccccc-0000-0000-0000-00000000000c');
  perform pg_temp.expect_error($q$select public.erase_customer('052-222-2222')$q$, 'manager_only');
  perform pg_temp.act_as('f1f1f1f1-0000-0000-0000-0000000000f1');
  perform pg_temp.expect_error($q$select public.erase_customer('052-222-2222')$q$, 'manager_only');
  perform pg_temp.act_as('dddddddd-0000-0000-0000-00000000000d');
  perform pg_temp.expect_error($q$select public.erase_customer('050-000-0000')$q$, 'not_found');
  -- Typed the local way; stored the international way.
  perform pg_temp.ok((select (a ->> 'preview')::boolean and (a ->> 'orders')::int = 1
    from (select public.erase_customer('052-222-2222') a) x)
    and exists (select 1 from auth.users where id = 'f1f1f1f1-0000-0000-0000-0000000000f1'),
    'first call only previews');
  perform pg_temp.ok(public.erase_customer('052-222-2222', true) = '{"ok": true}', 'manager erases f');
  perform pg_temp.ok(not exists (select 1 from auth.users where id = 'f1f1f1f1-0000-0000-0000-0000000000f1'),
    'f gone');
  perform pg_temp.ok((select actor = 'dddddddd-0000-0000-0000-00000000000d' and changes = '{}'
      and target not like '%522222222%'
    from public.audit_log where action = 'erase_customer'), 'logged by the manager, phone not in full');
  -- The manager can't erase staff this way either.
  update auth.users set phone = '972527777777', phone_confirmed_at = now()
   where id = 'cccccccc-0000-0000-0000-00000000000c';
  perform pg_temp.expect_error($q$select public.erase_customer('0527777777', true)$q$, 'staff_account');
end $$;

-- ── The same phone rejoins ───────────────────────────────────────────────────
insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('d2d2d2d2-0000-0000-0000-0000000000d2', 'authenticated', 'authenticated', false, '972521111111', now());
do $$
declare a jsonb; v_b_code text;
begin
  perform pg_temp.act_as('b1b1b1b1-0000-0000-0000-0000000000b1');
  v_b_code := public.my_referral() ->> 'code';
  perform pg_temp.act_as('d2d2d2d2-0000-0000-0000-0000000000d2');
  a := public.claim_member_perks();
  perform pg_temp.ok(a ->> 'welcome' = 'not_new', 'no second welcome: ' || a::text);
  perform pg_temp.ok((a -> 'card' ->> 'stamps')::int = 0, 'no second sign-up stamp: ' || a::text);
  -- place_order answers a refused coupon rather than raising.
  a := pg_temp.order_('{"coupon_code":"ONCE"}');
  perform pg_temp.ok(a ->> 'detail' = 'already_used', 'per-phone limit survives: ' || a::text);
  a := pg_temp.order_(jsonb_build_object('coupon_code', v_b_code));
  perform pg_temp.ok(a ->> 'detail' = 'not_first_order', 'not a first order: ' || a::text);
  perform pg_temp.ok(jsonb_array_length(coalesce(public.my_offers() -> 'rewards', '[]')) = 0,
    'no old rewards come back');
  -- Nobody can use the dead referral code (f2 is a new friend with no open order).
  insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
    ('f2f2f2f2-0000-0000-0000-0000000000f2', 'authenticated', 'authenticated', false, '972526666666', now());
  perform pg_temp.act_as('f2f2f2f2-0000-0000-0000-0000000000f2');
  a := pg_temp.order_(jsonb_build_object('coupon_code',
    (select code from public.coupons where code like 'MZ-%' and referrer_id is null)));
  perform pg_temp.ok(a ->> 'detail' = 'unknown', 'dead referral code: ' || a::text);
  -- The referral cap still counts the reward d earned this month before deleting.
  update public.offer_settings set referral_monthly_cap = 1;
  perform pg_temp.act_as('d2d2d2d2-0000-0000-0000-0000000000d2');
  perform pg_temp.hand_over(pg_temp.order_());
  v_b_code := public.my_referral() ->> 'code';
  insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
    ('f3f3f3f3-0000-0000-0000-0000000000f3', 'authenticated', 'authenticated', false, '972528888888', now());
  perform pg_temp.act_as('f3f3f3f3-0000-0000-0000-0000000000f3');
  a := pg_temp.order_(jsonb_build_object('coupon_code', v_b_code));
  perform pg_temp.hand_over(a);
  perform pg_temp.ok(not exists (select 1 from public.coupons
    where reward_for_order = (a ->> 'order_id')::uuid), 'rejoining doesn''t reset the referral cap');
end $$;

-- ── After 7 years the hash goes everywhere ────────────────────────────────────
do $$
declare v_mark text := private.phone_mark('972521111111');
begin
  update private.erased_phones set erased_at = now() - interval '8 years' where mark = v_mark;
  perform pg_temp.ok(private.trim_erased_phones() = 1, 'one hash trimmed');
  perform pg_temp.ok(not exists (select 1 from private.erased_phones where mark = v_mark)
    and not exists (select 1 from public.coupons where owner_phone = v_mark)
    and not exists (select 1 from public.coupon_redemptions where phone = v_mark),
    'hash gone from all three places');
  perform pg_temp.ok(private.trim_erased_phones() = 0, 'nothing younger is trimmed');
end $$;

-- ── Through the real roles ───────────────────────────────────────────────────
do $$
declare a jsonb;
begin
  perform pg_temp.act_as('99999999-0000-0000-0000-000000000099');
  a := pg_temp.order_();
  perform pg_temp.hand_over(a);
end $$;
select pg_temp.act_as('99999999-0000-0000-0000-000000000099');
set local role authenticated;
select pg_temp.ok(public.delete_my_account() = '{"ok": true}', 'anonymous guest deletes as authenticated');
select pg_temp.expect_error($q$select private.phone_mark('972521111111')$q$, 'permission denied%');
select pg_temp.expect_error('select * from private.erased_phones', 'permission denied%');
reset role;
select pg_temp.ok(not exists (select 1 from auth.users where id = '99999999-0000-0000-0000-000000000099')
  and exists (select 1 from public.orders where erased_at is not null and customer_id is null
    and order_number = (select max(order_number) from public.orders where erased_at is not null)),
  'anonymous guest gone, order kept');
set local role anon;
select pg_temp.expect_error('select public.delete_my_account()', 'permission denied%');
reset role;

rollback;
