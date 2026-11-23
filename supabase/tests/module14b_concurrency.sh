#!/usr/bin/env bash
# Real two-connection races on Module 14b (one session can't fake these).
#   1. Two plates left: a 2-plate and a 1-plate order at once; plates spent exactly once.
#   2. A cashier cancels a 2-lot plan order while the guest orders again: no deadlock,
#      each plate returned once and spent once.
#   3. Two friends handed their food at once, referrer one short of the cap: one reward.
# Commits zz_m14b.* rows and deletes them on exit.
# Run: DB_URL=... bash supabase/tests/module14b_concurrency.sh  (defaults to ~/.config/mawzoon/db_url)
set -euo pipefail
DB="${DB_URL:-$(cat ~/.config/mawzoon/db_url)}"
q() { psql "$DB" -X -q -A -t -v ON_ERROR_STOP=1 "$@"; }
TMP="$(mktemp -d)"
U1=eeeeeeee-0000-0000-0000-0000000000e1
R=eeeeeeee-0000-0000-0000-0000000000e2
F1=eeeeeeee-0000-0000-0000-0000000000e3
F2=eeeeeeee-0000-0000-0000-0000000000e4
S1=eeeeeeee-0000-0000-0000-0000000000e5
USERS="'$U1', '$R', '$F1', '$F2'"
CAP="$(q -c "select referral_monthly_cap from public.offer_settings")"

db_cleanup() {
  q >/dev/null <<SQL
update public.offer_settings set referral_monthly_cap = $CAP;
delete from public.coupons where reward_for_order in (select id from public.orders where customer_id in ($USERS));
delete from public.credit_events where lot_id in (select id from public.credit_lots where customer_id in ($USERS));
delete from public.coupon_redemptions where order_id in (select id from public.orders where customer_id in ($USERS));
-- Module 15: stamp cards and rewards of these test phones.
delete from public.loyalty_events where card_id in (select id from public.loyalty_cards
  where phone in (select phone from auth.users where id in ($USERS)));
delete from public.loyalty_cards where phone in (select phone from auth.users where id in ($USERS));
delete from public.coupons where reward_kind in ('welcome', 'stamp')
  and owner_phone in (select phone from auth.users where id in ($USERS));
delete from public.coupons where code = 'ZZM14BREF';
delete from public.payments where order_id in (select id from public.orders where customer_id in ($USERS));
delete from public.orders where customer_id in ($USERS);
delete from public.credit_lots where customer_id in ($USERS);
delete from public.plan_sales where customer_id in ($USERS);
delete from public.subscriptions where customer_id in ($USERS);
delete from auth.users where id in ($USERS, '$S1');
delete from public.menu_components where component_id like 'zz_m14b.%';
delete from public.raw_ingredients where id like 'zz_m14b.%';
SQL
}
trap 'db_cleanup; rm -rf "$TMP"' EXIT
db_cleanup

q >/dev/null <<SQL
insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('$U1', 'authenticated', 'authenticated', false, '972509980001', now()),
  ('$R', 'authenticated', 'authenticated', false, '972509980002', now()),
  ('$F1', 'authenticated', 'authenticated', false, '972509980003', now()),
  ('$F2', 'authenticated', 'authenticated', false, '972509980004', now()),
  ('$S1', 'authenticated', 'authenticated', false, null, null);
update public.profiles set is_staff = true where id = '$S1';
insert into public.menu_components values ('zz_m14b.protein', 'protein', 0, 100),
  ('zz_m14b.carb', 'smartCarb', 0, 100), ('zz_m14b.fiber', 'vitalFiber', 0, 100);
insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units)
values ('zz_m14b.side', 'جانب', 'Side', 'gram', 'dryStore', 100000000);
insert into public.recipe_lines values ('zz_m14b.protein', 'zz_m14b.side', 1000),
  ('zz_m14b.carb', 'zz_m14b.side', 1000), ('zz_m14b.fiber', 'zz_m14b.side', 1000);
insert into public.coupons (code, kind, value, first_order_only, referrer_id)
values ('ZZM14BREF', 'fixed', 1500, true, '$R');
SQL

FP="$(q -c "select catalogue_fingerprint from public.pricing")"
PLATE='{"volume":"STANDARD","title":"race","protein_id":"zz_m14b.protein","carb_id":"zz_m14b.carb","fiber_id":"zz_m14b.fiber","nutrition":{"calories":500,"protein_g":40,"carbs_g":40,"fats_g":10}}'
order() { # $1 = plate count, $2 = extra order fields (with trailing comma)
  local plates="$PLATE"; for _ in $(seq 2 "$1"); do plates="$plates,$PLATE"; done
  echo "{\"order_type\":\"PICKUP\",\"payment_method\":\"counter\",${2:-}\"plates\":[$plates]}"
}

# Runs one call as $1 inside a transaction held open $3 seconds, so its rival must wait.
# Prints the answer, or the error message.
held() { held_sql "$1" "select $2" "$3"; }
held_sql() {
  { q 2>&1 <<SQL || true
begin;
select set_config('request.jwt.claims', '{"sub":"$1","role":"authenticated"}', true) \gset ignored_
$2;
select pg_sleep($3) \gset ignored_
commit;
SQL
  } | grep -vE '^\s*$' | sed -E 's/^psql:[^ ]+ ERROR: +//' | head -1
}
as() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\"}', false);"; }
fail() { echo "FAIL: $1"; exit 1; }

