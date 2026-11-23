-- Module 15: welcome deal + stamp card (rewards are coupons, like referral), an order
-- timeline, an activity log written by the database, and the manager's office numbers.
-- my_offers, reward_referral, set_offer_settings, set_stock_count, adjust_stock are
-- replaced with full bodies.

-- ── S1: settings ─────────────────────────────────────────────────────────────
-- 0 turns a program off for newcomers; existing cards and rewards are untouched.
alter table public.offer_settings
  add column if not exists welcome_minor_units integer not null default 1500
    check (welcome_minor_units >= 0),
  add column if not exists welcome_days integer not null default 30
    check (welcome_days between 1 and 366),
  add column if not exists stamp_target integer not null default 8
    check (stamp_target between 0 and 50),
  add column if not exists stamp_signup_bonus integer not null default 1
    check (stamp_signup_bonus >= 0),
  add column if not exists stamp_reward_days integer not null default 60
    check (stamp_reward_days between 1 and 366);
do $$ begin
  alter table public.offer_settings add constraint stamp_bonus_below_target
    check (stamp_target = 0 or stamp_signup_bonus < stamp_target);
exception when duplicate_object then null; end $$;

-- ── S2: one coupon table for every reward ────────────────────────────────────
alter table public.coupons
  add column if not exists reward_kind text check (reward_kind in ('referral', 'welcome', 'stamp'));
update public.coupons set reward_kind = 'referral'
 where reward_for_order is not null and reward_kind is null;
-- One welcome per phone, ever: two devices claiming at once insert one row.
create unique index if not exists coupons_one_welcome_per_phone
  on public.coupons (owner_phone) where reward_kind = 'welcome';
create index if not exists coupons_owner_phone_idx on public.coupons (owner_phone)
  where owner_phone is not null;

-- ── S3: stamp cards and their ledger ─────────────────────────────────────────
-- The card's numbers are a cache of loyalty_events. `target` is fixed when the card is
-- made, so a later settings change never moves a member's finish line.
create table if not exists public.loyalty_cards (
  id uuid primary key default gen_random_uuid(),
  phone text not null unique,
  target integer not null check (target between 1 and 50),
  stamps integer not null default 0,
  lifetime_stamps integer not null default 0 check (lifetime_stamps >= 0),
  rewards_earned integer not null default 0 check (rewards_earned >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint stamps_below_target check (stamps between 0 and target - 1)
);

create table if not exists public.loyalty_events (
  id bigint generated always as identity primary key,
  card_id uuid not null references public.loyalty_cards (id),
  order_id uuid references public.orders (id),
  kind text not null check (kind in ('bonus', 'earn', 'reward')),
  stamps integer not null,
  coupon_id uuid references public.coupons (id),
  at timestamptz not null default now()
);
-- The idempotency keys: an order earns once, a card gets its bonus once.
create unique index if not exists loyalty_events_earn_once
  on public.loyalty_events (order_id) where kind = 'earn';
create unique index if not exists loyalty_events_bonus_once
  on public.loyalty_events (card_id) where kind = 'bonus';
create index if not exists loyalty_events_card_idx on public.loyalty_events (card_id, at desc);

alter table public.loyalty_cards enable row level security;
alter table public.loyalty_events enable row level security;
revoke all on public.loyalty_cards, public.loyalty_events from public, anon, authenticated;

-- ── S7: order timeline ───────────────────────────────────────────────────────
create table if not exists public.order_events (
  id bigint generated always as identity primary key,
  order_id uuid not null references public.orders (id) on delete cascade,
  kind text not null check (kind in ('placed', 'status', 'paid')),
  from_status public.order_status,
  to_status public.order_status,
  actor uuid,
  at timestamptz not null default now()
);
create index if not exists order_events_order_idx on public.order_events (order_id, at);
alter table public.order_events enable row level security;
revoke all on public.order_events from public, anon, authenticated;

create or replace function private.log_order_event()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.order_events (order_id, kind, to_status, actor)
    values (new.id, 'placed', new.status, auth.uid());
    return null;
  end if;
  if new.status is distinct from old.status then
    insert into public.order_events (order_id, kind, from_status, to_status, actor)
    values (new.id, 'status', old.status, new.status, auth.uid());
  end if;
  if new.paid_at is not null and old.paid_at is null then
    insert into public.order_events (order_id, kind, actor) values (new.id, 'paid', auth.uid());
  end if;
  return null;
end $$;
drop trigger if exists orders_log_event on public.orders;
create trigger orders_log_event after insert or update of status, paid_at on public.orders
  for each row execute function private.log_order_event();

-- ── S8: activity log ─────────────────────────────────────────────────────────
-- Only allow-listed columns are copied, as {col: [old, new]}: no customer phone, name or
-- address can land here. A new column is not logged until added to its list.
create table if not exists public.audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor uuid,
  area text not null check (area in ('stock', 'recipe', 'menu', 'prices', 'offers', 'money',
                                     'orders', 'staff')),
  action text not null check (char_length(action) <= 40),
  target text check (char_length(target) <= 200),
  changes jsonb not null default '{}'::jsonb
);
create index if not exists audit_log_area_idx on public.audit_log (area, id desc);
alter table public.audit_log enable row level security;
revoke all on public.audit_log from public, anon, authenticated;

