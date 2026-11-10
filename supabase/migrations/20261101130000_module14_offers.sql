-- Module 14: coupons, prepaid plates, monthly card, early access.
-- All writes go through functions below; guests read only through my_offers().
-- A plan is sold at the counter for now, so nothing here charges a card or renews itself.

create table if not exists public.plans (
  code text primary key check (code ~ '^[a-z0-9_]{1,40}$'),
  name_ar text not null check (char_length(name_ar) <= 80),
  name_en text not null check (char_length(name_en) <= 80),
  price_minor_units integer not null check (price_minor_units > 0),
  plates integer not null default 0 check (plates between 0 and 200),
  member_basis_points integer not null default 0 check (member_basis_points between 0 and 5000),
  early_access_hours integer not null default 0 check (early_access_hours between 0 and 336),
  period_days integer not null default 30 check (period_days between 1 and 366),
  rollover_cap integer not null default 0 check (rollover_cap >= 0),
  -- A pack is one-time plates: no membership, no perks, no pause.
  is_pack boolean not null default false,
  active boolean not null default true,
  sort_order integer not null default 0
);

-- Placeholder prices until Ahmed checks them against food cost. Later edits go through
-- upsert_plan(), so re-running this never overwrites a price he changed.
insert into public.plans (code, name_ar, name_en, price_minor_units, plates, member_basis_points,
  early_access_hours, rollover_cap, is_pack, sort_order) values
  ('plates_12', '12 طبقًا في الشهر', '12 plates a month', 51600, 12, 0, 48, 4, false, 1),
  ('plates_20', '20 طبقًا في الشهر', '20 plates a month', 78000, 20, 0, 72, 4, false, 2),
  ('card', 'بطاقة موزون', 'Mawzoon Card', 2900, 0, 1000, 24, 0, false, 3),
  ('week_pack', 'غداء الأسبوع', 'Week pack', 21900, 5, 0, 0, 0, true, 4)
on conflict (code) do nothing;

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles (id),
  plan_code text not null references public.plans (code),
  -- What this guest actually paid: later price changes never rewrite it.
  price_minor_units integer not null check (price_minor_units >= 0),
  status text not null default 'active' check (status in ('active', 'ended')),
  period_start timestamptz not null default now(),
  period_end timestamptz not null,
  paused_until timestamptz,
  pause_used boolean not null default false,
  created_at timestamptz not null default now()
);
create unique index if not exists subscriptions_one_active
  on public.subscriptions (customer_id) where status = 'active';

create table if not exists public.plan_sales (
  id uuid primary key default gen_random_uuid(),
  idempotency_key uuid not null unique,
  customer_id uuid not null references public.profiles (id),
  plan_code text not null references public.plans (code),
  amount_minor_units integer not null check (amount_minor_units >= 0),
  subscription_id uuid references public.subscriptions (id),
  staff_id uuid references public.profiles (id),
  refund_minor_units integer check (refund_minor_units >= 0),
  refunded_at timestamptz,
  created_at timestamptz not null default now()
);

-- A lot is plates bought together, spent earliest-expiry first.
create table if not exists public.credit_lots (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles (id),
  sale_id uuid not null references public.plan_sales (id),
  subscription_id uuid references public.subscriptions (id),
  plates_total integer not null check (plates_total >= 0),
  plates_left integer not null check (plates_left >= 0),
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index if not exists credit_lots_spendable
  on public.credit_lots (customer_id, expires_at) where plates_left > 0;

-- Audit trail of every plate in or out. Unique per order and reason, so a retry
-- can't spend or return a plate twice.
create table if not exists public.credit_events (
  id uuid primary key default gen_random_uuid(),
  lot_id uuid not null references public.credit_lots (id),
  delta integer not null,
  reason text not null check (reason in ('sale', 'rollover', 'spend', 'order_return', 'refund')),
  order_id uuid references public.orders (id),
  created_at timestamptz not null default now()
);
create unique index if not exists credit_events_once_per_order
  on public.credit_events (order_id, reason) where order_id is not null;

create table if not exists public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-Z0-9_-]{3,24}$'),
  kind text not null check (kind in ('percent', 'fixed')),
  value integer not null check (value > 0),
  first_order_only boolean not null default false,
  min_plate_minor_units integer not null default 0 check (min_plate_minor_units >= 0),
  max_redemptions integer check (max_redemptions > 0),
  per_phone_limit integer not null default 1 check (per_phone_limit > 0),
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint percent_in_range check (kind <> 'percent' or value <= 10000)
);

