#!/usr/bin/env bash
# Real two-connection races on Module 15 (one session can't fake these).
#   1. Two devices claim the welcome for one phone at once: one coupon, one card, one bonus.
#   2. Two orders of one card handed over at once, card one stamp short: one reward, no lost stamp.
#   3. The handover trigger and the catch-up job on the same order: one earn row.
# Commits zz_m15.* rows and deletes them on exit.
# Run: DB_URL=... bash supabase/tests/module15_concurrency.sh  (defaults to ~/.config/mawzoon/db_url)
set -euo pipefail
DB="${DB_URL:-$(cat ~/.config/mawzoon/db_url)}"
q() { psql "$DB" -X -q -A -t -v ON_ERROR_STOP=1 "$@"; }
TMP="$(mktemp -d)"
U1=fafafafa-0000-0000-0000-0000000000f1
U2=fafafafa-0000-0000-0000-0000000000f2
S1=fafafafa-0000-0000-0000-0000000000f5
USERS="'$U1', '$U2'"
PHONES="'972509150001', '972509150002'"

db_cleanup() {
  q >/dev/null <<SQL
delete from public.loyalty_events where card_id in (select id from public.loyalty_cards where phone in ($PHONES));
delete from public.loyalty_cards where phone in ($PHONES);
delete from public.coupon_redemptions where order_id in (select id from public.orders where customer_id in ($USERS));
delete from public.coupons where owner_phone in ($PHONES);
delete from public.payments where order_id in (select id from public.orders where customer_id in ($USERS));
delete from public.orders where customer_id in ($USERS);
delete from auth.users where id in ($USERS, '$S1');
delete from public.menu_components where component_id like 'zz_m15.%';
delete from public.raw_ingredients where id like 'zz_m15.%';
SQL
}
trap 'db_cleanup; rm -rf "$TMP"' EXIT
db_cleanup

q >/dev/null <<SQL
insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('$U1', 'authenticated', 'authenticated', false, '972509150001', now()),
  ('$U2', 'authenticated', 'authenticated', false, '972509150002', now()),
  ('$S1', 'authenticated', 'authenticated', false, null, null);
update public.profiles set is_staff = true where id = '$S1';
insert into public.menu_components values ('zz_m15.protein', 'protein', 0, 100),
  ('zz_m15.carb', 'smartCarb', 0, 100), ('zz_m15.fiber', 'vitalFiber', 0, 100);
insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units)
values ('zz_m15.side', 'جانب', 'Side', 'gram', 'dryStore', 100000000);
insert into public.recipe_lines values ('zz_m15.protein', 'zz_m15.side', 1000),
  ('zz_m15.carb', 'zz_m15.side', 1000), ('zz_m15.fiber', 'zz_m15.side', 1000);
SQL

FP="$(q -c "select catalogue_fingerprint from public.pricing")"
PLATE='{"volume":"STANDARD","title":"race","protein_id":"zz_m15.protein","carb_id":"zz_m15.carb","fiber_id":"zz_m15.fiber","nutrition":{"calories":500,"protein_g":40,"carbs_g":40,"fats_g":10}}'
ORDER="{\"order_type\":\"PICKUP\",\"payment_method\":\"counter\",\"plates\":[$PLATE]}"

# Runs SQL as $1 inside a transaction held open $3 seconds, so its rival must wait.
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
# Places a 1-plate order for $1 and moves it to READY (paid by the cashier).
ready_order() {
  q -c "$(as "$1") select public.place_order('$ORDER'::jsonb, gen_random_uuid(), '$FP') ->> 'order_id';" | tail -1
}
to_ready() {
  q >/dev/null <<SQL
$(as "$S1")
select public.mark_paid_counter('$1');
update public.orders set status = 'ACCEPTED' where id = '$1';
update public.orders set status = 'ASSEMBLING' where id = '$1';
update public.orders set status = 'READY' where id = '$1';
SQL
}

# 1. Two devices, one phone, claiming at once.
held_sql "$U1" "select public.claim_member_perks() ->> 'welcome'" 1 > "$TMP/a" &
sleep 0.3
held_sql "$U1" "select public.claim_member_perks() ->> 'welcome'" 0 > "$TMP/b" &
wait
WELCOMES="$(q -c "select count(*) from public.coupons where owner_phone = '972509150001' and reward_kind = 'welcome'")"
CARDS="$(q -c "select count(*) from public.loyalty_cards where phone = '972509150001'")"
BONUS="$(q -c "select count(*) from public.loyalty_events e join public.loyalty_cards c on c.id = e.card_id where c.phone = '972509150001' and e.kind = 'bonus'")"
[ "$WELCOMES" = 1 ] && [ "$CARDS" = 1 ] && [ "$BONUS" = 1 ] \
  || fail "double claim: welcomes=$WELCOMES cards=$CARDS bonus=$BONUS | $(cat "$TMP/a") | $(cat "$TMP/b")"
echo "ok: two devices claim at once, one welcome, one card, one bonus"

# 2. Card one stamp short; two of its orders handed over at once.
# One unpaid order per guest at a time: pay each before placing the next.
A="$(ready_order "$U1")"; to_ready "$A"
B="$(ready_order "$U1")"; to_ready "$B"
q -c "update public.loyalty_cards set stamps = 7, lifetime_stamps = 7 where phone = '972509150001'" >/dev/null
held_sql "$S1" "update public.orders set status = 'COMPLETED' where id = '$A' returning 1" 1 > "$TMP/a" &
sleep 0.3
held_sql "$S1" "update public.orders set status = 'COMPLETED' where id = '$B' returning 1" 0 > "$TMP/b" &
wait
CARD="$(q -c "select stamps || '/' || lifetime_stamps || '/' || rewards_earned from public.loyalty_cards where phone = '972509150001'")"
FREE="$(q -c "select count(*) from public.coupons where owner_phone = '972509150001' and reward_kind = 'stamp'")"
[ "$CARD" = "1/9/1" ] && [ "$FREE" = 1 ] \
  || fail "two handovers: card(stamps/lifetime/rewards)=$CARD free=$FREE | $(cat "$TMP/a") | $(cat "$TMP/b")"
echo "ok: two handovers at once, one free plate, no stamp lost"

# 3. The catch-up job runs while the handover is still open.
q -c "$(as "$U2") select public.claim_member_perks();" >/dev/null
C="$(ready_order "$U2")"
to_ready "$C"
held_sql "$S1" "update public.orders set status = 'COMPLETED' where id = '$C' returning 1" 1 > "$TMP/a" &
sleep 0.3
q -c "select private.reconcile_stamps()" > "$TMP/b" 2>&1 || true
wait
EARNS="$(q -c "select count(*) from public.loyalty_events where order_id = '$C' and kind = 'earn'")"
STAMPS="$(q -c "select stamps from public.loyalty_cards where phone = '972509150002'")"
[ "$EARNS" = 1 ] && [ "$STAMPS" = 2 ] \
  || fail "trigger vs catch-up: earns=$EARNS stamps=$STAMPS | $(cat "$TMP/a") | $(cat "$TMP/b")"
echo "ok: trigger and catch-up on one order, one earn row"
echo "MODULE 15 CONCURRENCY OK"