-- Trigger args: area, key columns (comma list), logged columns (comma list).
create or replace function private.audit_row()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_old jsonb := case when tg_op = 'INSERT' then '{}'::jsonb else to_jsonb(old) end;
  v_new jsonb := case when tg_op = 'DELETE' then '{}'::jsonb else to_jsonb(new) end;
  v_row jsonb := case when tg_op = 'DELETE' then v_old else v_new end;
  v_changes jsonb := '{}'::jsonb;
  v_col text;
begin
  -- System-made coupons (referral codes, rewards) would drown the manager's own edits.
  if tg_table_name = 'coupons'
     and (v_row ->> 'owner_phone' is not null or v_row ->> 'referrer_id' is not null) then
    return null;
  end if;
  foreach v_col in array string_to_array(tg_argv[2], ',') loop
    if (v_old -> v_col) is distinct from (v_new -> v_col) then
      v_changes := v_changes || jsonb_build_object(v_col,
        jsonb_build_array(v_old -> v_col, v_new -> v_col));
    end if;
  end loop;
  if v_changes = '{}'::jsonb then return null; end if;
  insert into public.audit_log (actor, area, action, target, changes)
  values (auth.uid(), tg_argv[0], lower(tg_op),
    (select string_agg(v_row ->> k, '/') from unnest(string_to_array(tg_argv[1], ',')) k),
    v_changes);
  return null;
end $$;

do $$
declare
  t record;
begin
  for t in select * from (values
    -- stock_minor_units is logged by set_stock_count/adjust_stock (orders draw it too).
    ('raw_ingredients', 'stock', 'id', 'name_ar,name_en,unit,storage_area,shelf_life_days'),
    ('stock_rails', 'stock', 'id', 'safety_buffer_portions,low_water_mark_portions'),
    ('recipe_lines', 'recipe', 'component_id,ingredient_id', 'amount_minor_units'),
    ('component_settings', 'menu', 'component_id', 'portion_factor,forced_off'),
    ('pricing', 'prices', 'id', 'base_plate_minor_units,athletic_uplift_minor_units,'
      'delivery_fee_minor_units,vat_basis_points,delivery_enabled,card_payment_enabled'),
    ('offer_settings', 'offers', 'id', 'duo_minor_units,family_minor_units,max_plates,'
      'referral_friend_minor_units,referral_reward_minor_units,referral_reward_days,'
      'referral_monthly_cap,welcome_minor_units,welcome_days,stamp_target,stamp_signup_bonus,'
      'stamp_reward_days'),
    ('coupons', 'offers', 'code', 'code,kind,value,first_order_only,min_plate_minor_units,'
      'max_redemptions,per_phone_limit,starts_at,ends_at,active'),
    ('plans', 'offers', 'code', 'name_ar,name_en,price_minor_units,plates,member_basis_points,'
      'early_access_hours,period_days,rollover_cap,is_pack,active,sort_order'),
    ('dish_drops', 'offers', 'item_id', 'item_id,public_from'),
    ('plan_sales', 'money', 'id', 'plan_code,amount_minor_units,refund_minor_units,refunded_at')
  ) as x(tbl, area, keys, cols) loop
    execute format('drop trigger if exists audit_row on public.%I', t.tbl);
    execute format('create trigger audit_row after insert or update or delete on public.%I '
                   'for each row execute function private.audit_row(%L, %L, %L)',
                   t.tbl, t.area, t.keys, t.cols);
  end loop;
end $$;
-- Guests insert their own profile row on sign-up; only a staff flag turning on matters.
drop trigger if exists audit_row on public.profiles;
create trigger audit_row after update of is_staff, is_manager on public.profiles
  for each row execute function private.audit_row('staff', 'id', 'is_staff,is_manager');

-- Cancels by people (not the unpaid-order timer, which would drown the rest).
create or replace function private.audit_cancel()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.cancel_reason is distinct from 'expired' then
    insert into public.audit_log (actor, area, action, target, changes)
    values (auth.uid(), 'orders', 'cancel', new.order_number::text,
      jsonb_build_object('status', jsonb_build_array(old.status, new.status),
                         'cancel_reason', jsonb_build_array(null, new.cancel_reason)));
  end if;
  return null;
end $$;
drop trigger if exists orders_audit_cancel on public.orders;
create trigger orders_audit_cancel after update of status on public.orders
  for each row when (new.status = 'CANCELLED' and old.status is distinct from 'CANCELLED')
  execute function private.audit_cancel();

-- Stock moves only through these two functions now, so each one is logged with its actor.
revoke update on public.raw_ingredients from authenticated;
grant update (name_ar, name_en, unit, storage_area, shelf_life_days, updated_at)
  on public.raw_ingredients to authenticated;
-- Adding or deleting an ingredient row still sets or removes stock: log that amount too.
drop trigger if exists audit_stock_rowlife on public.raw_ingredients;
create trigger audit_stock_rowlife after insert or delete on public.raw_ingredients
  for each row execute function private.audit_row('stock', 'id', 'stock_minor_units');
-- Supabase's default grants include TRUNCATE, which skips RLS and every trigger.
revoke truncate on all tables in schema public from anon, authenticated;