-- Keyed on the verified phone, not the account: a new install can't reuse a coupon.
create table if not exists public.coupon_redemptions (
  id uuid primary key default gen_random_uuid(),
  coupon_id uuid not null references public.coupons (id),
  order_id uuid not null unique references public.orders (id),
  phone text not null,
  status text not null default 'active' check (status in ('active', 'released')),
  created_at timestamptz not null default now()
);
create index if not exists coupon_redemptions_active
  on public.coupon_redemptions (coupon_id, phone) where status = 'active';

-- Guessing brake: failed coupon checks per user, per hour.
create table if not exists private.coupon_attempts (
  user_id uuid not null,
  hour timestamptz not null,
  failures integer not null default 0,
  primary key (user_id, hour)
);

-- A dish opens to everyone at public_from; plans open it early_access_hours sooner.
create table if not exists public.dish_drops (
  item_id text primary key check (char_length(item_id) <= 80),
  public_from timestamptz not null,
  created_at timestamptz not null default now()
);

alter table public.orders
  add column if not exists discount_minor_units integer not null default 0
    check (discount_minor_units >= 0),
  add column if not exists discount_source text not null default 'none'
    check (discount_source in ('none', 'member', 'coupon', 'credit')),
  add column if not exists credit_lot_id uuid references public.credit_lots (id);

do $$
declare t text;
begin
  foreach t in array array['plans', 'subscriptions', 'plan_sales', 'credit_lots', 'credit_events',
                           'coupons', 'coupon_redemptions', 'dish_drops'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('drop policy if exists "staff: read" on public.%I', t);
    execute format('create policy "staff: read" on public.%I for select to authenticated
                    using (public.is_staff())', t);
  end loop;
end $$;

-- Kitchen tablets sign in as staff, so staff alone can't make money rules or refunds.
-- Guests can't set this: profiles only grants them phone and full_name.
alter table public.profiles add column if not exists is_manager boolean not null default false;
alter table public.plan_sales
  add column if not exists refunded_by uuid references public.profiles (id);

create or replace function public.is_manager()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select p.is_staff and p.is_manager from public.profiles p where p.id = auth.uid()), false);
$$;

-- Wrong coupon codes allowed per user per hour. Lower = harder to guess, less forgiving.
create or replace function private.coupon_miss_limit()
returns integer language sql immutable set search_path = '' as $$ select 20 $$;

-- ── Pure rules ───────────────────────────────────────────────────────────────
-- Mirrors bestDiscount in lib/core/pricing/offer_discount.dart (parity-tested).
create or replace function private.best_discount(p_plate integer, p_base integer,
  p_has_credit boolean, p_member_bp integer, p_coupon_kind text, p_coupon_value integer,
  p_coupon_min integer)
returns table (amount integer, source text)
language plpgsql immutable set search_path = '' as $$
declare
  v_best integer := 0;
  v_source text := 'none';
  v_try integer;
begin
  if p_member_bp > 0 then
    v_try := least((2::bigint * p_plate * p_member_bp + 10000) / 20000, p_plate);
    if v_try > v_best then v_best := v_try; v_source := 'member'; end if;
  end if;
  if p_coupon_kind is not null and p_plate >= coalesce(p_coupon_min, 0) then
    v_try := least(case when p_coupon_kind = 'percent'
                        then (2::bigint * p_plate * p_coupon_value + 10000) / 20000
                        else p_coupon_value end, p_plate);
    if v_try > v_best then v_best := v_try; v_source := 'coupon'; end if;
  end if;
  if p_has_credit then
    v_try := least(p_base, p_plate);
    if v_try > v_best then v_best := v_try; v_source := 'credit'; end if;
  end if;
  return query select v_best, v_source;
end $$;

-- The phone Supabase has proven this user owns. Null for an anonymous guest.
create or replace function private.verified_phone(p_uid uuid)
returns text language sql stable security definer set search_path = '' as $$
  select u.phone from auth.users u
   where u.id = p_uid and u.phone_confirmed_at is not null and nullif(u.phone, '') is not null;
$$;

