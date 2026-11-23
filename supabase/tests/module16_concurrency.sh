#!/usr/bin/env bash
# Real two-connection races on Module 16's delete_my_account (one session can't fake these).
#   1. Delete holds the profile lock; the same guest's order arrives: the order fails, no
#      order is left pointing at nobody.
#   2. An order is mid-placement; delete arrives: delete waits, then refuses (active_order).
#   3. Two devices delete at once: both answer ok, the account is gone once.
#   4. A second device claims rewards mid-delete: no card with the plain phone comes back.
# Commits zz16 rows and deletes them on exit.
# Run: DB_URL=... bash supabase/tests/module16_concurrency.sh
set -euo pipefail
# Commits rows: never defaults to the shared dev project.
DB="${DB_URL:?set DB_URL to a throwaway database}"
q() { psql "$DB" -X -q -A -t -v ON_ERROR_STOP=1 "$@"; }
TMP="$(mktemp -d)"
U1=16161616-0000-0000-0000-000000000001
U2=16161616-0000-0000-0000-000000000002
U3=16161616-0000-0000-0000-000000000003
U4=16161616-0000-0000-0000-000000000004
USERS="'$U1', '$U2', '$U3', '$U4'"
PHONES="'972509160001', '972509160002', '972509160003', '972509160004'"

db_cleanup() {
  q >/dev/null <<SQL
delete from public.orders where id in (select order_id from public.order_items where title = 'zz16');
delete from public.loyalty_events where card_id in (select id from public.loyalty_cards where phone in ($PHONES));
delete from public.loyalty_cards where phone in ($PHONES);
delete from public.coupons where owner_phone in ($PHONES)
   or owner_phone in (select private.phone_mark(p) from unnest(array[$PHONES]) p);
delete from private.erased_phones where mark in (select private.phone_mark(p) from unnest(array[$PHONES]) p);
delete from auth.users where id in ($USERS);
delete from public.menu_components where component_id like 'zz16.%';
delete from public.raw_ingredients where id like 'zz16.%';
SQL
}
trap 'db_cleanup; rm -rf "$TMP"' EXIT
db_cleanup

q >/dev/null <<SQL
insert into auth.users (id, aud, role, is_anonymous, phone, phone_confirmed_at) values
  ('$U1', 'authenticated', 'authenticated', false, '972509160001', now()),
  ('$U2', 'authenticated', 'authenticated', false, '972509160002', now()),
  ('$U3', 'authenticated', 'authenticated', false, '972509160003', now()),
  ('$U4', 'authenticated', 'authenticated', false, '972509160004', now());
insert into public.menu_components values ('zz16.protein', 'protein', 0, 100),
  ('zz16.carb', 'smartCarb', 0, 100), ('zz16.fiber', 'vitalFiber', 0, 100);
insert into public.raw_ingredients (id, name_ar, name_en, unit, storage_area, stock_minor_units)
values ('zz16.side', 'جانب', 'Side', 'gram', 'dryStore', 100000000);
insert into public.recipe_lines values ('zz16.protein', 'zz16.side', 1000),
  ('zz16.carb', 'zz16.side', 1000), ('zz16.fiber', 'zz16.side', 1000);
SQL

FP="$(q -c "select catalogue_fingerprint from public.pricing")"
PLATE='{"volume":"STANDARD","title":"zz16","protein_id":"zz16.protein","carb_id":"zz16.carb","fiber_id":"zz16.fiber","nutrition":{"calories":500,"protein_g":40,"carbs_g":40,"fats_g":10}}'
ORDER_SQL="select public.place_order('{\"order_type\":\"PICKUP\",\"payment_method\":\"counter\",\"plates\":[$PLATE]}'::jsonb, gen_random_uuid(), '$FP')"
DELETE_SQL="select public.delete_my_account()"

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
fail() { echo "FAIL: $1"; exit 1; }

# 1. Delete first, order second.
held_sql "$U1" "$DELETE_SQL" 2 > "$TMP/d1" &
sleep 0.5
held_sql "$U1" "$ORDER_SQL" 0 > "$TMP/o1"
wait
grep -q '"ok": true' "$TMP/d1" || fail "race 1 delete: $(cat "$TMP/d1")"
grep -q 'foreign key' "$TMP/o1" || fail "race 1 order should fail, got: $(cat "$TMP/o1")"
[ "$(q -c "select count(*) from public.order_items where title = 'zz16'")" = 0 ] \
  || fail "race 1 left an order behind"
echo "ok 1: an order racing a delete fails cleanly"

# 2. Order first, delete second.
held_sql "$U2" "$ORDER_SQL" 2 > "$TMP/o2" &
sleep 0.5
held_sql "$U2" "$DELETE_SQL" 0 > "$TMP/d2"
wait
grep -q 'order_id' "$TMP/o2" || fail "race 2 order: $(cat "$TMP/o2")"
grep -q 'active_order' "$TMP/d2" || fail "race 2 delete should refuse, got: $(cat "$TMP/d2")"
[ "$(q -c "select count(*) from auth.users where id = '$U2'")" = 1 ] || fail "race 2 deleted anyway"
echo "ok 2: a delete racing an order waits, then refuses"

# 3. Two deletes at once.
held_sql "$U3" "$DELETE_SQL" 2 > "$TMP/d3a" &
sleep 0.5
held_sql "$U3" "$DELETE_SQL" 0 > "$TMP/d3b"
wait
grep -q '"ok": true' "$TMP/d3a" || fail "race 3 first: $(cat "$TMP/d3a")"
grep -q '"ok": true' "$TMP/d3b" || fail "race 3 second: $(cat "$TMP/d3b")"
[ "$(q -c "select count(*) from auth.users where id = '$U3'")" = 0 ] || fail "race 3 account remains"
echo "ok 3: two deletes at once both answer ok"

# 4. Claim mid-delete.
q -c "select set_config('request.jwt.claims', '{\"sub\":\"$U4\",\"role\":\"authenticated\"}', false); select public.claim_member_perks();" >/dev/null
[ "$(q -c "select count(*) from public.loyalty_cards where phone = '972509160004'")" = 1 ] || fail "race 4 setup: no card"
held_sql "$U4" "$DELETE_SQL" 2 > "$TMP/d4" &
sleep 0.5
held_sql "$U4" "select public.claim_member_perks()" 0 > "$TMP/c4"
wait
grep -q '"ok": true' "$TMP/d4" || fail "race 4 delete: $(cat "$TMP/d4")"
[ "$(q -c "select count(*) from public.loyalty_cards where phone = '972509160004'")" = 0 ] \
  || fail "race 4 put the plain phone back on a card (claim answered: $(cat "$TMP/c4"))"
echo "ok 4: a claim racing a delete leaves no plain phone behind"