create or replace function public.set_stock_count(p_ingredient text, p_amount_minor_units bigint)
returns bigint language plpgsql volatile security definer set search_path = '' as $$
declare v_old bigint;
begin
  if not public.is_staff() then
    raise exception 'staff only' using errcode = 'insufficient_privilege';
  end if;
  if p_amount_minor_units is null or p_amount_minor_units < 0 then
    raise exception using errcode = 'P0001', message = 'invalid_amount';
  end if;
  select stock_minor_units into v_old from public.raw_ingredients
   where id = p_ingredient for update;
  if not found then
    raise exception 'no such ingredient' using errcode = 'no_data_found';
  end if;
  update public.raw_ingredients
     set stock_minor_units = p_amount_minor_units, updated_at = now()
   where id = p_ingredient;
  insert into public.audit_log (actor, area, action, target, changes)
  values (auth.uid(), 'stock', 'count', p_ingredient,
    jsonb_build_object('stock_minor_units', jsonb_build_array(v_old, p_amount_minor_units)));
  return p_amount_minor_units;
end $$;

create or replace function public.adjust_stock(p_ingredient text, p_delta_minor_units bigint)
returns bigint language plpgsql volatile security definer set search_path = '' as $$
declare v_stock bigint;
begin
  if not public.is_staff() then
    raise exception 'staff only' using errcode = 'insufficient_privilege';
  end if;
  update public.raw_ingredients
     set stock_minor_units = stock_minor_units + p_delta_minor_units, updated_at = now()
   where id = p_ingredient
  returning stock_minor_units into v_stock;
  if v_stock is null then
    raise exception 'no such ingredient' using errcode = 'no_data_found';
  end if;
  insert into public.audit_log (actor, area, action, target, changes)
  values (auth.uid(), 'stock', case when p_delta_minor_units >= 0 then 'delivery' else 'write_off' end,
    p_ingredient, jsonb_build_object('stock_minor_units',
      jsonb_build_array(v_stock - p_delta_minor_units, v_stock)));
  return v_stock;
end $$;

-- Rows are tiny; two years is enough to settle any "who changed this" question.
select cron.schedule('mawzoon-trim-audit', '29 3 * * *',
  $$delete from public.audit_log where at < now() - interval '24 months'$$);

-- ── S4/S5: cards, welcome, stamps ────────────────────────────────────────────
-- The phone's card, made on first need with the sign-up bonus. Null when the program is
-- off and the phone has no card yet. Caller gets the row locked.
create or replace function private.ensure_card(p_phone text)
returns public.loyalty_cards language plpgsql volatile set search_path = '' as $$
declare
  c public.loyalty_cards;
  s public.offer_settings;
begin
  select * into c from public.loyalty_cards where phone = p_phone for update;
  if found then return c; end if;
  select * into strict s from public.offer_settings;
  if s.stamp_target = 0 then return null; end if;
  insert into public.loyalty_cards (phone, target, stamps, lifetime_stamps)
  values (p_phone, s.stamp_target, s.stamp_signup_bonus, s.stamp_signup_bonus)
  on conflict (phone) do nothing
  returning * into c;
  if c.id is not null and s.stamp_signup_bonus > 0 then
    insert into public.loyalty_events (card_id, kind, stamps)
    values (c.id, 'bonus', s.stamp_signup_bonus);
  end if;
  -- A rival made it first: take theirs, under lock.
  select * into c from public.loyalty_cards where phone = p_phone for update;
  return c;
end $$;

-- Mints one owner-bound reward coupon. Codes are random, so retry a clash.
create or replace function private.mint_reward(p_phone text, p_kind text, p_prefix text,
  p_value integer, p_days integer, p_first_order boolean)
returns uuid language plpgsql volatile set search_path = '' as $$
declare
  v_id uuid;
  v_tries integer := 0;
begin
  loop
    insert into public.coupons (code, kind, value, first_order_only, max_redemptions,
      per_phone_limit, ends_at, owner_phone, reward_kind)
    values (private.random_code(p_prefix, 8), 'fixed', p_value, p_first_order, 1, 1,
      now() + make_interval(days => p_days), p_phone, p_kind)
    on conflict do nothing
    returning id into v_id;
    v_tries := v_tries + 1;
    exit when v_id is not null or v_tries >= 5;
    -- The welcome index refusing is not a code clash: stop at once.
    exit when p_kind = 'welcome'
      and exists (select 1 from public.coupons where owner_phone = p_phone and reward_kind = 'welcome');
  end loop;
  return v_id;
end $$;

-- Stamps for one completed order. Idempotent: the card lock queues rival callers and the
-- earn row marks the order done. Plan-credit plates and the plate a stamp reward paid for
-- earn nothing; plates discounted by Duo/Family or another coupon were paid for and earn.
-- Returns the stamps added (0 when not eligible or already done).
create or replace function private.award_stamps(p_order uuid)
returns integer language plpgsql volatile set search_path = '' as $$
declare
  o public.orders;
  c public.loyalty_cards;
  v_phone text;
  v_plates integer;
  v_coupon uuid;
  s public.offer_settings;