-- Digits only, in the form auth.users keeps: 0501234567 and +972 50-123-4567 are one phone.
create or replace function private.normal_phone(p_phone text)
returns text language sql immutable set search_path = '' as $$
  select case when d ~ '^0[0-9]{8,9}$' then '972' || substr(d, 2) else d end
    from (select regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g') as d) x;
$$;

-- The membership giving perks right now. A paused or lapsed one gives none.
create or replace function private.live_plan(p_uid uuid)
returns public.plans language sql stable set search_path = '' as $$
  select p.* from public.subscriptions s
    join public.plans p on p.code = s.plan_code
   where s.customer_id = p_uid and s.status = 'active' and s.period_end > now()
     and (s.paused_until is null or s.paused_until <= now())
   limit 1;
$$;

-- Spendable plates, earliest expiry first. A paused plan's plates wait; a pack's don't.
create or replace function private.spendable_lots(p_uid uuid)
returns setof public.credit_lots language sql stable set search_path = '' as $$
  select l.* from public.credit_lots l
    left join public.subscriptions s on s.id = l.subscription_id
   where l.customer_id = p_uid and l.plates_left > 0 and l.expires_at > now()
     and (s.id is null or s.paused_until is null or s.paused_until <= now())
   order by l.expires_at, l.created_at;
$$;

-- Why this coupon can't be used, or null when it can. Caller locks the coupon row
-- when it's about to redeem, so max_redemptions can't be overrun.
create or replace function private.coupon_refusal(c public.coupons, p_uid uuid, p_phone text)
returns text language sql stable set search_path = '' as $$
  select case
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
-- Everything the offer screens need, in one call.
create or replace function public.my_offers()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_sub public.subscriptions;
  v_live public.plans;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  select * into v_sub from public.subscriptions
   where customer_id = v_uid and status = 'active' and period_end > now() limit 1;
  v_live := private.live_plan(v_uid);
  return jsonb_build_object(
    'server_now', now(),
    'phone_verified', private.verified_phone(v_uid) is not null,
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
    -- Only dishes not yet public; a drop's date is no secret.
    'drops', coalesce((select jsonb_agg(jsonb_build_object('item_id', d.item_id,
        'public_from', d.public_from,
        'open_to_me', d.public_from - make_interval(hours => coalesce(v_live.early_access_hours, 0)) <= now()))
      from public.dish_drops d where d.public_from > now()), '[]'::jsonb));
end $$;

-- Terms of a coupon for the checkout sheet. place_order checks again; this only informs.
-- Needs a verified phone and stops after 20 misses an hour, so codes can't be farmed.
-- Volatile because it counts misses. The miss count must survive, so it answers
-- instead of raising, which would roll the count back.
create or replace function public.check_coupon(p_code text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_phone text := private.verified_phone(v_uid);
  c public.coupons;
  v_refusal text;
  v_hour timestamptz := date_trunc('hour', now());
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  if v_phone is null then
    return jsonb_build_object('ok', false, 'reason', 'phone_unverified');
  end if;
  if coalesce((select failures from private.coupon_attempts
                where user_id = v_uid and hour = v_hour), 0) >= private.coupon_miss_limit() then
    return jsonb_build_object('ok', false, 'reason', 'too_many_tries');
  end if;
  select * into c from public.coupons where code = upper(btrim(p_code));
  v_refusal := case when not found then 'unknown' else private.coupon_refusal(c, v_uid, v_phone) end;
  if v_refusal is not null then
    insert into private.coupon_attempts (user_id, hour, failures) values (v_uid, v_hour, 1)
    on conflict (user_id, hour) do update set failures = private.coupon_attempts.failures + 1;
    return jsonb_build_object('ok', false, 'reason', v_refusal);
  end if;
  return jsonb_build_object('ok', true, 'kind', c.kind, 'value', c.value,
    'min_plate_minor_units', c.min_plate_minor_units);
end $$;

-- Pause once per paid period, up to 30 days. Paused days are added to the end date.
create or replace function public.pause_my_plan()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  s public.subscriptions;
  v_days constant integer := 30;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  -- Same first lock as sell_plan and refund_plan_sale, so they queue, never deadlock.
  perform 1 from public.profiles where id = v_uid for no key update;
  select * into s from public.subscriptions
   where customer_id = v_uid and status = 'active' and period_end > now() for update;
  if not found then
    raise exception using errcode = 'P0001', message = 'no_plan';
  end if;
  if s.pause_used then
    raise exception using errcode = 'P0001', message = 'pause_used';
  end if;
  update public.subscriptions
     set paused_until = now() + make_interval(days => v_days), pause_used = true,
         period_end = period_end + make_interval(days => v_days)
   where id = s.id returning * into s;
  update public.credit_lots set expires_at = expires_at + make_interval(days => v_days)
   where subscription_id = s.id;
  return jsonb_build_object('paused_until', s.paused_until, 'period_end', s.period_end);
end $$;

-- Back early: the unused paused days come off the end date again.
create or replace function public.resume_my_plan()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  s public.subscriptions;
  v_unused interval;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  -- Same first lock as sell_plan and refund_plan_sale, so they queue, never deadlock.
  perform 1 from public.profiles where id = v_uid for no key update;
  select * into s from public.subscriptions
   where customer_id = v_uid and status = 'active' and paused_until > now() for update;
  if not found then
    raise exception using errcode = 'P0001', message = 'not_paused';
  end if;
  v_unused := s.paused_until - now();
  update public.subscriptions
     set paused_until = null, period_end = period_end - v_unused
   where id = s.id returning * into s;
  update public.credit_lots set expires_at = expires_at - v_unused
   where subscription_id = s.id;
  return jsonb_build_object('period_end', s.period_end);
end $$;

-- ── Staff functions ──────────────────────────────────────────────────────────
-- The cashier took the money. Same key replays the first answer. Buying again while a
-- plan is live starts the new month now and carries up to rollover_cap unused plates.
-- Errors: staff only, needs_verified_phone, unknown_plan.
create or replace function public.sell_plan(p_phone text, p_plan_code text, p_idempotency_key uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_sale public.plan_sales;
  v_plan public.plans;
  v_customer uuid;
  v_sub uuid;
  v_carried integer := 0;
  v_expires timestamptz;
  v_lot uuid;
  v_phone text := private.normal_phone(p_phone);
begin
  if not public.is_staff() then
    raise exception 'staff only' using errcode = 'insufficient_privilege';
  end if;
  if p_idempotency_key is null then
    raise exception using errcode = 'P0001', message = 'invalid_payload';
  end if;
  select * into v_plan from public.plans where code = p_plan_code and active;
  if not found then
    raise exception using errcode = 'P0001', message = 'unknown_plan';
  end if;
  select u.id into v_customer from auth.users u
   where u.phone = v_phone and u.phone_confirmed_at is not null;
  if v_customer is null then
    raise exception using errcode = 'P0001', message = 'needs_verified_phone';
  end if;

  -- Same lock place_order takes: a sale and a spend for one guest queue up. The lot locks
  -- stop a cancel returning a plate between the count and the closing below.
  perform 1 from public.profiles where id = v_customer for no key update;
  perform 1 from public.credit_lots where customer_id = v_customer order by id for update;
  select * into v_sale from public.plan_sales where idempotency_key = p_idempotency_key;
  if found then
    return jsonb_build_object('sale_id', v_sale.id, 'amount_minor_units', v_sale.amount_minor_units,
      'replayed', true);
  end if;

  v_expires := now() + make_interval(days => v_plan.period_days);
  insert into public.plan_sales (idempotency_key, customer_id, plan_code, amount_minor_units, staff_id)
  values (p_idempotency_key, v_customer, v_plan.code, v_plan.price_minor_units, auth.uid())
  returning * into v_sale;

  if not v_plan.is_pack then
    -- The carried plates move into the new lot, up to the cap; the old lots close. The card
    -- has no plates of its own, so a guest buying it keeps theirs until they expire.
    if v_plan.plates > 0 then
      select coalesce(sum(l.plates_left), 0) into v_carried from public.credit_lots l
        join public.subscriptions s on s.id = l.subscription_id
       where s.customer_id = v_customer and s.status = 'active'
         and l.plates_left > 0 and l.expires_at > now();
      v_carried := least(v_carried, v_plan.rollover_cap);
      insert into public.credit_events (lot_id, delta, reason)
      select l.id, -l.plates_left, 'rollover' from public.credit_lots l
        join public.subscriptions s on s.id = l.subscription_id
       where s.customer_id = v_customer and s.status = 'active' and l.plates_left > 0;
      update public.credit_lots l set plates_left = 0
        from public.subscriptions s
       where s.id = l.subscription_id and s.customer_id = v_customer and s.status = 'active';
    end if;
    update public.subscriptions set status = 'ended'
     where customer_id = v_customer and status = 'active';
    insert into public.subscriptions (customer_id, plan_code, price_minor_units, period_end)
    values (v_customer, v_plan.code, v_plan.price_minor_units, v_expires)
    returning id into v_sub;
    update public.plan_sales set subscription_id = v_sub where id = v_sale.id;
  end if;

  if v_plan.plates + v_carried > 0 then
    insert into public.credit_lots (customer_id, sale_id, subscription_id, plates_total, plates_left, expires_at)
    values (v_customer, v_sale.id, v_sub, v_plan.plates + v_carried, v_plan.plates + v_carried, v_expires)
    returning id into v_lot;
    insert into public.credit_events (lot_id, delta, reason)
    values (v_lot, v_plan.plates, 'sale');
    if v_carried > 0 then
      insert into public.credit_events (lot_id, delta, reason) values (v_lot, v_carried, 'rollover');
    end if;
  end if;
  return jsonb_build_object('sale_id', v_sale.id, 'amount_minor_units', v_sale.amount_minor_units,
    'replayed', false);
end $$;

-- Ends a sale and says what to hand back: unspent plates at the price paid per plate, or
-- for the card, the price less the discounts it already gave. The lots expire now, so a
-- plate returned by a later order cancel can't be eaten for free. That plate is also not
-- refunded, so refund only after the guest's open orders finish.
create or replace function public.refund_plan_sale(p_sale_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_sale public.plan_sales;
  v_plan public.plans;
  v_left integer;
  v_refund integer;
begin
  if not public.is_manager() then
    raise exception 'manager only' using errcode = 'insufficient_privilege';
  end if;
  select customer_id into v_sale.customer_id from public.plan_sales where id = p_sale_id;
  if not found then
    raise exception using errcode = 'P0001', message = 'not_found';
  end if;
  perform 1 from public.profiles where id = v_sale.customer_id for no key update;
  perform 1 from public.credit_lots where customer_id = v_sale.customer_id order by id for update;
  select * into v_sale from public.plan_sales where id = p_sale_id for update;
  if v_sale.refunded_at is not null then
    return jsonb_build_object('refund_minor_units', v_sale.refund_minor_units, 'already_refunded', true);
  end if;
  select * into strict v_plan from public.plans where code = v_sale.plan_code;
  select coalesce(sum(plates_left), 0) into v_left
    from public.credit_lots where sale_id = p_sale_id;
  if v_plan.plates > 0 then
    -- Carried plates were paid for last month; only this sale's plates count.
    v_refund := v_sale.amount_minor_units * least(v_left, v_plan.plates) / v_plan.plates;
  else
    v_refund := greatest(v_sale.amount_minor_units - coalesce((
      select sum(o.discount_minor_units) from public.orders o
       where o.customer_id = v_sale.customer_id and o.discount_source = 'member'
         and o.status <> 'CANCELLED' and o.created_at >= v_sale.created_at), 0), 0);
  end if;
  insert into public.credit_events (lot_id, delta, reason)
  select id, -plates_left, 'refund' from public.credit_lots
   where sale_id = p_sale_id and plates_left > 0;
  update public.credit_lots set plates_left = 0, expires_at = now() where sale_id = p_sale_id;
  update public.subscriptions set status = 'ended' where id = v_sale.subscription_id;
  update public.plan_sales set refund_minor_units = v_refund, refunded_at = now(), refunded_by = auth.uid()
   where id = p_sale_id;
  return jsonb_build_object('refund_minor_units', v_refund, 'already_refunded', false);
end $$;

-- Manager tools. Changing a plan never touches what existing members paid.
create or replace function public.upsert_plan(p jsonb)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_manager() then
    raise exception 'manager only' using errcode = 'insufficient_privilege';
  end if;
  insert into public.plans (code, name_ar, name_en, price_minor_units, plates, member_basis_points,
    early_access_hours, period_days, rollover_cap, is_pack, active, sort_order)
  values (p ->> 'code', p ->> 'name_ar', p ->> 'name_en', (p ->> 'price_minor_units')::integer,
    coalesce((p ->> 'plates')::integer, 0), coalesce((p ->> 'member_basis_points')::integer, 0),
    coalesce((p ->> 'early_access_hours')::integer, 0), coalesce((p ->> 'period_days')::integer, 30),
    coalesce((p ->> 'rollover_cap')::integer, 0), coalesce((p ->> 'is_pack')::boolean, false),
    coalesce((p ->> 'active')::boolean, true), coalesce((p ->> 'sort_order')::integer, 0))
  on conflict (code) do update set name_ar = excluded.name_ar, name_en = excluded.name_en,
    price_minor_units = excluded.price_minor_units, plates = excluded.plates,
    member_basis_points = excluded.member_basis_points,
    early_access_hours = excluded.early_access_hours, period_days = excluded.period_days,
    rollover_cap = excluded.rollover_cap, is_pack = excluded.is_pack, active = excluded.active,
    sort_order = excluded.sort_order;
end $$;

create or replace function public.upsert_coupon(p jsonb)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_manager() then
    raise exception 'manager only' using errcode = 'insufficient_privilege';
  end if;
  insert into public.coupons (code, kind, value, first_order_only, min_plate_minor_units,
    max_redemptions, per_phone_limit, starts_at, ends_at, active)
  values (upper(btrim(p ->> 'code')), p ->> 'kind', (p ->> 'value')::integer,
    coalesce((p ->> 'first_order_only')::boolean, false),
    coalesce((p ->> 'min_plate_minor_units')::integer, 0), (p ->> 'max_redemptions')::integer,
    coalesce((p ->> 'per_phone_limit')::integer, 1),
    coalesce((p ->> 'starts_at')::timestamptz, now()), (p ->> 'ends_at')::timestamptz,
    coalesce((p ->> 'active')::boolean, true))
  on conflict (code) do update set kind = excluded.kind, value = excluded.value,
    first_order_only = excluded.first_order_only,
    min_plate_minor_units = excluded.min_plate_minor_units,
    max_redemptions = excluded.max_redemptions, per_phone_limit = excluded.per_phone_limit,
    starts_at = excluded.starts_at, ends_at = excluded.ends_at, active = excluded.active;
end $$;

create or replace function public.set_dish_drop(p_item_id text, p_public_from timestamptz)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_manager() then
    raise exception 'manager only' using errcode = 'insufficient_privilege';
  end if;
  if p_public_from is null then
    delete from public.dish_drops where item_id = p_item_id;
  else
    insert into public.dish_drops (item_id, public_from) values (p_item_id, p_public_from)
    on conflict (item_id) do update set public_from = excluded.public_from;
  end if;
end $$;

-- ── Cancelling: also returns the plate and frees the coupon ──────────────────
-- Same as Module 12, plus those two, plus a ₪0 payment needs no refund.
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

  -- Same lock order as place_order (plate lot, then ingredient id), so the two queue,
  -- never deadlock.
  perform 1 from public.credit_lots
   where id in (select credit_lot_id from public.orders where id = any (v_newly))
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

  -- The unique index makes a repeat a no-op, and only a row actually written adds a plate.
  with returned as (
    insert into public.credit_events (lot_id, delta, reason, order_id)
    select o.credit_lot_id, 1, 'order_return', o.id from public.orders o
     where o.id = any (v_newly) and o.credit_lot_id is not null
    on conflict (order_id, reason) where order_id is not null do nothing
    returning lot_id)
  update public.credit_lots l set plates_left = l.plates_left + r.n
    from (select lot_id, count(*)::integer as n from returned group by lot_id) r
   where l.id = r.lot_id;

  update public.coupon_redemptions set status = 'released'
   where order_id = any (v_newly) and status = 'active';
  return coalesce(cardinality(v_restore), 0);
end $$;

-- ── place_order: Module 12, plus early access and the one discount ───────────
-- New in p_order: coupon_code (optional), use_credit (default true).
-- New error keys: not_released (detail = item), phone_unverified.
-- A bad coupon is answered {refused: coupon_invalid, detail: expired, used_up, already_used,
-- not_first_order, unknown, too_small, too_many_tries}, with no order placed.
-- A coupon the server doesn't pick because a bigger discount won is simply not spent.
create or replace function public.place_order(
  p_order jsonb, p_idempotency_key uuid, p_catalogue_fingerprint text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_existing public.orders;
  v_open public.orders;
  v_new public.orders;
  v_rules record;
  v_type public.order_type;
  v_payment public.payment_method;
  v_volume public.volume_type;
  v_protein text := p_order ->> 'protein_id';
  v_carb text := p_order ->> 'carb_id';
  v_fiber text := p_order ->> 'fiber_id';
  v_signature text := nullif(p_order ->> 'signature_plate_id', '');
  v_title text := nullif(btrim(p_order ->> 'title'), '');
  v_address text := nullif(btrim(p_order ->> 'delivery_address'), '');
  v_phone text := nullif(regexp_replace(coalesce(p_order ->> 'customer_phone', ''), '[\s-]', '', 'g'), '');
  v_coupon_code text := nullif(upper(btrim(p_order ->> 'coupon_code')), '');
  v_use_credit boolean := coalesce((p_order ->> 'use_credit')::boolean, true);
  v_kcal integer;
  v_protein_g numeric;
  v_carbs_g numeric;
  v_fats_g numeric;
  v_quote record;
  v_state record;
  v_component text;
  v_live public.plans;
  v_lot public.credit_lots;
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

  begin
    v_type := (p_order ->> 'order_type')::public.order_type;
    v_payment := (p_order ->> 'payment_method')::public.payment_method;
    v_volume := (p_order ->> 'volume')::public.volume_type;
    v_kcal := (p_order #>> '{nutrition,calories}')::integer;
    v_protein_g := (p_order #>> '{nutrition,protein_g}')::numeric;
    v_carbs_g := (p_order #>> '{nutrition,carbs_g}')::numeric;
    v_fats_g := (p_order #>> '{nutrition,fats_g}')::numeric;
  exception when invalid_text_representation or numeric_value_out_of_range then
    raise exception using errcode = 'P0001', message = 'invalid_payload', detail = sqlerrm;
  end;
  -- Nutrition is display-only (the server doesn't re-run the Atwater engine), so it is
  -- trusted from the phone but held to plausible bounds.
  if v_type is null or v_payment is null or v_volume is null or v_title is null
     or v_kcal is null or v_protein_g is null or v_carbs_g is null or v_fats_g is null
     or v_kcal not between 0 and 5000 or v_protein_g not between 0 and 1000
     or v_carbs_g not between 0 and 1000 or v_fats_g not between 0 and 1000 then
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

  if v_signature is not null and not exists (
    select 1 from public.signature_plates s
     where s.id = v_signature
       and s.protein_id = v_protein and s.carb_id = v_carb and s.fiber_id = v_fiber
  ) then
    raise exception using errcode = 'P0001', message = 'invalid_plate',
      detail = 'chef plate does not match its components';
  end if;

  select * into v_quote from private.quote_plate(v_protein, v_carb, v_fiber, v_volume, v_type);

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

  -- Early access: server clock only, so changing the phone's clock unlocks nothing.
  select d.item_id into v_drop from public.dish_drops d
   where (d.item_id in (v_protein, v_carb, v_fiber)
          -- By its parts, not the id sent: leaving signature_plate_id out can't skip a drop.
          or d.item_id in (select sp.id from public.signature_plates sp
                            where sp.protein_id = v_protein and sp.carb_id = v_carb
                              and sp.fiber_id = v_fiber))
     and d.public_from - make_interval(hours => coalesce(v_live.early_access_hours, 0)) > now()
   limit 1;
  if found then
    raise exception using errcode = 'P0001', message = 'not_released', detail = v_drop;
  end if;

  if v_use_credit then
    select * into v_lot from private.spendable_lots(v_uid) limit 1;
    if v_lot.id is not null then
      select * into v_lot from public.credit_lots where id = v_lot.id for update;
    end if;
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
      if v_refusal is null and v_quote.plate_minor_units < v_coupon.min_plate_minor_units then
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

  select * into v_discount from private.best_discount(v_quote.plate_minor_units,
    (select base_plate_minor_units from public.pricing), v_lot.id is not null,
    coalesce(v_live.member_basis_points, 0), v_coupon.kind, v_coupon.value,
    v_coupon.min_plate_minor_units);
  v_total := v_quote.total_minor_units - v_discount.amount;

  -- The key can't be taken by now (the profile lock serialises this guest, and a key
  -- is per guest), but on conflict still guards a key reused across guests.
  insert into public.orders (idempotency_key, customer_id, customer_name, customer_phone,
    delivery_address, order_type, payment_method, note, total_price_minor_units,
    total_calories, total_protein_g, total_carbs_g, total_fats_g,
    discount_minor_units, discount_source, credit_lot_id)
  values (p_idempotency_key, v_uid, nullif(btrim(p_order ->> 'customer_name'), ''), v_phone,
    v_address, v_type, v_payment, nullif(btrim(p_order ->> 'note'), ''),
    v_total, v_kcal, v_protein_g, v_carbs_g, v_fats_g,
    v_discount.amount, v_discount.source,
    case when v_discount.source = 'credit' then v_lot.id end)
  on conflict (idempotency_key) do nothing
  returning * into v_new;

  if v_new.id is null then
    raise exception using errcode = 'P0001', message = 'idempotency_conflict';
  end if;

  -- Lock every ingredient this plate draws on, always in id order, so two orders that
  -- share an ingredient queue up instead of deadlocking. The second one then sees the
  -- first one's draw before it checks — the "two guests, last portion" race.
  perform 1 from public.raw_ingredients
   where id in (select d.ingredient_id
                  from private.plate_draw(v_protein, v_carb, v_fiber, v_volume) d)
   order by id
     for update;

  -- Selling stops at the safety buffer, checked before the draw (OrderDraft.blockerIn
  -- names the first one, in build order).
  foreach v_component in array array[v_protein, v_carb, v_fiber] loop
    select * into v_state from private.component_state(v_component);
    if v_state.status = 'soldOut' then
      raise exception using errcode = 'P0001', message = 'sold_out',
        detail = v_component, hint = v_state.sold_out_reason;
    end if;
  end loop;

  -- Record what was taken, then take exactly that: an unpaid order holds its portions
  -- until it's paid or expires. The book may go below zero (InventoryLedger.deduct).
  insert into public.order_draws (order_id, ingredient_id, amount_minor_units)
  select v_new.id, d.ingredient_id, d.amount_minor_units
    from private.plate_draw(v_protein, v_carb, v_fiber, v_volume) d;
  update public.raw_ingredients ri
     set stock_minor_units = ri.stock_minor_units - d.amount_minor_units, updated_at = now()
    from public.order_draws d
   where d.order_id = v_new.id and ri.id = d.ingredient_id;

  insert into public.order_items (order_id, item_type, source_signature_plate_id, title,
    protein_id, protein_weight_g, carb_id, carb_weight_g, fiber_id, fiber_weight_g,
    volume_type, price_minor_units)
  values (v_new.id,
    case when v_signature is null then 'CUSTOM_PLATE' else 'CHEF_PLATE' end::public.item_type,
    v_signature, v_title,
    v_protein, private.portion_grams(v_protein, v_volume),
    v_carb, private.portion_grams(v_carb, v_volume),
    v_fiber, private.portion_grams(v_fiber, v_volume),
    v_volume, v_quote.plate_minor_units);

  if v_discount.source = 'credit' then
    update public.credit_lots set plates_left = plates_left - 1 where id = v_lot.id;
    insert into public.credit_events (lot_id, delta, reason, order_id)
    values (v_lot.id, -1, 'spend', v_new.id);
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
    'discount_minor_units', o.discount_minor_units, 'discount_source', o.discount_source);
$$;

-- ── Privileges ───────────────────────────────────────────────────────────────
revoke all on all functions in schema private from public, anon, authenticated;
revoke all on function public.my_offers(), public.check_coupon(text), public.pause_my_plan(),
  public.resume_my_plan(), public.sell_plan(text, text, uuid), public.refund_plan_sale(uuid),
  public.upsert_plan(jsonb), public.upsert_coupon(jsonb),
  public.set_dish_drop(text, timestamptz), public.is_manager()
  from public, anon;
grant execute on function public.my_offers(), public.check_coupon(text), public.pause_my_plan(),
  public.resume_my_plan(), public.sell_plan(text, text, uuid), public.refund_plan_sale(uuid),
  public.upsert_plan(jsonb), public.upsert_coupon(jsonb),
  public.set_dish_drop(text, timestamptz), public.is_manager()
  to authenticated;
