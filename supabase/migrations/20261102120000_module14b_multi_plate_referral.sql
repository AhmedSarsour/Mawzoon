-- Module 14b: several plates per order (Duo/Family priced by count), one plan plate per
-- plate across lots, and referral codes with a reward once the friend has their food.
-- place_order, cancel_orders, my_offers and coupon_refusal are replaced with full bodies.

-- ── Settings: one row, tunable without an app release ────────────────────────
create table if not exists public.offer_settings (
  id boolean primary key default true check (id),
  duo_minor_units integer not null check (duo_minor_units > 0),
  family_minor_units integer not null check (family_minor_units > 0),
  max_plates integer not null check (max_plates between 1 and 10),
  referral_friend_minor_units integer not null check (referral_friend_minor_units > 0),
  referral_reward_minor_units integer not null check (referral_reward_minor_units > 0),
  referral_reward_days integer not null check (referral_reward_days between 1 and 366),
  referral_monthly_cap integer not null check (referral_monthly_cap >= 0)
);
insert into public.offer_settings (duo_minor_units, family_minor_units, max_plates,
  referral_friend_minor_units, referral_reward_minor_units, referral_reward_days, referral_monthly_cap)
values (8900, 17500, 4, 1500, 1500, 60, 10)
on conflict (id) do nothing;

alter table public.offer_settings enable row level security;
revoke all on public.offer_settings from anon, authenticated;
grant select on public.offer_settings to authenticated;
drop policy if exists "staff: read" on public.offer_settings;
create policy "staff: read" on public.offer_settings for select to authenticated
  using (public.is_staff());

alter table public.orders
  add column if not exists discount_plates integer not null default 0 check (discount_plates >= 0),
  drop constraint if exists orders_discount_source_check,
  add constraint orders_discount_source_check
    check (discount_source in ('none', 'member', 'coupon', 'credit', 'bundle'));

-- A referral code belongs to its referrer; a reward belongs to one verified phone and is
-- minted once per friend's order.
alter table public.coupons
  add column if not exists referrer_id uuid references public.profiles (id),
  add column if not exists owner_phone text,
  add column if not exists reward_for_order uuid unique references public.orders (id);
create unique index if not exists coupons_one_code_per_referrer
  on public.coupons (referrer_id) where referrer_id is not null;
create index if not exists coupons_owner_phone
  on public.coupons (owner_phone) where owner_phone is not null;

-- A 2-plate order can spend from 2 lots, so a spend (and its return) is unique per lot.
drop index if exists public.credit_events_once_per_order;
create unique index if not exists credit_events_once_per_order_lot
  on public.credit_events (order_id, lot_id, reason) where order_id is not null;

-- Module 14's spendable lots, with id breaking ties so two calls in one order agree.
create or replace function private.spendable_lots(p_uid uuid)
returns setof public.credit_lots language sql stable set search_path = '' as $$
  select l.* from public.credit_lots l
    left join public.subscriptions s on s.id = l.subscription_id
   where l.customer_id = p_uid and l.plates_left > 0 and l.expires_at > now()
     and (s.id is null or s.paused_until is null or s.paused_until <= now())
   order by l.expires_at, l.created_at, l.id;
$$;

-- ── The one discount, for a whole order ──────────────────────────────────────
-- Mirrors Dart's bestOrderDiscount (generated parity: module14b_offer_parity.sql).
-- Ties go to what costs the guest nothing to give up: bundle, card, coupon, then plates.
-- At most 10 plates: the sort and sums are O(n log n), n <= 10.
create or replace function private.best_order_discount(p_plates integer[], p_base integer,
  p_credits integer, p_member_bp integer, p_coupon_kind text, p_coupon_value integer,
  p_coupon_min integer, p_duo integer, p_family integer)
returns table (amount integer, source text, credit_plates integer)
language plpgsql immutable set search_path = '' as $$
declare
  v_n integer := coalesce(cardinality(p_plates), 0);
  v_sub integer := coalesce((select sum(x) from unnest(p_plates) x), 0)::integer;
  v_k integer := least(greatest(coalesce(p_credits, 0), 0), coalesce(cardinality(p_plates), 0));
  v_best integer := 0;
  v_source text := 'none';
  v_try integer;
