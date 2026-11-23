-- Module 16 D1: a guest deletes their own account (Apple 5.1.1(v), Google Play).
-- Receipts stay 7 years for tax with name/phone/address wiped; the rest of the person goes.
-- A deleted phone leaves only a hash, so delete-and-rejoin can't farm the welcome deal,
-- the sign-up stamp or first-order coupons. Errors: not_signed_in, staff_account,
-- active_order, refund_pending; erase_customer adds manager_only, not_found.

-- ── Receipts outlive their customer ──────────────────────────────────────────
alter table public.orders alter column customer_id drop not null;
alter table public.orders add column if not exists erased_at timestamptz;
alter table public.plan_sales alter column customer_id drop not null;
alter table public.subscriptions alter column customer_id drop not null;
alter table public.credit_lots alter column customer_id drop not null;

-- An erased delivery order no longer has the phone/address a live one needs.
alter table public.orders drop constraint if exists delivery_needs_address,
  add constraint delivery_needs_address check (order_type = 'PICKUP' or erased_at is not null
    or nullif(btrim(delivery_address), '') is not null);
alter table public.orders drop constraint if exists delivery_needs_phone,
  add constraint delivery_needs_phone check (order_type = 'PICKUP' or erased_at is not null
    or nullif(btrim(customer_phone), '') is not null);

-- ── The hashed phone ─────────────────────────────────────────────────────────
-- Keyed (HMAC): ~10^8 Israeli mobiles make a plain hash reversible by any staff login that
-- can read coupons. The key never leaves `private`. Never change it: old marks stop matching.
-- Still personal data in the policy (fraud prevention), trimmed after 7 years like receipts.
create table if not exists private.mark_key (
  id boolean primary key default true check (id),
  k bytea not null
);
revoke all on private.mark_key from public, anon, authenticated;
insert into private.mark_key (k) values (extensions.gen_random_bytes(32)) on conflict (id) do nothing;

create or replace function private.phone_mark(p_phone text)
returns text language sql stable security definer set search_path = '' as $$
  select 'erased:' || encode(extensions.hmac(convert_to(private.normal_phone(p_phone), 'UTF8'),
    (select k from private.mark_key), 'sha256'), 'hex');
$$;

create table if not exists private.erased_phones (
  mark text primary key,
  erased_at timestamptz not null default now()
);
revoke all on private.erased_phones from public, anon, authenticated;

create or replace function private.phone_erased(p_phone text)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_phone is not null
     and exists (select 1 from private.erased_phones where mark = private.phone_mark(p_phone));
$$;

-- The phone and its hash: per-phone limits keep counting what the deleted account used.
create or replace function private.phone_keys(p_phone text)
returns text[] language sql stable set search_path = '' as $$
  select case when p_phone is null then array[]::text[]
              else array[p_phone, private.phone_mark(p_phone)] end;
$$;

-- After 7 years the hash goes from all three places (the policy's promise). A per-row
-- placeholder, not one shared value: the one-welcome-per-phone index would refuse a repeat.
create or replace function private.trim_erased_phones()
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare
  v_marks text[];
begin
  select coalesce(array_agg(mark), array[]::text[]) into v_marks
    from private.erased_phones where erased_at < now() - interval '7 years';
  update public.coupons set owner_phone = 'erased:' || id::text where owner_phone = any(v_marks);
  update public.coupon_redemptions set phone = 'erased' where phone = any(v_marks);
  delete from private.erased_phones where mark = any(v_marks);
  return cardinality(v_marks);
end $$;
revoke all on function private.trim_erased_phones() from public, anon, authenticated;
select cron.schedule('mawzoon-trim-erased', '41 3 * * *', $$select private.trim_erased_phones()$$);

-- ── Module 14b's coupon_refusal: per-phone checks also see the hash ──────────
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
           where r.coupon_id = c.id and r.phone = any(private.phone_keys(p_phone))
             and r.status = 'active') >= c.per_phone_limit
      then 'already_used'
    when c.first_order_only and (
           private.phone_erased(p_phone)
           or exists (select 1 from public.orders o
                    where o.customer_id = p_uid and o.status <> 'CANCELLED')
           or exists (select 1 from public.coupon_redemptions r
                       join public.coupons k on k.id = r.coupon_id
                      where r.phone = any(private.phone_keys(p_phone)) and r.status = 'active'
                        and k.first_order_only))
      then 'not_first_order'
  end;
$$;

-- ── Module 15's ensure_card: a returning phone starts at 0, no sign-up bonus ─
-- Also no card for a phone mid-delete: the owner's profile lock waits for erase_account's
-- FOR UPDATE, then finds the row gone, so a racing claim or stamp award can't put the plain
-- phone back. Same lock order as erase_account (profile, then card): no deadlock.
create or replace function private.ensure_card(p_phone text)
returns public.loyalty_cards language plpgsql volatile set search_path = '' as $$
declare
  c public.loyalty_cards;
  s public.offer_settings;
  v_bonus integer;
