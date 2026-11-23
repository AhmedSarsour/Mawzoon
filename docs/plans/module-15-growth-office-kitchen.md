# Module 15 — Deals people can find, the owner's office, the kitchen pull list

Status: **S1–S10 (server, Opus) and G1–G8, M1–M6, K1–K4 (app, Sonnet) shipped and tested. Nothing deployed.** Review round 1 applied (see bottom).
Module 14 committed as `398daa1` (not deployed).
Mockup: https://claude.ai/code/artifact/e9616106-9e87-498f-8a81-bb9d584268a3 (frame IDs match the item IDs below).

Ahmed's decisions (2026-11-10): stamp card (not points), ₪15 welcome deal on first order after phone sign-in,
deals + account as top-bar pills (not a bottom tab bar), commit Module 14 first (done).

## Shipped by Opus (2026-11-10): S1–S10

Migration `supabase/migrations/20261110120000_module15_loyalty_office.sql` (applies on top of Module 14b; idempotent).
Tests: `supabase/tests/module15_loyalty_office.sql` (~70 checks, rolls back), `supabase/tests/module15_concurrency.sh`
(3 races). `module14b_concurrency.sh` cleanup now also removes Module 15 rows. All 11 SQL suites + 4 race scripts green
on a throwaway local Supabase (ports 564xx).

**API the app calls (all JSON; money in minor units, agorot):**
- `claim_member_perks()` → `{eligible:false, reason:'phone_unverified'}` or `{eligible:true, welcome:
  'ready'|'used'|'expired'|'not_new'|'off', welcome_coupon:{code,value,ends_at}|null (only when ready), card:{stamps,
  target, lifetime, rewards_earned}|null}`. Idempotent; call after verifying and on start when `phone_verified`.
- `my_offers()` adds `programs {welcome_minor_units, welcome_days, stamp_target, stamp_signup_bonus,
  stamp_reward_days}` (for the signed-out cards), `loyalty` (= card above, or null) and `rewards[].kind`
  (`welcome`|`stamp`|`referral`). Rewards are ordinary coupon codes: checkout sends them as `coupon_code`.
- Manager only (`'manager only'` error otherwise): `office_summary(p_from date, p_to date)` →
  `{current, previous, by_hour[24], top_plates[{title, signature_plate_id, plates}], discounts{label: minor},
  cancelled{orders, minor_units, expired_orders}, welcome{redeemed, minor_units, ordered_again}}`; `current`/`previous`
  = `{collected_minor_units, collected_orders, unpaid_minor_units, unpaid_orders, completed_orders, customers,
  returning_customers, new_customers}`. `previous` is the same span shifted back whole weeks.
  Discount labels: `bundle`, `credit` (plan plates), `member`, `welcome`, `stamp`, `referral` (reward),
  `referral_code` (friend's code), `coupon` (manager's).
- `office_funnel(p_from, p_to)` → `{app_open, plate_viewed, order_tapped, order_placed, oldest_event_at}` (distinct
  people; `app_events` keeps 90 days).
- `office_orders(p_from, p_to, p_status 'all'|'active'|'unpaid'|'completed'|'cancelled', p_search, p_before_number,
  p_limit ≤100)` → `{rows[{id, order_number, created_at, status, paid, payment_method, order_type, plates,
  total_minor_units, discount_minor_units, discount, customer_name, phone_tail, customer_orders}], next_before}`.
  Search = order number, or exactly the last 2 phone digits. `phone_tail` is 2 digits; full phones never leave the server.
- `office_order(p_id)` → order fields + `plates[]`, `events[{kind placed|status|paid, from_status, to_status, at,
  actor_name, by_staff}]`, `payments[{method, provider, amount_minor_units, status, staff_name, at}]`,
  `customer_orders`, `phone_tail`. Orders from before Module 15 have empty `events`: show `created_at` alone.
- `office_customers(p_sort 'spend'|'recent'|'away', p_offset, p_limit)` → `[{key_kind 'phone'|'account', name,
  phone_tail, orders, spent_minor_units, first_at, last_at, stamps{stamps,target}|null}]`.
- `office_activity(p_area null|'stock'|'recipe'|'menu'|'prices'|'offers'|'money'|'orders'|'staff', p_before_id,
  p_limit)` → `{rows[{id, at, actor_name (null = system), area, action, target, changes{col:[old,new]}}],
  next_before}`. Actions: `insert`/`update`/`delete`, `count`/`delivery`/`write_off` (stock), `cancel` (orders).
