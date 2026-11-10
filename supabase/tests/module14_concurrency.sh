#!/usr/bin/env bash
# Real two-connection races on the money in Module 14 (one session can't fake these).
#   1. One guest, one plate left, two orders at once: one uses the plate, one pays full.
#   2. Two guests, a coupon with one use left: one gets it, the other coupon_invalid.
#   3. Two cashiers sell with the same key at once: one sale, plates given once.
# Commits zz_m14.* rows and deletes them on exit.
# Run: DB_URL=... bash supabase/tests/module14_concurrency.sh  (defaults to ~/.config/mawzoon/db_url)
set -euo pipefail
DB="${DB_URL:-$(cat ~/.config/mawzoon/db_url)}"
q() { psql "$DB" -X -q -A -t -v ON_ERROR_STOP=1 "$@"; }
TMP="$(mktemp -d)"
U1=dddddddd-0000-0000-0000-0000000000d1
U2=dddddddd-0000-0000-0000-0000000000d2
S1=dddddddd-0000-0000-0000-0000000000d5

db_cleanup() {
  q >/dev/null <<SQL
delete from public.credit_events where lot_id in (select id from public.credit_lots where customer_id in ('$U1', '$U2'));
delete from public.coupon_redemptions where coupon_id in (select id from public.coupons where code = 'ZZM14ONE');
delete from public.payments where order_id in (select id from public.orders where customer_id in ('$U1', '$U2'));
delete from public.orders where customer_id in ('$U1', '$U2');
delete from public.credit_lots where customer_id in ('$U1', '$U2');
delete from public.plan_sales where customer_id in ('$U1', '$U2');
delete from public.subscriptions where customer_id in ('$U1', '$U2');
delete from public.coupons where code = 'ZZM14ONE';
delete from auth.users where id in ('$U1', '$U2', '$S1');
delete from public.menu_components where component_id like 'zz_m14.%';
delete from public.raw_ingredients where id like 'zz_m14.%';
SQL
}
trap 'db_cleanup; rm -rf "$TMP"' EXIT
db_cleanup

q >/dev/null <<SQL
insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('$U1', 'authenticated', 'authenticated', false, '972509990001', now()),
  ('$U2', 'authenticated', 'authenticated', false, '972509990002', now()),
  ('$S1', 'authenticated', 'authenticated', false, null, null);
update public.profiles set is_staff = true where id = '$S1';
insert into public.menu_components values ('zz_m14.protein', 'protein', 0, 100),
  ('zz_m14.carb', 'smartCarb', 0, 100), ('zz_m14.fiber', 'vitalFiber', 0, 100);
insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units)
values ('zz_m14.side', 'جانب', 'Side', 'gram', 'dryStore', 100000000);
insert into public.recipe_lines values ('zz_m14.protein', 'zz_m14.side', 1000),
  ('zz_m14.carb', 'zz_m14.side', 1000), ('zz_m14.fiber', 'zz_m14.side', 1000);
insert into public.coupons (code, kind, value, max_redemptions) values ('ZZM14ONE', 'fixed', 1000, 1);
SQL

FP="$(q -c "select catalogue_fingerprint from public.pricing")"
plate() {
  echo "{\"order_type\":\"PICKUP\",\"payment_method\":\"counter\",\"volume\":\"STANDARD\",\"title\":\"race\",
\"protein_id\":\"zz_m14.protein\",\"carb_id\":\"zz_m14.carb\",\"fiber_id\":\"zz_m14.fiber\",${1:-}
\"nutrition\":{\"calories\":500,\"protein_g\":40,\"carbs_g\":40,\"fats_g\":10}}"
}

# Runs one call as $1 inside a transaction held open $3 seconds, so its rival must wait.
# Prints the answer, or the error message.
held() {
  { q 2>&1 <<SQL || true
begin;
select set_config('request.jwt.claims', '{"sub":"$1","role":"authenticated"}', true) \gset ignored_
select $2;
select pg_sleep($3) \gset ignored_
commit;
SQL
  } | grep -vE '^\s*$' | sed -E 's/^psql:[^ ]+ ERROR: +//' | head -1
}
fail() { echo "FAIL: $1"; exit 1; }

# 1. One plate left, two orders at once.
q >/dev/null <<SQL
select set_config('request.jwt.claims', '{"sub":"$S1","role":"authenticated"}', false);
select public.sell_plan('0509990001', 'week_pack', gen_random_uuid());
update public.credit_lots set plates_left = 1 where customer_id = '$U1';
SQL
held "$U1" "public.place_order('$(plate)'::jsonb, gen_random_uuid(), '$FP')" 1 > "$TMP/a" &
sleep 0.3
held "$U1" "public.place_order('$(plate)'::jsonb, gen_random_uuid(), '$FP')" 0 > "$TMP/b" &
wait
LEFT="$(q -c "select plates_left from public.credit_lots where customer_id = '$U1'")"
SPENT="$(q -c "select count(*) from public.orders where customer_id = '$U1' and discount_source = 'credit'")"
FULL="$(q -c "select count(*) from public.orders where customer_id = '$U1' and discount_source = 'none' and total_price_minor_units = 4900")"
[ "$LEFT" = 0 ] && [ "$SPENT" = 1 ] && [ "$FULL" = 1 ] \
  || fail "last plate: left=$LEFT spent=$SPENT full=$FULL | $(cat "$TMP/a") | $(cat "$TMP/b")"
echo "ok: last plate spent once, the other order paid full price"

# 2. One coupon use left, two guests at once. Race 1's unpaid order goes first, or it
# (not the coupon) would refuse U1.
q >/dev/null <<SQL
select private.cancel_orders(array_agg(id), 'staff') from public.orders
 where customer_id = '$U1' and status = 'AWAITING_PAYMENT';
SQL
held "$U1" "public.place_order('$(plate '"use_credit":false,"coupon_code":"ZZM14ONE",')'::jsonb, gen_random_uuid(), '$FP')" 1 > "$TMP/a" &
sleep 0.3
held "$U2" "public.place_order('$(plate '"coupon_code":"ZZM14ONE",')'::jsonb, gen_random_uuid(), '$FP')" 0 > "$TMP/b" &
wait
USED="$(q -c "select count(*) from public.coupon_redemptions r join public.coupons c on c.id = r.coupon_id where c.code = 'ZZM14ONE' and r.status = 'active'")"
grep -q '"discount_source": "coupon"' "$TMP/a" || fail "first in line should win: $(cat "$TMP/a")"
[ "$USED" = 1 ] || fail "coupon overrun: used=$USED | $(cat "$TMP/a") | $(cat "$TMP/b")"
grep -q '"refused": "coupon_invalid"' "$TMP/b" || fail "loser should hear coupon_invalid: $(cat "$TMP/b")"
echo "ok: last coupon use redeemed once"

# 3. Two cashiers, one key.
KEY="$(uuidgen | tr 'A-Z' 'a-z')"
held "$S1" "public.sell_plan('0509990002', 'plates_12', '$KEY')" 1 > "$TMP/a" &
sleep 0.3
held "$S1" "public.sell_plan('0509990002', 'plates_12', '$KEY')" 0 > "$TMP/b" &
wait
SALES="$(q -c "select count(*) from public.plan_sales where idempotency_key = '$KEY'")"
PLATES="$(q -c "select coalesce(sum(plates_left), 0) from public.credit_lots where customer_id = '$U2'")"
[ "$SALES" = 1 ] && [ "$PLATES" = 12 ] || fail "double sale: sales=$SALES plates=$PLATES"
echo "ok: same-key sale gives plates once"
echo "MODULE 14 CONCURRENCY OK"