begin
  perform 1 from public.profiles p
   where p.id = (select u.id from auth.users u
                  where u.phone = p_phone and u.phone_confirmed_at is not null)
     for key share;
  if not found then return null; end if;
  select * into c from public.loyalty_cards where phone = p_phone for update;
  if found then return c; end if;
  select * into strict s from public.offer_settings;
  if s.stamp_target = 0 then return null; end if;
  v_bonus := case when private.phone_erased(p_phone) then 0 else s.stamp_signup_bonus end;
  insert into public.loyalty_cards (phone, target, stamps, lifetime_stamps)
  values (p_phone, s.stamp_target, v_bonus, v_bonus)
  on conflict (phone) do nothing
  returning * into c;
  if c.id is not null and v_bonus > 0 then
    insert into public.loyalty_events (card_id, kind, stamps)
    values (c.id, 'bonus', v_bonus);
  end if;
  -- A rival made it first: take theirs, under lock.
  select * into c from public.loyalty_cards where phone = p_phone for update;
  return c;
end $$;

-- ── Module 15's claim_member_perks: no second welcome for a returning phone ──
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
     and not private.phone_erased(v_phone)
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

-- ── Module 15's office_customers: deleted people are not a customer row ──────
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
           where o.status <> 'CANCELLED' and o.customer_id is not null
           group by o.customer_id, k.phone
          having p_sort <> 'away' or max(o.created_at) < now() - interval '30 days'
           order by case p_sort when 'spend' then -coalesce(sum(o.total_price_minor_units)
                                                    filter (where o.paid_at is not null), 0) end,
                    case p_sort when 'spend' then null else max(o.created_at) end desc
           offset v_offset limit v_limit) c
    left join public.loyalty_cards lc on lc.phone = c.phone);
end $$;