- Staff: `prep_forecast()` → `{enough_history:false, days}` or `{enough_history:true, days, items[{ingredient_id,
  name_ar, name_en, unit, average_minor_units, stock_minor_units}]}`.
- `set_offer_settings` accepts the 5 new keys (S1). Range errors: `invalid_range`, `invalid_status`, `invalid_search`,
  `invalid_sort`, `invalid_area`, `invalid_amount` (negative `set_stock_count`) (all `P0001`, message = code).

**Changed from the plan, and why:**
- **Guests who confirm their phone up to 7 days after ordering get stamps for those orders.** The 10-min catch-up job
  scans completed orders of the last 7 days by the account's *current* verified phone; telling "verified at completion
  time" apart would need `auth.users.phone_confirmed_at`, which Supabase can rewrite on re-verification. Generous,
  honest, and `claim_member_perks` runs the catch-up for the caller at once.
- **A customer is an account, not a phone.** A verified phone belongs to exactly one `auth.users` row, so grouping by
  `customer_id` equals grouping by phone and avoids a per-order lookup. Anonymous reinstalls still count twice.
- **Direct stock edits are blocked for staff** (`revoke update` on `raw_ingredients`, column grant back for name/unit/
  storage/shelf life). The app only moves stock through `set_stock_count`/`adjust_stock` (checked in
  `lib/services/supabase_back_office.dart`), which now write the log themselves. The planned "skip flag inside
  place_order" approach would have needed editing two huge functions and couldn't tell callers apart.
- Welcome cohort "ordered again" compares `order_number`, not `created_at` (same-instant orders were missed; caught by
  the test).
- `prep_forecast` rounds the average to whole minor units.
- **Security review (rls-auditor) fixes:** adding/deleting an ingredient row now logs its stock (staff could otherwise
  insert an ingredient with any stock unlogged); `TRUNCATE` revoked from `anon`/`authenticated` on every public table
  (skips RLS and triggers); "not new" checks only the caller's own account, **not** the typed `customer_phone` (anyone
  could type a stranger's number to spoil their welcome); phone search is exactly 2 digits (4 let a manager work out
  more than the screen shows); `set_stock_count` refuses negatives. Accepted risk: a guest whose old orders were on an
  anonymous account (reinstall, never verified) gets the welcome when they first verify; still one per phone.
- Logged tables: `raw_ingredients` (not stock), `stock_rails`, `recipe_lines`, `component_settings`, `pricing`,
  `offer_settings`, `coupons` (manager-made only), `plans`, `dish_drops`, `plan_sales`, `profiles.is_staff/is_manager`,
  orders cancelled by people (not the unpaid timer).

**Proof of failure** (bug put back → test failed → restored → green): second welcome per phone allowed; plan plates
earning; the free plate earning; settings rewriting card targets; no catch-up; system coupons logged; office open to
non-managers; 4-digit phone tail; cohort by timestamp; staff able to write stock directly; forecast on thin history;
expired cancels logged; "collected" counting unpaid orders; new-ingredient stock unlogged; negative counts; typed phone
blocking a welcome; 4-digit search; TRUNCATE open (SQL suite, 18/18 caught; the TRUNCATE check was vacuous at first
and was fixed). Card row lock removed → race 2
lost a stamp and minted 2 free plates (race script).

**Not proven by a test:** the welcome unique index under a true race (the card lock already serialises two claims, so
race 1 passes without it; the index is backstop, proven by a direct double mint). `audit_log` 24-month trim and the
10-min cron schedule (cron jobs exist; not run in tests).

## Shipped by Sonnet: G1–G8, M1–M6, K1–K4 ✅

All app code. `flutter analyze`: 0 errors (infos only). `flutter test`: 1342 passed. Server untouched.

**Where things are**
- G6: `OffersSnapshot.programs/loyalty`, `OfferReward.kind`, `claimPerks()` on `OffersGateway`; wire in `offers_wire.dart`.
  `OffersController` claims once per run when `phoneVerified` (a dropped call retries on the next load) and `load(again: true)`
  queues a refresh if a load is in flight. `verifyPhoneAndClaim` (`offers/presentation/verify_flow.dart`) is the one way to
  verify anywhere (G5): plans screen, checkout, deals, account.
- G1: `DealsAccountActions` + `WelcomeMicroLine` (`deals_entry.dart`) in premium `_TopBar` and on the builder home.
  Badge = `usableRewards` only. Micro line only when signed out and `programs.welcomeOn`.