begin
  if p_duo is not null and p_family is not null then
    v_try := least((v_n / 4) * greatest(4 * p_base - p_family, 0)
                 + ((v_n % 4) / 2) * greatest(2 * p_base - p_duo, 0), v_sub);
    if v_try > v_best then v_best := v_try; v_source := 'bundle'; end if;
  end if;
  if p_member_bp > 0 then
    v_try := least((2::bigint * v_sub * p_member_bp + 10000) / 20000, v_sub);
    if v_try > v_best then v_best := v_try; v_source := 'member'; end if;
  end if;
  if p_coupon_kind is not null and v_sub >= coalesce(p_coupon_min, 0) then
    v_try := least(case when p_coupon_kind = 'percent'
                        then (2::bigint * v_sub * p_coupon_value + 10000) / 20000
                        else p_coupon_value end, v_sub);
    if v_try > v_best then v_best := v_try; v_source := 'coupon'; end if;
  end if;
  if v_k > 0 then
    -- A plate covers the base price of the k dearest plates.
    v_try := least((select sum(least(p_base, x))
                      from (select x from unnest(p_plates) x order by x desc limit v_k) t), v_sub);
    if v_try > v_best then v_best := v_try; v_source := 'credit'; end if;
  end if;
  return query select v_best, v_source, case when v_source = 'credit' then v_k else 0 end;
end $$;

-- The one-plate form, kept so module14_offer_parity.sql still proves it.
create or replace function private.best_discount(p_plate integer, p_base integer,
  p_has_credit boolean, p_member_bp integer, p_coupon_kind text, p_coupon_value integer,
  p_coupon_min integer)
returns table (amount integer, source text)
language sql immutable set search_path = '' as $$
  select d.amount, d.source from private.best_order_discount(array[p_plate], p_base,
    case when p_has_credit then 1 else 0 end, p_member_bp, p_coupon_kind, p_coupon_value,
    p_coupon_min, null, null) d;
$$;

-- Codes are read aloud and typed: no 0/O or 1/I. Not a secret (rewards are owner-bound).
create or replace function private.random_code(p_prefix text, p_len integer)
returns text language sql volatile set search_path = '' as $$
  select p_prefix || string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
                                       1 + floor(random() * 32)::integer, 1), '')
    from generate_series(1, p_len);
$$;