begin
  select * into o from public.orders where id = p_order;
  if not found or o.status <> 'COMPLETED' then return 0; end if;
  v_phone := private.verified_phone(o.customer_id);
  if v_phone is null then return 0; end if;
  c := private.ensure_card(v_phone);
  if c.id is null then return 0; end if;
  if exists (select 1 from public.loyalty_events where order_id = p_order and kind = 'earn') then
    return 0;
  end if;
  v_plates := greatest((select count(*) from public.order_items where order_id = p_order)
    - o.discount_plates
    - (select count(*) from public.coupon_redemptions r join public.coupons k on k.id = r.coupon_id
        where r.order_id = p_order and r.status = 'active' and k.reward_kind = 'stamp'), 0);
  insert into public.loyalty_events (card_id, order_id, kind, stamps)
  values (c.id, p_order, 'earn', v_plates);
  c.stamps := c.stamps + v_plates;
  c.lifetime_stamps := c.lifetime_stamps + v_plates;
  if c.stamps >= c.target then
    select * into strict s from public.offer_settings;
  end if;
  while c.stamps >= c.target loop
    v_coupon := private.mint_reward(v_phone, 'stamp', 'FR-',
      (select base_plate_minor_units from public.pricing), s.stamp_reward_days, false);
    if v_coupon is null then
      raise exception 'could not mint a stamp reward for order %', o.order_number;
    end if;
    insert into public.loyalty_events (card_id, order_id, kind, stamps, coupon_id)
    values (c.id, p_order, 'reward', -c.target, v_coupon);
    c.stamps := c.stamps - c.target;
    c.rewards_earned := c.rewards_earned + 1;
  end loop;
  update public.loyalty_cards set stamps = c.stamps, lifetime_stamps = c.lifetime_stamps,
    rewards_earned = c.rewards_earned, updated_at = now()
   where id = c.id;
  return v_plates;
end $$;

-- On handover. A failure never blocks the kitchen; reconcile_stamps picks it up.
create or replace function private.award_stamps_on_complete()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.award_stamps(new.id);
  return null;
exception when others then
  raise warning 'stamps for order % failed: %', new.order_number, sqlerrm;
  return null;
end $$;
drop trigger if exists orders_award_stamps on public.orders;
create trigger orders_award_stamps after update of status on public.orders
  for each row when (new.status = 'COMPLETED' and old.status is distinct from 'COMPLETED')
  execute function private.award_stamps_on_complete();

-- The catch-up: completed orders of the last 7 days with a verified phone and no earn
-- row. Also covers a guest who confirms their number a few days after ordering.
-- p_customer narrows it to one guest (claim_member_perks). Returns orders awarded.
create or replace function private.reconcile_stamps(p_customer uuid default null)
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare
  v_id uuid;
  v_done integer := 0;
begin
  for v_id in
    select o.id from public.orders o
      join auth.users u on u.id = o.customer_id
     where o.status = 'COMPLETED' and o.updated_at > now() - interval '7 days'
       and (p_customer is null or o.customer_id = p_customer)
       and u.phone_confirmed_at is not null and nullif(u.phone, '') is not null
       and not exists (select 1 from public.loyalty_events e
                        where e.order_id = o.id and e.kind = 'earn')
     order by o.updated_at
  loop
    begin
      perform private.award_stamps(v_id);
      v_done := v_done + 1;
    exception when others then
      raise warning 'reconcile stamps for % failed: %', v_id, sqlerrm;
    end;
  end loop;
  return v_done;
end $$;
select cron.schedule('mawzoon-reconcile-stamps', '*/10 * * * *',
  $$select private.reconcile_stamps()$$);

create or replace function private.card_json(c public.loyalty_cards)
returns jsonb language sql stable set search_path = '' as $$
  select case when c.id is null then null else jsonb_build_object('stamps', c.stamps,
    'target', c.target, 'lifetime', c.lifetime_stamps, 'rewards_earned', c.rewards_earned) end;
$$;

-- Called by the app right after the phone is confirmed, and on start when it already is.
-- Idempotent. Answers {eligible:false, reason:'phone_unverified'} or
-- {eligible:true, welcome: ready|used|expired|not_new|off, welcome_coupon, card}.
create or replace function public.claim_member_perks()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_phone text;
  c public.loyalty_cards;
  k public.coupons;
  s public.offer_settings;
  v_state text;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  v_phone := private.verified_phone(v_uid);
  if v_phone is null then
    return jsonb_build_object('eligible', false, 'reason', 'phone_unverified');
  end if;
  select * into strict s from public.offer_settings;
  perform private.reconcile_stamps(v_uid);
  c := private.ensure_card(v_phone);

  select * into k from public.coupons where owner_phone = v_phone and reward_kind = 'welcome';
  if k.id is null and s.welcome_minor_units > 0
     -- Not the typed customer_phone: anyone could type a stranger's number to spoil theirs.
     and not exists (select 1 from public.orders o
                      where o.status <> 'CANCELLED' and o.customer_id = v_uid) then
    perform private.mint_reward(v_phone, 'welcome', 'WL-', s.welcome_minor_units,
      s.welcome_days, true);
    select * into k from public.coupons where owner_phone = v_phone and reward_kind = 'welcome';
  end if;

  v_state := case
    when k.id is null then case when s.welcome_minor_units = 0 then 'off' else 'not_new' end
    when exists (select 1 from public.coupon_redemptions r
                  where r.coupon_id = k.id and r.status = 'active') then 'used'
    when not k.active or k.ends_at <= now() then 'expired'
    else 'ready' end;
  return jsonb_build_object('eligible', true, 'welcome', v_state,
    'welcome_coupon', case when v_state = 'ready' then jsonb_build_object('code', k.code,
      'value', k.value, 'ends_at', k.ends_at) end,
    'card', private.card_json(c));