- G2: `deals_screen.dart`; `StampGrid` (`stamp_card.dart`, RTL, pop plays once, off under reduce-motion).
- G3/G4: `features/account/` (`account_sheet.dart`, `past_order.dart` incl. `rebuildOrder`, `missingNote`);
  `HistoryOrder` is named so to avoid the existing `PastOrder` in `guest_habits.dart`. Orders read straight from `orders`
  (`supabase_order_history.dart`, `history_wire.dart`); `OrderGatewayScope.history`. `OrderFlow.openAccount/checkoutPlates`.
- G7: auto-apply in `checkout_sheet.dart` (`_maybeAutoApply`), `autoReward`, `stampsEarned`, `stampLine` (`deal_copy.dart`).
- G8: `_StampPending` in `order_status_screen.dart`.
- M1–M6: `office.dart` (models, `OfficeGateway`, `OfferSettingsAdmin`), `office_copy.dart`, `office_wire.dart`,
  `supabase_office.dart`, `office_*_screen.dart`, `offer_settings_panel.dart`, `maskPhone` in `core/validation/mask_phone.dart`.
- K1–K4: `pull_list.dart` (+ `lowStock`), `pull_list_panel.dart` (panel, strip, low-stock strip, `PrepCard`),
  `prep_forecast.dart`, `supabase_prep.dart`.

**Changed from the plan, and why**
- **Auto-apply picks the reward that runs out first** (welcome or stamp), not "the biggest": nothing is lost by using it.
  A referral reward stays a tap chip (the guest may be saving it). Removing the auto reward sticks for that cart
  (`CheckoutResult.rewardDeclined`); a swipe-dismiss of the sheet forgets it. The tap chip returns to undo.
- **Duo/Family tiles** close the deals screen and open the normal checkout (its "add a plate" row names the saving). They do not
  scroll or focus that row. Tiles are inert on the builder home (it sells one plate).
- **Receipt stamp**: whether a stamp-card plate was free is known only to the phone that placed the order (`TrackedOrder.
  redeemsStampReward`); a reopened order assumes not. Pending count is drawn only up to the card's free slots.
- **Deals/account entry stays beside the old home chips** (plans, invite, early access) rather than replacing them; they hide
  themselves when irrelevant. Remove the duplicates later if the home feels busy.
- **Offline**: `OffersScope.online` (from `ServerMenuAvailability.reachable`) greys "confirm my number".
- **Office range** uses the phone's date, not Jerusalem's. `OfficeRange.span` is the one place to change.
- **Activity stock quantities** are shown raw (no unit): the log has none. Ingredient ids are resolved to names via the catalogue.
- **Manager header**: the 7 tabs scroll horizontally (right-aligned as before). `ManagerTab.today..activity` are manager-only.
- **Kitchen goldens** (4 PNGs) were regenerated on purpose: Next tag, pull panel/strip. `kitchen_display_test` "reads in English
  too" now allows the station name twice (ticket row + pull panel).
- Main apps: `main_kitchen.dart` passes `ServerMenuAvailability` + `SupabasePrep`; `main_manager.dart` passes `SupabaseOffice`.

**Edge cases handled in code**: no previous-week data shows "—"; empty states on every tab; a slower old request never overwrites a
newer range; non-manager sees no office tabs; unknown/sold-out/held-back plates are left out of reorder and named; hours chart
trims to the open hours and labels only the peak; thin forecast history says so; failed availability/prep calls hide their strip.

**Proof of failure** (bug put back → test failed → restored → green):
- `maskPhone` showing 4 digits: 3 tests failed.
- `rewardKindFrom` mapping stamp to welcome: wire test failed.
- Auto-apply switched off (`_rewardDeclined` starts true): 2 of 5 tests failed.
- Pull list not summing grams (4 x 150g = 600g): 1 failed; ignoring ticked stations: 2 failed.

**Screenshots** (iPhone simulator, Arabic RTL, dark): home with deals pill and micro line, deals (signed out / in), account sheet,
checkout with the welcome gift applied and the stamp line, receipt with the pending stamp, Today tab. They found two bugs, fixed:
range chips stretched full width; the welcome date was reversed. **The kitchen board was not shot on a real-font tablet**
(the macOS build target fails here); it is covered by the regenerated goldens and `kitchen_pull_board_test.dart`. On a
phone-width window the board overflows, as it did before (it is a landscape tablet app).

## Why this module

- A new guest today sees **no deals and no sign-in**. `OffersHomeChips` hides the plans chip while
  `LaunchSwitches.planSales` is off, the referral chip needs a verified phone, and the only sign-in
  (`showPhoneVerifySheet`) opens when a typed coupon is refused. The offer engine is built and invisible.
- Nothing rewards the 2nd, 5th, 10th visit.
- The manager app has Inventory, Recipes, Offers. No sales numbers, no order history, no customer list,
  no record of who changed stock, prices or coupons.