-- Same as Module 14, plus: a reward is invisible to anyone but its owner, and nobody
-- redeems their own referral code (by phone too, so a second install doesn't help).
create or replace function private.coupon_refusal(c public.coupons, p_uid uuid, p_phone text)
returns text language sql stable set search_path = '' as $$
  select case
    when c.owner_phone is not null and c.owner_phone is distinct from p_phone then 'unknown'
    when c.referrer_id is not null
         and (c.referrer_id = p_uid or private.verified_phone(c.referrer_id) = p_phone)
      then 'own_code'
    when not c.active or c.starts_at > now() or (c.ends_at is not null and c.ends_at <= now())
      then 'expired'
    when c.max_redemptions is not null and (select count(*) from public.coupon_redemptions r
           where r.coupon_id = c.id and r.status = 'active') >= c.max_redemptions
      then 'used_up'
    when (select count(*) from public.coupon_redemptions r
           where r.coupon_id = c.id and r.phone = p_phone and r.status = 'active') >= c.per_phone_limit
      then 'already_used'
    when c.first_order_only and (
           exists (select 1 from public.orders o
                    where o.customer_id = p_uid and o.status <> 'CANCELLED')
           or exists (select 1 from public.coupon_redemptions r
                       join public.coupons k on k.id = r.coupon_id
                      where r.phone = p_phone and r.status = 'active' and k.first_order_only))
      then 'not_first_order'
  end;
$$;

-- ── Guest functions ──────────────────────────────────────────────────────────
-- Module 14's snapshot, plus bundle prices and the guest's unused rewards.
create or replace function public.my_offers()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_sub public.subscriptions;
  v_live public.plans;
  v_phone text;
  s public.offer_settings;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  select * into v_sub from public.subscriptions
   where customer_id = v_uid and status = 'active' and period_end > now() limit 1;
  v_live := private.live_plan(v_uid);
  v_phone := private.verified_phone(v_uid);
  select * into strict s from public.offer_settings;
  return jsonb_build_object(
    'server_now', now(),
    'phone_verified', v_phone is not null,
    'credits', coalesce((select sum(plates_left) from private.spendable_lots(v_uid)), 0),
    'member_basis_points', coalesce(v_live.member_basis_points, 0),
    'early_access_hours', coalesce(v_live.early_access_hours, 0),
    'saved_minor_units', coalesce((select sum(discount_minor_units) from public.orders
                                    where customer_id = v_uid and status <> 'CANCELLED'), 0),
    'subscription', case when v_sub.id is null then null else jsonb_build_object(
      'plan_code', v_sub.plan_code, 'period_end', v_sub.period_end,
      'paused_until', v_sub.paused_until, 'pause_used', v_sub.pause_used) end,
    'plans', coalesce((select jsonb_agg(jsonb_build_object('code', p.code, 'name_ar', p.name_ar,
        'name_en', p.name_en, 'price_minor_units', p.price_minor_units, 'plates', p.plates,
        'member_basis_points', p.member_basis_points,
        'early_access_hours', p.early_access_hours, 'period_days', p.period_days,
        'rollover_cap', p.rollover_cap, 'is_pack', p.is_pack) order by p.sort_order)
      from public.plans p where p.active), '[]'::jsonb),
    'drops', coalesce((select jsonb_agg(jsonb_build_object('item_id', d.item_id,
        'public_from', d.public_from,
        'open_to_me', d.public_from - make_interval(hours => coalesce(v_live.early_access_hours, 0)) <= now()))
      from public.dish_drops d where d.public_from > now()), '[]'::jsonb),
    'bundles', jsonb_build_object('duo_minor_units', s.duo_minor_units,
      'family_minor_units', s.family_minor_units, 'max_plates', s.max_plates),
    -- Soonest to expire first, so checkout offers that one.
    'rewards', coalesce((select jsonb_agg(jsonb_build_object('code', k.code, 'value', k.value,
        'ends_at', k.ends_at) order by k.ends_at)
      from public.coupons k
     where v_phone is not null and k.owner_phone = v_phone and k.active
       and (k.ends_at is null or k.ends_at > now())
       and not exists (select 1 from public.coupon_redemptions r
                        where r.coupon_id = k.id and r.status = 'active')), '[]'::jsonb));
end $$;

-- The guest's referral code, made on first ask. Needs a verified phone and one finished
-- order, so a fresh fake account has nothing to share.
-- Answers {eligible: false, reason: phone_unverified | no_completed_order} or
-- {eligible: true, code, friend_minor_units, reward_minor_units, rewards_earned}.
create or replace function public.my_referral()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_phone text;
  v_code text;
  v_tries integer := 0;
  s public.offer_settings;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  v_phone := private.verified_phone(v_uid);
  if v_phone is null then
    return jsonb_build_object('eligible', false, 'reason', 'phone_unverified');
  end if;
  if not exists (select 1 from public.orders where customer_id = v_uid and status = 'COMPLETED') then
    return jsonb_build_object('eligible', false, 'reason', 'no_completed_order');
  end if;
  select * into strict s from public.offer_settings;
  select code into v_code from public.coupons where referrer_id = v_uid;
  while v_code is null loop
    -- A clash on the code or on a rival call for the same guest inserts nothing; retry.
    insert into public.coupons (code, kind, value, first_order_only, per_phone_limit, referrer_id)
    values (private.random_code('MZ-', 6), 'fixed', s.referral_friend_minor_units, true, 1, v_uid)
    on conflict do nothing
    returning code into v_code;
    if v_code is null then
      select code into v_code from public.coupons where referrer_id = v_uid;
    end if;
    v_tries := v_tries + 1;
    if v_code is null and v_tries >= 5 then
      raise exception using errcode = 'P0001', message = 'try_again';
    end if;
  end loop;
  return jsonb_build_object('eligible', true, 'code', v_code,
    'friend_minor_units', s.referral_friend_minor_units,
    'reward_minor_units', s.referral_reward_minor_units,
    'rewards_earned', (select count(*) from public.coupons
                        where owner_phone = v_phone and reward_for_order is not null));
end $$;

-- ── Manager: the settings row ────────────────────────────────────────────────
-- Keys left out keep their value. The friend's amount also updates every existing code.
create or replace function public.set_offer_settings(p jsonb)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  s public.offer_settings;
begin
  if not public.is_manager() then
    raise exception 'manager only' using errcode = 'insufficient_privilege';
  end if;
  update public.offer_settings set
    duo_minor_units = coalesce((p ->> 'duo_minor_units')::integer, duo_minor_units),
    family_minor_units = coalesce((p ->> 'family_minor_units')::integer, family_minor_units),
    max_plates = coalesce((p ->> 'max_plates')::integer, max_plates),
    referral_friend_minor_units =
      coalesce((p ->> 'referral_friend_minor_units')::integer, referral_friend_minor_units),
    referral_reward_minor_units =
      coalesce((p ->> 'referral_reward_minor_units')::integer, referral_reward_minor_units),
    referral_reward_days = coalesce((p ->> 'referral_reward_days')::integer, referral_reward_days),
    referral_monthly_cap = coalesce((p ->> 'referral_monthly_cap')::integer, referral_monthly_cap)
  returning * into s;
  update public.coupons set value = s.referral_friend_minor_units
   where referrer_id is not null and value <> s.referral_friend_minor_units;
end $$;

-- ── Referral reward: when the friend's order is handed over ───────────────────
-- COMPLETED, not paid: a paid order can still be cancelled, a handed-over one can't, so a
-- reward never needs taking back. Never blocks the kitchen: a failure is only a warning.
create or replace function private.reward_referral()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_referrer uuid;
  v_phone text;
  v_tries integer := 0;
  s public.offer_settings;
begin
  select k.referrer_id into v_referrer
    from public.coupon_redemptions r join public.coupons k on k.id = r.coupon_id
   where r.order_id = new.id and r.status = 'active' and k.referrer_id is not null;
  if v_referrer is null then return null; end if;
  -- Serialises one referrer's rewards, so two friends finishing at once can't pass the cap.
  perform 1 from public.profiles where id = v_referrer for no key update;
  v_phone := private.verified_phone(v_referrer);
  select * into strict s from public.offer_settings;
  if v_phone is null or (select count(*) from public.coupons
                          where owner_phone = v_phone and reward_for_order is not null
                            and created_at >= date_trunc('month', now())) >= s.referral_monthly_cap then
    return null;
  end if;
  loop
    insert into public.coupons (code, kind, value, max_redemptions, per_phone_limit, ends_at,
      owner_phone, reward_for_order)
    values (private.random_code('RW-', 8), 'fixed', s.referral_reward_minor_units, 1, 1,
      now() + make_interval(days => s.referral_reward_days), v_phone, new.id)
    on conflict do nothing;
    v_tries := v_tries + 1;
    exit when v_tries >= 5 or exists (select 1 from public.coupons where reward_for_order = new.id);
  end loop;
  return null;
exception when others then
  raise warning 'referral reward for order % failed: %', new.id, sqlerrm;
  return null;
end $$;

drop trigger if exists orders_reward_referral on public.orders;
create trigger orders_reward_referral after update of status on public.orders
  for each row when (new.status = 'COMPLETED' and old.status is distinct from 'COMPLETED')
  execute function private.reward_referral();

-- ── Cancelling: each plate goes back to the lot it came from ─────────────────
create or replace function private.cancel_orders(p_ids uuid[], p_reason text)
returns integer language plpgsql volatile set search_path = '' as $$
declare
  v_restore uuid[];
  v_newly uuid[];
begin
  select array_agg(id) into v_restore from public.orders
   where id = any (p_ids) and status in ('AWAITING_PAYMENT', 'PENDING', 'ACCEPTED');
  select array_agg(id) into v_newly from public.orders
   where id = any (p_ids) and status <> 'CANCELLED';

  -- Same lock order as place_order (plate lots by id, then ingredients by id), so the two
  -- queue, never deadlock.
  perform 1 from public.credit_lots
   where id in (select lot_id from public.credit_events
                 where order_id = any (v_newly) and reason = 'spend')
   order by id
     for update;
  perform 1 from public.raw_ingredients
   where id in (select ingredient_id from public.order_draws where order_id = any (v_restore))
   order by id
     for update;

  perform set_config('mawzoon.cancelling', 'on', true);
  update public.orders set status = 'CANCELLED', cancel_reason = p_reason
   where id = any (p_ids) and status <> 'CANCELLED';
  perform set_config('mawzoon.cancelling', 'off', true);

  update public.raw_ingredients ri
     set stock_minor_units = ri.stock_minor_units + d.amount, updated_at = now()
    from (select ingredient_id, sum(amount_minor_units) as amount
            from public.order_draws where order_id = any (v_restore)
           group by ingredient_id) d
   where ri.id = d.ingredient_id;

  update public.payments
     set status = case when amount_minor_units = 0 then 'refunded' else 'needs_refund' end
   where order_id = any (p_ids) and status = 'paid';

  -- One return per spend row, to its own lot. The unique index makes a repeat a no-op,
  -- and only a row actually written adds plates.
  with returned as (
    insert into public.credit_events (lot_id, delta, reason, order_id)
    select e.lot_id, -e.delta, 'order_return', e.order_id from public.credit_events e
     where e.order_id = any (v_newly) and e.reason = 'spend'
    on conflict (order_id, lot_id, reason) where order_id is not null do nothing
    returning lot_id, delta)
  update public.credit_lots l set plates_left = l.plates_left + r.n
    from (select lot_id, sum(delta)::integer as n from returned group by lot_id) r
   where l.id = r.lot_id;

  update public.coupon_redemptions set status = 'released'
   where order_id = any (v_newly) and status = 'active';
  return coalesce(cardinality(v_restore), 0);
end $$;

-- ── place_order: Module 14, for 1 to max_plates plates ───────────────────────
-- New in p_order: plates [{protein_id, carb_id, fiber_id, volume, title, signature_plate_id,
-- nutrition}]. Without "plates", the top-level fields are the one plate (Module 11 shape).
-- Order-level fields (order_type, payment_method, phone, address, note, coupon_code,
-- use_credit) stay at the top. New answer key: discount_plates. New source: bundle.
create or replace function public.place_order(
  p_order jsonb, p_idempotency_key uuid, p_catalogue_fingerprint text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_existing public.orders;
  v_open public.orders;
  v_new public.orders;
  v_rules record;
  v_settings public.offer_settings;
  v_type public.order_type;
  v_payment public.payment_method;
  v_plates jsonb := coalesce(p_order -> 'plates', jsonb_build_array(p_order));
  v_n integer;
  v_i integer;
  v_plate jsonb;
  v_protein text[] := '{}';
  v_carb text[] := '{}';
  v_fiber text[] := '{}';
  v_volume public.volume_type[] := '{}';
  v_signature text[] := '{}';
  v_title text[] := '{}';
  v_price integer[] := '{}';
  v_vol public.volume_type;
  v_p_kcal integer;
  v_p_protein numeric;
  v_p_carbs numeric;
  v_p_fats numeric;
  v_kcal integer := 0;
  v_protein_g numeric := 0;
  v_carbs_g numeric := 0;
  v_fats_g numeric := 0;
  v_subtotal integer := 0;
  v_delivery integer := 0;
  v_address text := nullif(btrim(p_order ->> 'delivery_address'), '');
  v_phone text := nullif(regexp_replace(coalesce(p_order ->> 'customer_phone', ''), '[\s-]', '', 'g'), '');
  v_coupon_code text := nullif(upper(btrim(p_order ->> 'coupon_code')), '');
  v_use_credit boolean := coalesce((p_order ->> 'use_credit')::boolean, true);
  v_credits integer := 0;
  v_left integer;
  v_take integer;
  v_lot record;
  v_quote record;
  v_state record;
  v_component text;
  v_live public.plans;
  v_coupon public.coupons;
  v_verified text;
  v_refusal text;
  v_drop text;
  v_discount record;
  v_total integer;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  if p_idempotency_key is null then
    raise exception using errcode = 'P0001', message = 'invalid_payload', detail = 'idempotency key';
  end if;

  -- One guest places one order at a time. A concurrent retry with the same key
  -- waits here, then takes the replay branch below.
  perform 1 from public.profiles where id = v_uid for no key update;

  -- Replay of a key this guest already used: return the first answer, run nothing again.
  select * into v_existing from public.orders where idempotency_key = p_idempotency_key;
  if found then
    if v_existing.customer_id <> v_uid then
      raise exception using errcode = 'P0001', message = 'idempotency_conflict';
    end if;
    return private.order_answer(v_existing, true);
  end if;

  if p_catalogue_fingerprint is distinct from (select catalogue_fingerprint from public.pricing) then
    raise exception using errcode = 'P0001', message = 'menu_changed';
  end if;

  select * into strict v_settings from public.offer_settings;
  if jsonb_typeof(v_plates) is distinct from 'array' then
    raise exception using errcode = 'P0001', message = 'invalid_payload', detail = 'plates';
  end if;
  v_n := jsonb_array_length(v_plates);
  if v_n < 1 or v_n > v_settings.max_plates then
    raise exception using errcode = 'P0001', message = 'invalid_payload', detail = 'plate count';
  end if;

  begin
    v_type := (p_order ->> 'order_type')::public.order_type;
    v_payment := (p_order ->> 'payment_method')::public.payment_method;
    for v_i in 1 .. v_n loop
      v_plate := v_plates -> (v_i - 1);
      v_vol := (v_plate ->> 'volume')::public.volume_type;
      v_p_kcal := (v_plate #>> '{nutrition,calories}')::integer;
      v_p_protein := (v_plate #>> '{nutrition,protein_g}')::numeric;
      v_p_carbs := (v_plate #>> '{nutrition,carbs_g}')::numeric;
      v_p_fats := (v_plate #>> '{nutrition,fats_g}')::numeric;
      -- Nutrition is display-only (the server doesn't re-run the Atwater engine), so it is
      -- trusted from the phone but held to plausible bounds, per plate.
      if v_vol is null or nullif(btrim(v_plate ->> 'title'), '') is null
         or v_p_kcal is null or v_p_protein is null or v_p_carbs is null or v_p_fats is null
         or v_p_kcal not between 0 and 5000 or v_p_protein not between 0 and 1000
         or v_p_carbs not between 0 and 1000 or v_p_fats not between 0 and 1000 then
        raise exception using errcode = 'P0001', message = 'invalid_payload',
          detail = format('plate %s: missing field, or nutrition out of range', v_i);
      end if;
      v_protein := v_protein || (v_plate ->> 'protein_id');
      v_carb := v_carb || (v_plate ->> 'carb_id');
      v_fiber := v_fiber || (v_plate ->> 'fiber_id');
      v_volume := v_volume || v_vol;
      v_signature := v_signature || nullif(v_plate ->> 'signature_plate_id', '');
      v_title := v_title || btrim(v_plate ->> 'title');
      v_kcal := v_kcal + v_p_kcal;
      v_protein_g := v_protein_g + v_p_protein;
      v_carbs_g := v_carbs_g + v_p_carbs;
      v_fats_g := v_fats_g + v_p_fats;
    end loop;
  exception when invalid_text_representation or numeric_value_out_of_range then
    raise exception using errcode = 'P0001', message = 'invalid_payload', detail = sqlerrm;
  end;
  if v_type is null or v_payment is null then
    raise exception using errcode = 'P0001', message = 'invalid_payload',
      detail = 'missing field, or nutrition out of range';
  end if;

  if v_phone is not null and v_phone !~ '^\+?[0-9]{8,15}$' then
    raise exception using errcode = 'P0001', message = 'needs_phone';
  end if;
  if v_type = 'DELIVERY' then
    if v_address is null then
      raise exception using errcode = 'P0001', message = 'needs_address';
    end if;
    if v_phone is null then
      raise exception using errcode = 'P0001', message = 'needs_phone';
    end if;
  else
    v_address := null;
  end if;

  for v_i in 1 .. v_n loop
    if v_signature[v_i] is not null and not exists (
      select 1 from public.signature_plates s
       where s.id = v_signature[v_i]
         and s.protein_id = v_protein[v_i] and s.carb_id = v_carb[v_i] and s.fiber_id = v_fiber[v_i]
    ) then
      raise exception using errcode = 'P0001', message = 'invalid_plate',
        detail = 'chef plate does not match its components';
    end if;
    select * into v_quote
      from private.quote_plate(v_protein[v_i], v_carb[v_i], v_fiber[v_i], v_volume[v_i], v_type);
    v_price := v_price || v_quote.plate_minor_units;
    v_subtotal := v_subtotal + v_quote.plate_minor_units;
    -- Delivery is per order, not per plate.
    if v_i = 1 then v_delivery := v_quote.delivery_minor_units; end if;
  end loop;

  -- D7: one open unpaid order. One past its deadline doesn't count (the timer sweeps it).
  select * into v_open from public.orders
   where customer_id = v_uid and status = 'AWAITING_PAYMENT' and payment_due_at > now()
   order by created_at desc limit 1;
  if found then
    raise exception using errcode = 'P0001', message = 'unpaid_order_open',
      detail = v_open.id::text, hint = v_open.order_number::text;
  end if;

  -- C4: walked away from too many counter orders lately → card only.
  select * into v_rules from private.payment_rules();
  if v_payment::text = 'counter' and (
       select count(*) from public.orders
        where customer_id = v_uid and payment_method::text = 'counter'
          and cancel_reason = 'expired' and created_at > now() - v_rules.strike_window
     ) >= v_rules.strike_limit then
    raise exception using errcode = 'P0001', message = 'counter_blocked';
  end if;

  v_live := private.live_plan(v_uid);

  -- Early access, on any plate: server clock only, so changing the phone's clock unlocks
  -- nothing. By its parts, not the id sent: leaving signature_plate_id out can't skip a drop.
  select d.item_id into v_drop from public.dish_drops d
   where d.public_from - make_interval(hours => coalesce(v_live.early_access_hours, 0)) > now()
     and (d.item_id in (select unnest(v_protein || v_carb || v_fiber))
          or d.item_id in (select sp.id from public.signature_plates sp
                             join unnest(v_protein, v_carb, v_fiber) as p (pr, ca, fi)
                               on sp.protein_id = p.pr and sp.carb_id = p.ca and sp.fiber_id = p.fi))
   limit 1;
  if found then
    raise exception using errcode = 'P0001', message = 'not_released', detail = v_drop;
  end if;

  if v_use_credit then
    -- Every lot of this guest, by id (as sell_plan), so the count below can't move.
    perform 1 from public.credit_lots where customer_id = v_uid order by id for update;
    select coalesce(sum(plates_left), 0) into v_credits from private.spendable_lots(v_uid);
  end if;

  if v_coupon_code is not null then
    v_verified := private.verified_phone(v_uid);
    if v_verified is null then
      raise exception using errcode = 'P0001', message = 'phone_unverified';
    end if;
    if coalesce((select failures from private.coupon_attempts
                  where user_id = v_uid and hour = date_trunc('hour', now())), 0) >= private.coupon_miss_limit() then
      return jsonb_build_object('refused', 'coupon_invalid', 'detail', 'too_many_tries');
    end if;
    -- The lock queues rival redeemers, so max_redemptions can't be overrun.
    select * into v_coupon from public.coupons where code = v_coupon_code for update;
    if not found then
      v_refusal := 'unknown';
    else
      v_refusal := private.coupon_refusal(v_coupon, v_uid, v_verified);
      if v_refusal is null and v_subtotal < v_coupon.min_plate_minor_units then
        v_refusal := 'too_small';
      end if;
    end if;
    -- Answered, not raised: a raise would roll back the miss count, and this is the same
    -- guessing brake check_coupon has. Nothing has been written for the order yet.
    if v_refusal is not null then
      insert into private.coupon_attempts (user_id, hour, failures)
      values (v_uid, date_trunc('hour', now()), 1)
      on conflict (user_id, hour) do update set failures = private.coupon_attempts.failures + 1;
      return jsonb_build_object('refused', 'coupon_invalid', 'detail', v_refusal);
    end if;
  end if;

  select * into v_discount from private.best_order_discount(v_price,
    (select base_plate_minor_units from public.pricing), v_credits,
    coalesce(v_live.member_basis_points, 0), v_coupon.kind, v_coupon.value,
    v_coupon.min_plate_minor_units, v_settings.duo_minor_units, v_settings.family_minor_units);
  v_total := v_subtotal + v_delivery - v_discount.amount;

  insert into public.orders (idempotency_key, customer_id, customer_name, customer_phone,
    delivery_address, order_type, payment_method, note, total_price_minor_units,
    total_calories, total_protein_g, total_carbs_g, total_fats_g,
    discount_minor_units, discount_source, discount_plates)
  values (p_idempotency_key, v_uid, nullif(btrim(p_order ->> 'customer_name'), ''), v_phone,
    v_address, v_type, v_payment, nullif(btrim(p_order ->> 'note'), ''),
    v_total, v_kcal, v_protein_g, v_carbs_g, v_fats_g,
    v_discount.amount, v_discount.source, v_discount.credit_plates)
  on conflict (idempotency_key) do nothing
  returning * into v_new;

  if v_new.id is null then
    raise exception using errcode = 'P0001', message = 'idempotency_conflict';
  end if;

  -- Lock every ingredient any plate draws on, always in id order, so two orders that
  -- share an ingredient queue up instead of deadlocking.
  perform 1 from public.raw_ingredients
   where id in (select d.ingredient_id
                  from unnest(v_protein, v_carb, v_fiber, v_volume) as p (pr, ca, fi, vo)
                 cross join lateral private.plate_draw(p.pr, p.ca, p.fi, p.vo) d)
   order by id
     for update;

  -- Plate by plate: check, then draw. Plate 2 sees plate 1's draw, so two plates can't
  -- share the last portion. A refusal rolls the whole order back.
  for v_i in 1 .. v_n loop
    foreach v_component in array array[v_protein[v_i], v_carb[v_i], v_fiber[v_i]] loop
      select * into v_state from private.component_state(v_component);
      if v_state.status = 'soldOut' then
        raise exception using errcode = 'P0001', message = 'sold_out',
          detail = v_component, hint = v_state.sold_out_reason;
      end if;
    end loop;
    -- One draw row per ingredient per order (its primary key), so later plates add to it.
    insert into public.order_draws (order_id, ingredient_id, amount_minor_units)
    select v_new.id, d.ingredient_id, d.amount_minor_units
      from private.plate_draw(v_protein[v_i], v_carb[v_i], v_fiber[v_i], v_volume[v_i]) d
    on conflict (order_id, ingredient_id) do update
      set amount_minor_units = public.order_draws.amount_minor_units + excluded.amount_minor_units;
    update public.raw_ingredients ri
       set stock_minor_units = ri.stock_minor_units - d.amount_minor_units, updated_at = now()
      from private.plate_draw(v_protein[v_i], v_carb[v_i], v_fiber[v_i], v_volume[v_i]) d
     where ri.id = d.ingredient_id;

    insert into public.order_items (order_id, item_type, source_signature_plate_id, title,
      protein_id, protein_weight_g, carb_id, carb_weight_g, fiber_id, fiber_weight_g,
      volume_type, price_minor_units)
    values (v_new.id,
      case when v_signature[v_i] is null then 'CUSTOM_PLATE' else 'CHEF_PLATE' end::public.item_type,
      v_signature[v_i], v_title[v_i],
      v_protein[v_i], private.portion_grams(v_protein[v_i], v_volume[v_i]),
      v_carb[v_i], private.portion_grams(v_carb[v_i], v_volume[v_i]),
      v_fiber[v_i], private.portion_grams(v_fiber[v_i], v_volume[v_i]),
      v_volume[v_i], v_price[v_i]);
  end loop;

  if v_discount.source = 'credit' then
    -- Earliest expiry first, one spend row per lot touched.
    v_left := v_discount.credit_plates;
    for v_lot in select id, plates_left from private.spendable_lots(v_uid) loop
      exit when v_left = 0;
      v_take := least(v_left, v_lot.plates_left);
      update public.credit_lots set plates_left = plates_left - v_take where id = v_lot.id;
      insert into public.credit_events (lot_id, delta, reason, order_id)
      values (v_lot.id, -v_take, 'spend', v_new.id);
      v_left := v_left - v_take;
    end loop;
  elsif v_discount.source = 'coupon' then
    insert into public.coupon_redemptions (coupon_id, order_id, phone)
    values (v_coupon.id, v_new.id, v_verified);
  end if;

  -- Nothing left to pay: straight to the kitchen, with no cashier in the loop.
  if v_total = 0 then
    insert into public.payments (order_id, method, provider, amount_minor_units, currency, status)
    values (v_new.id, v_payment, 'plan', 0, 'ILS', 'paid');
    perform set_config('mawzoon.paying', 'on', true);
    update public.orders set status = 'PENDING', paid_at = now()
     where id = v_new.id returning * into v_new;
    perform set_config('mawzoon.paying', 'off', true);
  end if;

  return private.order_answer(v_new, false);
end $$;

create or replace function private.order_answer(o public.orders, p_replayed boolean)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('order_id', o.id, 'order_number', o.order_number,
    'total_minor_units', o.total_price_minor_units, 'replayed', p_replayed,
    'status', o.status, 'payment_method', o.payment_method,
    'payment_due_at', o.payment_due_at,
    'discount_minor_units', o.discount_minor_units, 'discount_source', o.discount_source,
    'discount_plates', o.discount_plates);
$$;

-- ── Privileges ───────────────────────────────────────────────────────────────
revoke all on all functions in schema private from public, anon, authenticated;
revoke all on function public.my_referral(), public.set_offer_settings(jsonb) from public, anon;
grant execute on function public.my_referral(), public.set_offer_settings(jsonb) to authenticated;