end $$;

-- Module 14b's reward, now tagged as a referral reward.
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
      owner_phone, reward_for_order, reward_kind)
    values (private.random_code('RW-', 8), 'fixed', s.referral_reward_minor_units, 1, 1,
      now() + make_interval(days => s.referral_reward_days), v_phone, new.id, 'referral')
    on conflict do nothing;
    v_tries := v_tries + 1;
    exit when v_tries >= 5 or exists (select 1 from public.coupons where reward_for_order = new.id);
  end loop;
  return null;
exception when others then
  raise warning 'referral reward for order % failed: %', new.id, sqlerrm;
  return null;
end $$;

-- ── S6: the guest snapshot ───────────────────────────────────────────────────
-- Module 14b's, plus `programs` (what a signed-out guest is offered), `loyalty` (the
-- card, null without a verified phone) and `kind` on each reward.
create or replace function public.my_offers()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_sub public.subscriptions;
  v_live public.plans;
  v_phone text;
  s public.offer_settings;
  c public.loyalty_cards;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  select * into v_sub from public.subscriptions
   where customer_id = v_uid and status = 'active' and period_end > now() limit 1;
  v_live := private.live_plan(v_uid);
  v_phone := private.verified_phone(v_uid);
  select * into strict s from public.offer_settings;
  select * into c from public.loyalty_cards where phone = v_phone;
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
    'programs', jsonb_build_object('welcome_minor_units', s.welcome_minor_units,
      'welcome_days', s.welcome_days, 'stamp_target', s.stamp_target,
      'stamp_signup_bonus', s.stamp_signup_bonus, 'stamp_reward_days', s.stamp_reward_days),
    'loyalty', private.card_json(c),
    -- Soonest to expire first, so checkout offers that one.
    'rewards', coalesce((select jsonb_agg(jsonb_build_object('code', k.code, 'value', k.value,
        'ends_at', k.ends_at, 'kind', k.reward_kind) order by k.ends_at)
      from public.coupons k
     where v_phone is not null and k.owner_phone = v_phone and k.active
       and (k.ends_at is null or k.ends_at > now())
       and not exists (select 1 from public.coupon_redemptions r
                        where r.coupon_id = k.id and r.status = 'active')), '[]'::jsonb));
end $$;

-- Module 14b's, plus the Module 15 keys. Keys left out keep their value.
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
    referral_monthly_cap = coalesce((p ->> 'referral_monthly_cap')::integer, referral_monthly_cap),
    welcome_minor_units = coalesce((p ->> 'welcome_minor_units')::integer, welcome_minor_units),
    welcome_days = coalesce((p ->> 'welcome_days')::integer, welcome_days),
    stamp_target = coalesce((p ->> 'stamp_target')::integer, stamp_target),
    stamp_signup_bonus = coalesce((p ->> 'stamp_signup_bonus')::integer, stamp_signup_bonus),
    stamp_reward_days = coalesce((p ->> 'stamp_reward_days')::integer, stamp_reward_days)
  returning * into s;
  update public.coupons set value = s.referral_friend_minor_units
   where referrer_id is not null and value <> s.referral_friend_minor_units;
end $$;

-- ── S9: the office ───────────────────────────────────────────────────────────
create index if not exists orders_created_idx on public.orders (created_at);
create index if not exists orders_paid_idx on public.orders (paid_at) where paid_at is not null;

create or replace function private.office_guard()
returns void language plpgsql stable set search_path = '' as $$
begin
  if not public.is_manager() then
    raise exception 'manager only' using errcode = 'insufficient_privilege';
  end if;
end $$;

-- Restaurant days, not UTC days: [from 00:00, to + 1 00:00) in Jerusalem, DST-correct.
create or replace function private.local_window(p_from date, p_to date)
returns tstzrange language plpgsql stable set search_path = '' as $$
begin
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception using errcode = 'P0001', message = 'invalid_range';
  end if;
  return tstzrange(p_from::timestamp at time zone 'Asia/Jerusalem',
                   (p_to + 1)::timestamp at time zone 'Asia/Jerusalem', '[)');
end $$;

-- A person is an account: a verified phone belongs to exactly one account (auth.users),
-- so this equals "per phone". Anonymous guests who reinstall count twice.

-- What a discount was, finer than discount_source: which kind of coupon won.
create or replace function private.discount_label(o public.orders)
returns text language sql stable set search_path = '' as $$
  select case when o.discount_source <> 'coupon' then o.discount_source
    else coalesce((select case when k.reward_kind is not null then k.reward_kind
                               when k.referrer_id is not null then 'referral_code'
                               else 'coupon' end
                     from public.coupon_redemptions r join public.coupons k on k.id = r.coupon_id
                    where r.order_id = o.id and r.status = 'active'), 'coupon') end;
$$;

-- Last 2 digits only: enough to tell people apart, not enough to call them.
create or replace function private.phone_tail(p_phone text)
returns text language sql immutable set search_path = '' as $$
  select nullif(right(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), 2), '');
$$;