# 1. Two plates left, a 2-plate and a 1-plate order at once.
q >/dev/null <<SQL
$(as "$S1")
select public.sell_plan('0509980001', 'week_pack', gen_random_uuid());
update public.credit_lots set plates_left = 2 where customer_id = '$U1';
SQL
held "$U1" "public.place_order('$(order 2)'::jsonb, gen_random_uuid(), '$FP')" 1 > "$TMP/a" &
sleep 0.3
held "$U1" "public.place_order('$(order 1)'::jsonb, gen_random_uuid(), '$FP')" 0 > "$TMP/b" &
wait
LEFT="$(q -c "select plates_left from public.credit_lots where customer_id = '$U1'")"
USED="$(q -c "select coalesce(sum(discount_plates), 0) from public.orders where customer_id = '$U1'")"
SPENT="$(q -c "select -coalesce(sum(delta), 0) from public.credit_events e join public.credit_lots l on l.id = e.lot_id where l.customer_id = '$U1' and e.reason = 'spend'")"
[ "$LEFT" = 0 ] && [ "$USED" = 2 ] && [ "$SPENT" = 2 ] \
  || fail "two plates left: left=$LEFT used=$USED spent=$SPENT | $(cat "$TMP/a") | $(cat "$TMP/b")"
echo "ok: two plates left, spent exactly once across rival orders"

# 2. Cancel of a 2-lot order racing a new order by the same guest.
q >/dev/null <<SQL
select private.cancel_orders(array_agg(id), 'staff') from public.orders where customer_id = '$U1';
delete from public.credit_events where lot_id in (select id from public.credit_lots where customer_id = '$U1');
delete from public.payments where order_id in (select id from public.orders where customer_id = '$U1');
delete from public.orders where customer_id = '$U1';
update public.credit_lots set plates_left = 1 where customer_id = '$U1';
$(as "$S1")
select public.sell_plan('0509980001', 'week_pack', gen_random_uuid());
update public.credit_lots set plates_left = 1, expires_at = expires_at + interval '1 day'
 where customer_id = '$U1' and plates_total = 5 and plates_left = 5;
SQL
q -c "$(as "$U1") select public.place_order('$(order 2)'::jsonb, gen_random_uuid(), '$FP');" >/dev/null
OLD="$(q -c "select id from public.orders where customer_id = '$U1'")"
LOTS="$(q -c "select count(*) from public.credit_events where order_id = '$OLD' and reason = 'spend'")"
[ "$LOTS" = 2 ] || fail "setup: the first order should spend from 2 lots, got $LOTS"
held "$S1" "private.cancel_orders(array['$OLD'::uuid], 'staff')" 1 > "$TMP/a" &
sleep 0.3
held "$U1" "public.place_order('$(order 2)'::jsonb, gen_random_uuid(), '$FP')" 0 > "$TMP/b" &
wait
grep -qi deadlock "$TMP/a" "$TMP/b" && fail "deadlock: $(cat "$TMP/a") | $(cat "$TMP/b")"
LEFT="$(q -c "select sum(plates_left) from public.credit_lots where customer_id = '$U1'")"
NEW="$(q -c "select discount_plates from public.orders where customer_id = '$U1' and id <> '$OLD'")"
[ "$LEFT" = 0 ] && [ "$NEW" = 2 ] \
  || fail "cancel vs order: left=$LEFT new_plates=$NEW | $(cat "$TMP/a") | $(cat "$TMP/b")"
echo "ok: cancel returns to both lots while a new order waits, then spends them"

# 3. Two friends handed over at once; the referrer is one reward short of the cap.
q >/dev/null <<SQL
update public.offer_settings set referral_monthly_cap = 1;
$(as "$F1")
select public.place_order('$(order 1 '"coupon_code":"ZZM14BREF",')'::jsonb, gen_random_uuid(), '$FP');
$(as "$F2")
select public.place_order('$(order 1 '"coupon_code":"ZZM14BREF",')'::jsonb, gen_random_uuid(), '$FP');
$(as "$S1")
select public.mark_paid_counter(id) from public.orders where customer_id in ('$F1', '$F2');
update public.orders set status = 'ACCEPTED' where customer_id in ('$F1', '$F2');
update public.orders set status = 'ASSEMBLING' where customer_id in ('$F1', '$F2');
update public.orders set status = 'READY' where customer_id in ('$F1', '$F2');
SQL
REDEEMED="$(q -c "select count(*) from public.coupon_redemptions r join public.coupons c on c.id = r.coupon_id where c.code = 'ZZM14BREF' and r.status = 'active'")"
[ "$REDEEMED" = 2 ] || fail "setup: both friends should hold the code, got $REDEEMED"
held_sql "$S1" "update public.orders set status = 'COMPLETED' where customer_id = '$F1' returning 1" 1 > "$TMP/a" &
sleep 0.3
held_sql "$S1" "update public.orders set status = 'COMPLETED' where customer_id = '$F2' returning 1" 0 > "$TMP/b" &
wait
DONE="$(q -c "select count(*) from public.orders where customer_id in ('$F1', '$F2') and status = 'COMPLETED'")"
REWARDS="$(q -c "select count(*) from public.coupons where owner_phone = '972509980002' and reward_for_order is not null")"
[ "$DONE" = 2 ] && [ "$REWARDS" = 1 ] \
  || fail "referral cap: completed=$DONE rewards=$REWARDS | $(cat "$TMP/a") | $(cat "$TMP/b")"
echo "ok: two friends at once, cap holds at one reward"
echo "MODULE 14B CONCURRENCY OK"