- The kitchen board sorts oldest-first already, but cooks have no total of what to pull from the walk-in.

## Items

| ID | Change | Why | Model |
|---|---|---|---|
| **Server** | | | |
| S1 ✅ | `offer_settings` gains `welcome_minor_units` (1500), `welcome_days` (30), `stamp_target` (8), `stamp_signup_bonus` (1), `stamp_reward_days` (60). `set_offer_settings` accepts the new keys | Every deal value is a server row, tunable without a release | Opus |
| S2 ✅ | `coupons.reward_kind text` (`referral`/`welcome`/`stamp`, null for manager coupons); backfill `referral` where `reward_for_order is not null`. Unique partial index: one `welcome` coupon per `owner_phone`, ever | One table for every reward; the index makes "one welcome per phone" true under races | Opus |
| S3 ✅ | `public.loyalty_cards (id uuid pk, phone text unique, target int, stamps int, lifetime_stamps int, rewards_earned int, created_at, updated_at)`. `target` is copied from `offer_settings.stamp_target` when the card is made and never changed by settings (grandfathering). `public.loyalty_events (id, card_id, order_id null, kind earn/reward/bonus, stamps int, coupon_id null, at)` with unique `(order_id, kind)`: the ledger; the card's numbers are a cache of it. RLS on, no client grants; read through RPCs only | Card survives reinstall; a phone change can be relinked to the same card id later. The ledger makes every stamp traceable and re-runs harmless (idempotency) | Opus |
| S4 ✅ | `public.claim_member_perks()` — caller must have a verified phone. Idempotent: creates the card with `stamp_signup_bonus` stamps if missing; mints the welcome coupon (fixed, `first_order_only`, 1 use, `owner_phone`) only if no welcome coupon exists for that phone **and** the phone has never placed a non-cancelled order under any account | The reason to sign in. Called after verification and on every app start when verified, so a dropped call heals itself. Answer shape: see "Shipped by Opus" | Opus |
| S5 ✅ | `private.award_stamps(order_id)`: idempotent (the unique `(order_id,'earn')` ledger row makes a second run a no-op). Stamps = plates − `discount_plates` (plan-credit plates) − (1 if the order redeemed a `stamp` coupon). Plates discounted by a bundle, welcome or manager coupon were still paid for and **do** earn. At the card's own `target`, subtract it and mint one `stamp` coupon worth `pricing.base_plate_minor_units` (the engine already caps any coupon at the bill, `least(..., v_sub)`), `owner_phone`, 1 use, plus a `reward` ledger row. Loop for several rewards. Lock the card row. Called by a trigger on `→ COMPLETED` (next to `orders_reward_referral`, inside `exception when others`, so the kitchen is never blocked) **and** by a `pg_cron` job every 10 min that runs it for completed orders of the last 7 days with a verified phone and no `earn` row (reconciliation) | A failed trigger heals itself within 10 minutes instead of losing the stamp | Opus |
| S6 ✅ | `my_offers()` adds `loyalty {stamps, target, lifetime}` (null when no verified phone) and `rewards` gains `kind`, plus `programs`. No `my_orders`: RLS already lets a guest read their own `orders`/`order_items` | App reads one snapshot, as today | Opus |
| S7 ✅ | `public.order_events (id, order_id, from_status, to_status, at, actor uuid null)` written by trigger on `orders` status change and on `paid_at` set. Index `(order_id, at)` | Timeline per order; kitchen speed; "who took the cash" | Opus |
| S8 ✅ | `public.audit_log (id, at, actor uuid, area, action, target, changes jsonb)` where `changes` = only the changed columns from an **allow-list per table** (`{col: [old, new]}`); `owner_phone`, `customer_phone`, `customer_name`, `delivery_address` are never copied. `pg_cron` deletes rows older than 24 months. Written via triggers on `raw_ingredients` (stock changes), `coupons`, `plans`, `offer_settings`, `dish_drops`, `pricing`, `plan_sales` (refund), `orders` (cancel with reason). Manager read only, via RPC. No update/delete grants, ever | Logged by the database, so no screen can forget. Old → new on every money/stock/offer change | Opus |
| S9 ✅ | Manager RPCs, all `security definer`, first line `if not public.is_manager() then raise`. Day boundaries in `Asia/Jerusalem`: `office_summary(p_from date, p_to date)`, `office_orders(p_from, p_to, p_status, p_search, p_before_number, p_limit)` keyset by `order_number`, `office_order(p_id)` (items, events, payment, redemption, customer order count), `office_customers(p_sort, p_offset, p_limit)`, `office_funnel(p_from, p_to)`, `office_activity(p_area, p_before_id, p_limit)` | Aggregates on the server: the tablet never downloads raw tables (egress + PII) | Opus |
| S10 ✅ | `prep_forecast()` staff-only: average `order_draws` per ingredient for the same weekday over the last 4 weeks. Returns `{enough_history: false}` when fewer than 3 of those days had orders | Morning prep: "pull this much today", and silence instead of a bad guess. Optional, do last | Opus |
| **Guest app** | | | |
| G1 ✅ | Top bar in `premium_home_screen.dart` `_TopBar`: "عروض" pill with badge (= usable rewards only; an unclaimed welcome never counts), avatar button (signed-out = outline icon). One micro line under the order button for signed-out guests only. Same entry on the builder home (`order_home_screen.dart`) when `premiumHome` is off | Deals become visible without taking the first glance from the order button (Hick's Law, Von Restorff) | Sonnet |
| G2 ✅ | `DealsScreen` (new, `lib/features/offers/presentation/deals_screen.dart`). Signed out: welcome card saying it is for new customers, its amount, its expiry ("صالح 30 يومًا من التأكيد") and that confirming the number checks eligibility, with the only button "أكّد رقمي"; greyed stamp card with the bonus stamp waiting. After verifying, the card shows the real result from S4 at once (granted, or "هذه الهدية للزبائن الجدد. بطاقة الأختام بدأت لك"). Duo/Family cards are tappable: they close the screen and open the cart with "+ أضف طبقًا" focused (existing B6 flow). Signed in: usable rewards first ("اطلب به الآن" pops back to home), stamp card, invite card (reuse `invite_screen.dart` pieces), Duo/Family, early access, plans chip only when `planSales` or member | One place for every deal, ordered by "can use now" | Sonnet |
| G3 ✅ | Account sheet (avatar tap): sign in (reuse `showPhoneVerifySheet`), masked phone, stamps and rewards counts, past orders (last 10) | Where the guest "logs in" | Sonnet |
| G4 ✅ | "اطلبه مجددًا" on each past order: rebuild the plates from `order_items` (component ids, volume, chef plate id) into the cart. Never substitute a component. Plates with a component now sold out or unknown are left out and named in one line ("طبق واحد غير متوفر الآن: دخان وبرغل"); if none are available, nothing is added. Prices come from today's quote, never the old order. Lands in the cart sheet for review, never sends | 1 tap for the most common return visit, without surprises | Sonnet |
| G5 ✅ | After `showPhoneVerifySheet` succeeds anywhere, call `claim_member_perks()` then refresh the offers snapshot. Also on app start when `phoneVerified` | Welcome coupon appears right when they verify | Sonnet |
| G6 ✅ | `OffersController` / `offers_wire.dart`: parse `loyalty`, `rewards[].kind` | Data for G2/G7/G8 | Sonnet |
| G7 ✅ | Checkout auto-applies the best usable reward (welcome or stamp) into the coupon slot with a visible "إزالة"; removing it is remembered for this cart only. Line under the send button: "هذا الطلب يضيف لك ختمًا · 6 من 8" (counted noun via `arabic_count.dart`). Hidden when the order earns 0 stamps | Zero taps to save; payoff shown before they commit | Sonnet |
| G8 ✅ | Receipt (`order_status_screen.dart`): stamp card with the pending stamp popping once (`MotionBudget`/reduce-motion aware). Copy says it lands when the order is collected | Peak-end rule: the last thing they feel is progress | Sonnet |
| **Office (manager app)** | | | |
| M1 ✅ | `ManagerTab` gains `today`, `orders`, `customers`, `activity` (manager only, like `offers`); `today` becomes the first tab for managers. Wire classes in `lib/services/office_wire.dart` + `supabase_office.dart`, pure models in `manager_suite/domain/office.dart` | Same shape as the offers admin (`offers_admin_wire.dart`) | Sonnet |
| M2 ✅ | Today tab: 4 KPIs (**collected** sales = orders with `paid_at` set, after discount; completed orders; average order; returning %); a small "not yet paid" line under collected sales; a welcome-deal line (redeemed count, total given, % of those guests who ordered again) each vs the same weekday last week; orders-by-hour bars; funnel from `app_events`; top 3 plates; discounts by source; cancelled count. Range: today / 7 days / 30 days | The owner sees the money and the leak in one screen | Sonnet |
| M3 ✅ | Orders tab: filter chips, search by number or last digits of phone, keyset "load more", detail pane with plates and the S7 timeline | "Where is 214? Who took the cash?" | Sonnet |
| M4 ✅ | Customers tab: sort by spend / newest / away 30 days; masked phone (last 2 digits); orders, spend, last order, stamps | Who comes back, who stopped | Sonnet |
| M5 ✅ | Activity tab: S8 rows, filter by area, old → new rendered per area | Accountability without asking around | Sonnet |
| M6 ✅ | Offer settings editor in the Offers tab: welcome amount/days, stamp target/bonus/reward days, Duo/Family prices, referral values (calls `set_offer_settings`) | Parked since Module 14; needed now that more values exist | Sonnet |
| **Kitchen** | | | |
| K1 ✅ | `pullList(List<KitchenTicket>)` pure function (test: 4 identical plates at 150g → 600g, plate count 4; a ticked station drops only that plate's row) in `kitchen_display/domain/pull_list.dart`: for every plate, every station not in `prepped`, sum `targetGrams` by `option.id`; group by station; plate count per row. Board gets a side panel (tablet) / collapsible strip (narrow) | Cooks pull everything at once instead of per ticket | Sonnet |
| K2 ✅ | Oldest ticket on the line gets a "التالي" tag and the accent border; lane header counts | The eye lands on the right ticket first | Sonnet |
| K3 ✅ | Low-stock strip from `menu_availability()` rows with `runningLow` / `soldOut`, refreshed with the feed (staff already call it) | Pull from the walk-in before it runs out mid-rush | Sonnet |
| K4 ✅ | Morning prep card from S10 (optional, last) | Prep the right amount before opening | Sonnet |

**Do on Opus: S1–S10.** Money (coupons that are worth a plate), race-prone counters, PII exposure through
manager RPCs and audit triggers. Easy to get subtly wrong; a hole here gives away food or customer phones.
Run the `rls-auditor` agent on the migration before Ahmed deploys it. Sonnet does G, M, K.

## Edge cases

**Welcome deal**
- Guest ordered anonymously before verifying (same account, upgraded in place): not first order → no welcome coupon. Badge/micro line must not promise it; `claim_member_perks` answers `welcome: 'not_new'` and the app shows "هذه الهدية للزبائن الجدد. بطاقة الأختام بدأت لك".
- Long-time customer reinstalls, verifies the same phone on a new account: a welcome coupon was already minted for that phone (unique index) or their phone has orders → none. If they never verified before but ordered with `customer_phone` typed at checkout: S4 deliberately ignores the typed `orders.customer_phone` (griefing risk, see security fixes); tested.
- Two devices verify the same phone at once: unique index → one insert wins, the other gets `on conflict do nothing`.
- Welcome coupon expires unused: it stays expired; no re-mint (unique index). The deals screen hides expired rewards.
- The welcome is never counted in the badge before it exists on the server; the signed-out card promises it to new customers only.
- Order using the welcome coupon is cancelled: existing `cancel_orders` releases the redemption, so the coupon is usable again. Confirm this path covers `owner_phone` coupons.
- Welcome plus Duo on the same order: the engine already picks the single best discount. The checkout line must name the source that won, not "welcome", when Duo wins. The auto-applied chip then says the reward is kept for later.

**Stamps**
- Order paid fully by plan credits: earns 0 (all plates in `discount_plates`). Partial: earns the paid plates.
- Order that redeems a stamp reward: the free plate earns nothing; other plates do.
- 3-plate order at 7/8: card goes to 2/8 and one reward is minted. 17 plates over target 8 in one order (max_plates caps this at 4 today, but loop anyway).
- Order completed, then later cancelled: impossible. `guard_order_status` only allows `READY → COMPLETED|CANCELLED`; nothing leaves `COMPLETED`, and orders have no refund path. So stamps are never reversed. If a refund path is ever added, it must write a negative ledger row (never edit the card directly). Add a SQL test asserting `COMPLETED → CANCELLED` is refused, so that change can't land unnoticed.
- Anonymous guest completes orders, verifies within 7 days: those orders earn stamps (catch-up job). Older ones don't. Copy stays simple: "كل طبق ختم".
- `stamp_target` changed by the manager: existing cards keep their own `target` (grandfathered); only new cards get the new one. Setting it to 0 stops new cards; existing cards keep earning and minting. Earned rewards keep their expiry.
- The trigger fails (bug, lock timeout): the order still completes; the 10-minute reconcile job awards the stamp. Test: force a failure, complete the order, run the job, see one `earn` row.
- The trigger and the job run for the same order at once: the unique `(order_id,'earn')` row lets only one win.
- Trigger failure must never block completing an order: wrap like `reward_referral` (`exception when others` → warning) and add a test that a forced failure still completes the order.
- Counter and kiosk orders: they have no verified phone of the guest → no stamps. Fine for now; note as a gap.

**Office**
- Day boundaries: `Asia/Jerusalem`, including DST change days (23/25-hour days). Bucket hours with `at time zone 'Asia/Jerusalem'`.
- Collected sales = `total_price_minor_units` of orders with `paid_at` set and not `CANCELLED`, bucketed by `paid_at`. Confirm the total is after discount (Module 14 `OrderPlaced.total`). Accepted-but-unpaid cash orders show in a separate "not yet paid" line.
- Contribution margin is not shown: `raw_ingredients` has no cost column. Add costs first (Later).
- "Same weekday last week" when there were no orders: show "—", not "▲ ∞%".
- Returning % = customers in range with ≥ 2 lifetime non-cancelled orders ÷ customers in range. Identity = account (`customer_id`), which equals the verified phone when there is one. Anonymous reinstalls count twice; the screen footnote says so.
- Funnel counts distinct `anon_id` per step in range. `app_events` keeps 90 days (Module 13 trim job), so 30 days is safe; `oldest_event_at` comes back for a footnote.
- Search by phone digits: exactly the last 2 digits, server side. Never return a full phone to the list; the detail RPC returns it masked too. Full phone stays out of the app in v1.
- Empty states: first day, no orders, no customers, no activity. Each tab has one.
- Non-manager staff opening the manager app: tabs hidden (as `offers`), and the RPCs refuse anyway.
- 10k orders: lists are keyset paginated (`order_number < p_before_number`), summary uses the new `orders_created_idx` and `orders_paid_idx`. `office_customers` aggregates all orders per call (fine at one restaurant's scale).

**Audit log**
- Stock changes from `place_order` draws and cancel returns would flood the log. Shipped: the trigger never logs `stock_minor_units`; `set_stock_count`/`adjust_stock` log it themselves; staff can no longer write stock directly.
- `actor` null for cron/system (expiry job): render as "النظام".
- Rows are never updated by anyone; only the 24-month `pg_cron` trim deletes. Each logged table has an explicit column allow-list; a new column is not logged until added to it (safe default).

**Kitchen**
- A ticket with 4 plates of the same protein: one pull row, plate count 4.
- Station ticked then unticked: the pull list grows back (it's derived, not stored).
- Packaging lane tickets are excluded from the pull list.
- `menu_availability` call fails: hide the strip, never block the board.
- Forecast with too little history: the card says "لا يوجد سجل كافٍ بعد" instead of numbers.
- Narrow tablet / portrait: pull list collapses to a strip above the lanes.

**Guest UI**
- Offline: deals screen shows the last snapshot, "verify" button disabled with the existing offline copy.
- English: every new string has `en`. RTL: stamp grid fills right-to-left.
- Reduce motion: stamp pop off; pill badge has no pulse at all.
- Badge count 0: no badge, pill stays (it's the way in).
- `planSales` off: no plans card for non-members (keep Module 14 rule).

## Execution notes (for the implementing model)

- **Read before assuming:** `supabase/migrations/20261102120000_module14b_multi_plate_referral.sql` (`reward_referral`, `coupon_refusal`, `my_offers`, `set_offer_settings`) — S4/S5 copy its patterns: phone lock, `random_code`, retry loop, `exception when others`. `private.verified_phone`, `private.normal_phone` in `20261101130000_module14_offers.sql`.
- Orders statuses: `AWAITING_PAYMENT` (default since Module 12), `PENDING`, `ACCEPTED`, `ASSEMBLING`, `READY`, `COMPLETED`, `CANCELLED`.
- Guests read their own `orders` and `order_items` directly (`"orders: own or staff read"`, `"order_items: follow parent"`, no column revokes on select). G3/G4 need no new RPC.
- `order_items` holds `protein_id`, `carb_id`, `fiber_id`, `volume_type`, `source_signature_plate_id` — enough to rebuild a plate for G4. Map ids through the catalogue the app already loads; unknown ids → skip with a note.
- `KitchenPlate.instructions[station].targetGrams` + `.option.id` + `prepped` are all K1 needs. No server call.
- New tests follow the existing ones: SQL tests in `supabase/tests/module15_*.sql`, a concurrency script like `module14b_concurrency.sh` (two devices claiming welcome; two orders completing on one card). Run on a throwaway local Supabase (ports 564xx), never the live `db_url`.
- Dart tests: `test/features/offers/deals_screen_test.dart`, `test/features/kitchen_display/pull_list_test.dart` (pure), `test/features/manager_suite/office_*_test.dart` with fake wires, `test/services/office_wire_test.dart` (parsing). Goldens only if the screen has existing goldens.
- Reuse: `TactileFeedbackWell`, `MawzoonText`, `context.colors/space/type`, `platesCounted` / `arabic_count.dart` for counted nouns, `MawzoonHaptics`, `OffersScope`. Digits always 0-9.
- Do not run `dart format` on existing `lib/` files; format only new files.
- Masking helper: one pure function `maskPhone(String) → '…18'`, tested, used everywhere (second copy = extraction point).
- Charts on the Today tab: one hue (ember), bars from 0, label only the peak. No chart package; a `CustomPainter` is enough.
- `LaunchSwitches`: none needed; the welcome/stamp values can be switched off server side by setting `welcome_minor_units`/`stamp_target` to 0 (handle 0 = off in S4/S5 and hide the cards).

## Build order (separate commits, each green on its own)

1. ✅ S1–S10 + SQL tests (Opus, one migration). 2. ✅ G6 then G1–G8. 3. ✅ M1–M6. 4. ✅ K1–K3. 5. ✅ K4.
No slice waits for the live deploy: everything runs on the local throwaway Supabase and the fake verifier.

## Acceptance

Done when:
1. A fresh install shows the deals pill; tapping it, then "أكّد رقمي", then a code shows a ₪15 reward that checkout applies with no tap (fake verifier in tests).
2. Completing orders moves the stamp card; the 8th stamp mints a free-plate coupon; races proven by the concurrency script; a forced trigger failure is healed by the reconcile job with exactly one `earn` row; a card keeps its target after the setting changes.
3. The manager app's Today/Orders/Customers/Activity tabs show server aggregates; a non-manager gets nothing from any `office_*` RPC (SQL test).
4. Every stock/offer/price/cancel action by staff appears in Activity with old → new; `place_order` draws don't.
5. The kitchen pull list totals match the open tickets and shrink as stations are ticked (pure test).
6. `flutter analyze` 0 errors, full test suite green, SQL tests green, each regression test shown failing with the bug put back.

## Ahmed must do before this works live

1. Deploy Module 14 and 15 migrations (in order) after the `rls-auditor` review; the 15 one also schedules 2 cron jobs (`mawzoon-reconcile-stamps` every 10 min, `mawzoon-trim-audit` daily).
2. SMS provider + Supabase phone auth (already blocking Module 14): sign-in, welcome and stamps all need it.
3. Ask the lawyer (already reviewing the plan terms) about storing customer phones + order history: Israel's Privacy Protection Law, Amendment 13. The office masks phones, but the database holds them.
4. In Supabase Auth: set SMS rate limits and turn on CAPTCHA for phone sign-in, so the welcome deal can't run up the SMS bill.
5. Check the free plate and ₪15 against food cost once recipe costs exist (both are tunable rows).

## Later

- Order-ready push notification (strongest return lever; needs FCM/APNs setup).
- Win-back message to "away 30 days" customers (needs push/SMS; list exists in M4). Needs a separate, explicit marketing opt-in: verifying a phone is not consent to promotional SMS (Israel Communications Law, section 30A).
- Contribution margin on the Today tab (needs ingredient costs).
- Stamps at the counter/kiosk (needs the guest's phone at the till).

## Review round 1 (2026-11-10) — adopted / rejected

Adopted: loyalty ledger + reconcile job (S3/S5); grandfathered card targets (S3); honest welcome copy, badge never counts an unclaimed welcome, true result after verifying, tappable Duo/Family (G1/G2, mockup); reorder never substitutes, current prices, review in cart (G4); collected sales by `paid_at` + welcome cohort repeat rate (M2); audit log stores allow-listed changed columns only, no customer PII, 24-month trim (S8); card id separate from phone (S3); forecast refuses thin history (S10); pull-list multiplication test (K1); SMS rate limits/CAPTCHA and marketing opt-in (Ahmed steps, Later); build in slices.

Rejected: reversing stamps on cancelled completed orders (impossible: `COMPLETED` is terminal, no order refunds); free plate creating a cash balance (engine caps every discount at the bill, `least(..., v_sub)`); contribution margin now (no cost data); "partially discounted plates lose stamps" (the formula already counts them); deploy Module 14 before building (launch ~May 2027; slices test locally); service-role attribution (the app has no service-role calls; `actor = auth.uid()`); counter/kiosk stamps now (stays in Later). Ahmed kept: no welcome minimum, 8 stamps + 1 bonus.