create or replace function private.office_metrics(w tstzrange)
returns jsonb language sql stable set search_path = '' as $$
  with placed as (
    select o.* from public.orders o where o.created_at <@ w and o.status <> 'CANCELLED'),
  paid as (
    select o.total_price_minor_units from public.orders o
     where o.paid_at <@ w and o.status <> 'CANCELLED'),
  people as (select distinct customer_id from placed),
  lifetime as (
    select o.customer_id, count(*) as n, min(o.created_at) as first_at
      from public.orders o join people p using (customer_id)
     where o.status <> 'CANCELLED' and o.created_at < upper(w)
     group by o.customer_id)
  select jsonb_build_object(
    'collected_minor_units', (select coalesce(sum(total_price_minor_units), 0) from paid),
    'collected_orders', (select count(*) from paid),
    'unpaid_minor_units', (select coalesce(sum(total_price_minor_units), 0) from placed
                            where paid_at is null),
    'unpaid_orders', (select count(*) from placed where paid_at is null),
    'completed_orders', (select count(*) from placed where status = 'COMPLETED'),
    'customers', (select count(*) from people),
    'returning_customers', (select count(*) from lifetime where n >= 2),
    'new_customers', (select count(*) from lifetime where first_at <@ w));
$$;

-- Today/7/30-day numbers, each with the same span one whole week (or weeks) earlier.
create or replace function public.office_summary(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  w tstzrange;
  v_shift integer;
begin
  perform private.office_guard();
  w := private.local_window(p_from, p_to);
  v_shift := ((p_to - p_from) / 7 + 1) * 7;
  return jsonb_build_object(
    'current', private.office_metrics(w),
    'previous', private.office_metrics(private.local_window(p_from - v_shift, p_to - v_shift)),
    'by_hour', (select jsonb_agg(coalesce(n, 0) order by h) from generate_series(0, 23) h
                 left join (select extract(hour from o.created_at at time zone 'Asia/Jerusalem')::int hr,
                                   count(*) n
                              from public.orders o
                             where o.created_at <@ w and o.status <> 'CANCELLED' group by 1) x
                        on x.hr = h),
    'top_plates', coalesce((select jsonb_agg(t order by t.plates desc, t.title) from (
        select i.title, i.source_signature_plate_id as signature_plate_id, count(*) as plates
          from public.order_items i join public.orders o on o.id = i.order_id
         where o.created_at <@ w and o.status <> 'CANCELLED'
         group by i.title, i.source_signature_plate_id
         order by count(*) desc, i.title limit 5) t), '[]'::jsonb),
    'discounts', coalesce((select jsonb_object_agg(label, amount) from (
        select private.discount_label(o) as label, sum(o.discount_minor_units) as amount
          from public.orders o
         where o.created_at <@ w and o.status <> 'CANCELLED' and o.discount_minor_units > 0
         group by 1) d), '{}'::jsonb),
    'cancelled', (select jsonb_build_object(
        'orders', count(*) filter (where cancel_reason is distinct from 'expired'),
        'minor_units', coalesce(sum(total_price_minor_units)
                                  filter (where cancel_reason is distinct from 'expired'), 0),
        'expired_orders', count(*) filter (where cancel_reason = 'expired'))
      from public.orders o where o.created_at <@ w and o.status = 'CANCELLED'),
    -- Did the welcome buy a regular? Guests whose welcome order is in range, and how many
    -- of them ordered again afterwards.
    'welcome', (select jsonb_build_object('redeemed', count(*),
        'minor_units', coalesce(sum(o.discount_minor_units), 0),
        'ordered_again', count(*) filter (where exists (
          select 1 from public.orders o2
           where o2.customer_id = o.customer_id
             and o2.status <> 'CANCELLED' and o2.order_number > o.order_number)))
      from public.orders o
      join public.coupon_redemptions r on r.order_id = o.id and r.status = 'active'
      join public.coupons k on k.id = r.coupon_id and k.reward_kind = 'welcome'
     where o.created_at <@ w and o.status <> 'CANCELLED'));
end $$;

-- From opening the app to sending an order. app_events keeps 90 days (Module 13).
create or replace function public.office_funnel(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w tstzrange;
begin
  perform private.office_guard();
  w := private.local_window(p_from, p_to);
  return (select jsonb_build_object(
      'app_open', count(distinct anon_id) filter (where event = 'app_open'),
      'plate_viewed', count(distinct anon_id) filter (where event = 'plate_viewed'),
      'order_tapped', count(distinct anon_id) filter (where event = 'order_tapped'),
      'order_placed', count(distinct anon_id) filter (where event = 'order_placed'),
      'oldest_event_at', (select min(at) from public.app_events))
    from public.app_events where at <@ w);
end $$;

-- Newest first, by order number (keyset: pass the last row's number to get older ones).
-- p_status: all | active | unpaid | completed | cancelled. p_search: an order number, or
-- the last 2 digits of the guest's phone (no more: the office shows only those 2).
create or replace function public.office_orders(p_from date, p_to date, p_status text default 'all',
  p_search text default null, p_before_number bigint default null, p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  w tstzrange;
  v_digits text := nullif(regexp_replace(coalesce(p_search, ''), '[^0-9]', '', 'g'), '');
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100);
  v_rows jsonb;
begin
  perform private.office_guard();
  w := private.local_window(p_from, p_to);
  if p_status is null or p_status not in ('all', 'active', 'unpaid', 'completed', 'cancelled') then
    raise exception using errcode = 'P0001', message = 'invalid_status';
  end if;
  if v_digits is not null and length(v_digits) > 9 then
    raise exception using errcode = 'P0001', message = 'invalid_search';
  end if;
  select coalesce(jsonb_agg(r order by (r ->> 'order_number')::bigint desc), '[]'::jsonb)
    into v_rows
    from (select jsonb_build_object('id', o.id, 'order_number', o.order_number,
                   'created_at', o.created_at, 'status', o.status, 'paid', o.paid_at is not null,
                   'payment_method', o.payment_method, 'order_type', o.order_type,
                   'plates', (select count(*) from public.order_items i where i.order_id = o.id),
                   'total_minor_units', o.total_price_minor_units,
                   'discount_minor_units', o.discount_minor_units,
                   'discount', private.discount_label(o),
                   'customer_name', o.customer_name,
                   'phone_tail', private.phone_tail(coalesce(private.verified_phone(o.customer_id),
                                                             o.customer_phone)),
                   'customer_orders', (select count(*) from public.orders o2
                                        where o2.customer_id = o.customer_id
                                          and o2.status <> 'CANCELLED')) as r
            from public.orders o
           where o.created_at <@ w
             and (p_before_number is null or o.order_number < p_before_number)
             and case p_status
                   when 'active' then o.status in ('PENDING', 'ACCEPTED', 'ASSEMBLING', 'READY')
                   when 'unpaid' then o.status = 'AWAITING_PAYMENT'
                   when 'completed' then o.status = 'COMPLETED'
                   when 'cancelled' then o.status = 'CANCELLED'
                   else true end
             and (v_digits is null
                  or o.order_number::text = v_digits
                  or (length(v_digits) = 2 and right(regexp_replace(
                        coalesce(private.verified_phone(o.customer_id), o.customer_phone, ''),
                        '[^0-9]', '', 'g'), length(v_digits)) = v_digits))
           order by o.order_number desc
           limit v_limit) x;
  return jsonb_build_object('rows', v_rows,
    'next_before', case when jsonb_array_length(v_rows) = v_limit
                        then v_rows -> (v_limit - 1) -> 'order_number' end);
end $$;

-- One order: plates, timeline (with staff names), payment, and how often this guest orders.
create or replace function public.office_order(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare o public.orders;
begin
  perform private.office_guard();
  select * into o from public.orders where id = p_id;
  if not found then
    raise exception using errcode = 'P0001', message = 'not_found';
  end if;
  return jsonb_build_object('id', o.id, 'order_number', o.order_number,
    'created_at', o.created_at, 'status', o.status, 'order_type', o.order_type,
    'payment_method', o.payment_method, 'paid_at', o.paid_at, 'note', o.note,
    'cancel_reason', o.cancel_reason, 'total_minor_units', o.total_price_minor_units,
    'discount_minor_units', o.discount_minor_units, 'discount', private.discount_label(o),
    'customer_name', o.customer_name,
    'phone_tail', private.phone_tail(coalesce(private.verified_phone(o.customer_id), o.customer_phone)),
    'customer_orders', (select count(*) from public.orders o2
                         where o2.customer_id = o.customer_id and o2.status <> 'CANCELLED'),
    'plates', coalesce((select jsonb_agg(jsonb_build_object('title', i.title,
        'item_type', i.item_type, 'signature_plate_id', i.source_signature_plate_id,
        'protein_id', i.protein_id, 'carb_id', i.carb_id, 'fiber_id', i.fiber_id,
        'volume', i.volume_type, 'price_minor_units', i.price_minor_units) order by i.id)
      from public.order_items i where i.order_id = o.id), '[]'::jsonb),
    -- Orders placed before Module 15 have no events: the app shows created_at alone.
    'events', coalesce((select jsonb_agg(jsonb_build_object('kind', e.kind,
        'from_status', e.from_status, 'to_status', e.to_status, 'at', e.at,
        'actor_name', p.full_name, 'by_staff', coalesce(p.is_staff, false)) order by e.at, e.id)
      from public.order_events e left join public.profiles p on p.id = e.actor
     where e.order_id = o.id), '[]'::jsonb),
    'payments', coalesce((select jsonb_agg(jsonb_build_object('method', y.method,
        'provider', y.provider, 'amount_minor_units', y.amount_minor_units, 'status', y.status,
        'staff_name', p.full_name, 'at', y.created_at) order by y.created_at)
      from public.payments y left join public.profiles p on p.id = y.staff_id
     where y.order_id = o.id), '[]'::jsonb));
end $$;

-- p_sort: spend | recent | away (no order for 30 days). Aggregates every order per call:
-- fine for one restaurant (tens of thousands of rows); revisit with a rollup past that.
create or replace function public.office_customers(p_sort text default 'spend',
  p_offset integer default 0, p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100);
  v_offset integer := least(greatest(coalesce(p_offset, 0), 0), 10000);
begin
  perform private.office_guard();
  if p_sort is null or p_sort not in ('spend', 'recent', 'away') then
    raise exception using errcode = 'P0001', message = 'invalid_sort';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('key_kind', c.key_kind,
      'name', c.name, 'phone_tail', private.phone_tail(c.phone), 'orders', c.orders,
      'spent_minor_units', c.spent, 'first_at', c.first_at, 'last_at', c.last_at,
      'stamps', case when lc.id is null then null else jsonb_build_object('stamps', lc.stamps,
                     'target', lc.target) end)
      order by case p_sort when 'spend' then -c.spent else null end,
               case p_sort when 'spend' then null else c.last_at end desc), '[]'::jsonb)
    from (select o.customer_id,
                 case when k.phone is null then 'account' else 'phone' end as key_kind,
                 k.phone,
                 (array_agg(o.customer_name order by o.created_at desc)
                    filter (where nullif(btrim(o.customer_name), '') is not null))[1] as name,
                 count(*) as orders,
                 coalesce(sum(o.total_price_minor_units) filter (where o.paid_at is not null), 0) as spent,
                 min(o.created_at) as first_at, max(o.created_at) as last_at
            from public.orders o
           cross join lateral (select private.verified_phone(o.customer_id) as phone) k
           where o.status <> 'CANCELLED'
           group by o.customer_id, k.phone
          having p_sort <> 'away' or max(o.created_at) < now() - interval '30 days'
           order by case p_sort when 'spend' then -coalesce(sum(o.total_price_minor_units)
                                                    filter (where o.paid_at is not null), 0) end,
                    case p_sort when 'spend' then null else max(o.created_at) end desc
           offset v_offset limit v_limit) c
    left join public.loyalty_cards lc on lc.phone = c.phone);
end $$;

-- Newest first, keyset on id. p_area null = everything.
create or replace function public.office_activity(p_area text default null,
  p_before_id bigint default null, p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100);
  v_rows jsonb;
begin
  perform private.office_guard();
  if p_area is not null and p_area not in ('stock', 'recipe', 'menu', 'prices', 'offers',
                                            'money', 'orders', 'staff') then
    raise exception using errcode = 'P0001', message = 'invalid_area';
  end if;
  select coalesce(jsonb_agg(r order by (r ->> 'id')::bigint desc), '[]'::jsonb) into v_rows
    from (select jsonb_build_object('id', a.id, 'at', a.at, 'actor_name', p.full_name,
                   'area', a.area, 'action', a.action, 'target', a.target,
                   'changes', a.changes) as r
            from public.audit_log a left join public.profiles p on p.id = a.actor
           where (p_area is null or a.area = p_area)
             and (p_before_id is null or a.id < p_before_id)
           order by a.id desc limit v_limit) x;
  return jsonb_build_object('rows', v_rows,
    'next_before', case when jsonb_array_length(v_rows) = v_limit
                        then v_rows -> (v_limit - 1) -> 'id' end);
end $$;

-- ── S10: morning prep ────────────────────────────────────────────────────────
-- Average draw per ingredient over the last 4 same weekdays that had orders. Fewer than
-- 3 such days answers enough_history:false rather than a guess.
create or replace function public.prep_forecast()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_today date := (now() at time zone 'Asia/Jerusalem')::date;
  v_days integer;
begin
  if not public.is_staff() then
    raise exception 'staff only' using errcode = 'insufficient_privilege';
  end if;
  select count(*) into v_days from (
    select distinct (o.created_at at time zone 'Asia/Jerusalem')::date as d
      from public.orders o
     where o.status <> 'CANCELLED'
       and (o.created_at at time zone 'Asia/Jerusalem')::date
           in (v_today - 7, v_today - 14, v_today - 21, v_today - 28)) x;
  if v_days < 3 then
    return jsonb_build_object('enough_history', false, 'days', v_days);
  end if;
  return jsonb_build_object('enough_history', true, 'days', v_days,
    'items', coalesce((select jsonb_agg(jsonb_build_object('ingredient_id', g.id,
        'name_ar', g.name_ar, 'name_en', g.name_en, 'unit', g.unit,
        'average_minor_units', round(t.total / v_days)::bigint, 'stock_minor_units', g.stock_minor_units)
        order by g.storage_area, g.id)
      from (select d.ingredient_id, sum(d.amount_minor_units) as total
              from public.order_draws d join public.orders o on o.id = d.order_id
             where o.status <> 'CANCELLED'
               and (o.created_at at time zone 'Asia/Jerusalem')::date
                   in (v_today - 7, v_today - 14, v_today - 21, v_today - 28)
             group by d.ingredient_id) t
      join public.raw_ingredients g on g.id = t.ingredient_id), '[]'::jsonb));
end $$;

-- ── Grants ───────────────────────────────────────────────────────────────────
revoke all on all functions in schema private from public, anon, authenticated;
revoke all on function public.claim_member_perks(), public.office_summary(date, date),
  public.office_funnel(date, date), public.office_orders(date, date, text, text, bigint, integer),
  public.office_order(uuid), public.office_customers(text, integer, integer),
  public.office_activity(text, bigint, integer), public.prep_forecast()
  from public, anon;
grant execute on function public.claim_member_perks(), public.office_summary(date, date),
  public.office_funnel(date, date), public.office_orders(date, date, text, text, bigint, integer),
  public.office_order(uuid), public.office_customers(text, integer, integer),
  public.office_activity(text, bigint, integer), public.prep_forecast()
  to authenticated;