-- ── Earlier functions that met a null customer_id ────────────────────────────
-- Module 12's cancel_order: `<>` let a null customer through; now `is distinct from`.
create or replace function public.cancel_order(p_order_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_staff boolean := public.is_staff();
  v_status public.order_status;
  v_customer uuid;
  v_restored integer;
begin
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  -- A second cancel waits on this lock, then sees CANCELLED and restores nothing.
  select status, customer_id into v_status, v_customer
    from public.orders where id = p_order_id for update;
  if not found or (v_customer is distinct from v_uid and not v_staff) then
    -- Same answer whether the order is missing or someone else's: no enumeration.
    raise exception using errcode = 'P0001', message = 'not_found';
  end if;
  if v_status = 'CANCELLED' then
    return jsonb_build_object('status', 'CANCELLED', 'restored', false);
  end if;
  if not v_staff and v_status <> 'AWAITING_PAYMENT' then
    raise exception using errcode = 'P0001', message = 'too_late_to_cancel';
  end if;
  -- COMPLETED is refused by guard_order_status inside cancel_orders.
  v_restored := private.cancel_orders(array[p_order_id],
                  case when v_customer = v_uid and not v_staff then 'guest' else 'staff' end);
  return jsonb_build_object('status', 'CANCELLED', 'restored', v_restored > 0);
end $$;

-- Module 14's refund_plan_sale: an erased customer's member discounts can't be matched
-- (null = null), so the refund came out whole. Nobody left to pay back anyway.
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
  if v_sale.customer_id is null then
    raise exception using errcode = 'P0001', message = 'customer_erased';
  end if;
  perform 1 from public.profiles where id = v_sale.customer_id for no key update;
  perform 1 from public.credit_lots where customer_id = v_sale.customer_id order by id for update;
  select * into v_sale from public.plan_sales where id = p_sale_id for update;
  -- Erased while this call waited on the locks.
  if v_sale.customer_id is null then
    raise exception using errcode = 'P0001', message = 'customer_erased';
  end if;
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

-- Module 15's reward_referral: the monthly cap also counts rewards kept under the hash, so
-- deleting and rejoining doesn't reset it.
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
                          where owner_phone = any(private.phone_keys(v_phone))
                            and reward_for_order is not null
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

-- Module 15's office_metrics: erased orders are not one extra customer.
create or replace function private.office_metrics(w tstzrange)
returns jsonb language sql stable set search_path = '' as $$
  with placed as (
    select o.* from public.orders o where o.created_at <@ w and o.status <> 'CANCELLED'),
  paid as (
    select o.total_price_minor_units from public.orders o
     where o.paid_at <@ w and o.status <> 'CANCELLED'),
  people as (select distinct customer_id from placed where customer_id is not null),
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

-- ── erase_account: the one copy both entry points share ──────────────────────
-- One transaction (all or nothing). The profile row lock queues a double tap and blocks a
-- racing place_order (its FK check needs that row), so no order can slip in mid-delete.
create or replace function private.erase_account(v_uid uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_phone text;
  v_mark text;
  p public.profiles;
  v_orders uuid[];
begin
  select * into p from public.profiles where id = v_uid for update;
  -- Staff rows are history the owner relies on; the owner removes staff.
  if p.is_staff or p.is_manager
     or exists (select 1 from public.plan_sales where staff_id = v_uid or refunded_by = v_uid)
     or exists (select 1 from public.payments where staff_id = v_uid) then
    raise exception using errcode = 'P0001', message = 'staff_account';
  end if;
  if exists (select 1 from public.orders where customer_id = v_uid
              and status not in ('COMPLETED', 'CANCELLED')) then
    raise exception using errcode = 'P0001', message = 'active_order';
  end if;
  -- After erasing we could no longer tell who the money goes back to.
  if exists (select 1 from public.payments pay join public.orders o on o.id = pay.order_id
              where o.customer_id = v_uid and pay.status = 'needs_refund') then
    raise exception using errcode = 'P0001', message = 'refund_pending';
  end if;

  v_phone := private.verified_phone(v_uid);
  v_mark := case when v_phone is null then null else private.phone_mark(v_phone) end;
  v_orders := array(select id from public.orders where customer_id = v_uid);

  if v_phone is not null then
    insert into private.erased_phones (mark) values (v_mark)
    on conflict (mark) do update set erased_at = now();

    delete from public.loyalty_events
     where card_id in (select id from public.loyalty_cards where phone = v_phone);
    delete from public.loyalty_cards where phone = v_phone;

    update public.coupon_redemptions set phone = v_mark where phone = v_phone;
    -- Rewards stay as dead rows under the hash, not deleted: the referral monthly cap and
    -- one-welcome-per-phone keep counting them across delete-and-rejoin.
    update public.coupons set owner_phone = v_mark, active = false where owner_phone = v_phone;
  end if;

  -- The referral code: dead, and owner_phone set too, so coupon_refusal says 'unknown' and
  -- the activity log skips it. Friends who already used it keep their discount.
  update public.coupons
     set referrer_id = null, active = false,
         owner_phone = coalesce(v_mark, 'erased:' || v_uid::text)
   where referrer_id = v_uid;

  -- A phone verified before a number change, on this account's own orders.
  update public.coupon_redemptions set phone = private.phone_mark(phone)
   where order_id = any(v_orders) and phone not like 'erased:%';
  update public.payments set raw = null where order_id = any(v_orders);
  -- Only the guest's own timeline: what a former staffer did on others' orders stays.
  update public.order_events set actor = null where order_id = any(v_orders) and actor = v_uid;
  -- Not a status change: none of the orders' status triggers fire. A fresh idempotency key:
  -- place_order's replay check compares customer_id with <>, which a null slips past.
  update public.orders
     set customer_id = null, customer_name = null, customer_phone = null,
         delivery_address = null, note = null, erased_at = now(),
         idempotency_key = gen_random_uuid()
   where id = any(v_orders);
  -- Unused prepaid meals are forfeited; the confirm sheet says so and offers a refund contact.
  update public.subscriptions set customer_id = null, status = 'ended' where customer_id = v_uid;
  update public.plan_sales set customer_id = null where customer_id = v_uid;
  update public.credit_lots set customer_id = null where customer_id = v_uid;
  delete from private.coupon_attempts where user_id = v_uid;

  -- Cascades: profiles, app_events, and Supabase's own identities/sessions.
  delete from auth.users where id = v_uid;
  return jsonb_build_object('ok', true);
end $$;

-- In the app: Account → Delete my account.
create or replace function public.delete_my_account()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  return private.erase_account(auth.uid());
end $$;

-- The web path (Google Play needs one): a guest emails, the manager confirms by SMS that
-- the number is theirs, then erases it here. Two steps so a typo can't erase a stranger:
-- without p_confirm it only shows who that is. Logged with the last digits, not the phone.
drop function if exists public.erase_customer(text);
create or replace function public.erase_customer(p_phone text, p_confirm boolean default false)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid;
  v_answer jsonb;
begin
  if not public.is_manager() then
    raise exception using errcode = 'P0001', message = 'manager_only';
  end if;
  select u.id into v_uid from auth.users u
   where u.phone = private.normal_phone(p_phone) and u.phone_confirmed_at is not null;
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_found';
  end if;
  if not p_confirm then
    return (select jsonb_build_object('preview', true, 'phone_tail', private.phone_tail(p_phone),
        'orders', count(*), 'last_order_number', max(o.order_number),
        'last_order_at', max(o.created_at))
      from public.orders o where o.customer_id = v_uid and o.status <> 'CANCELLED');
  end if;
  v_answer := private.erase_account(v_uid);
  insert into public.audit_log (actor, area, action, target)
  values (auth.uid(), 'staff', 'erase_customer', private.phone_tail(p_phone));
  return v_answer;
end $$;

revoke all on function public.delete_my_account(), public.erase_customer(text, boolean)
  from public, anon;
grant execute on function public.delete_my_account(), public.erase_customer(text, boolean)
  to authenticated;
revoke all on function private.erase_account(uuid), private.phone_mark(text),
  private.phone_erased(text), private.phone_keys(text) from public, anon, authenticated;
