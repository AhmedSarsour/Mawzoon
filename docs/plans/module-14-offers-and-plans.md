# Module 14 — Meal plans, coupons, bundles

Status: **O1-O7, O10 and all of B/R/T shipped in code (B1-B7, R1-R3, T1, T2). Nothing deployed or committed. Parked in
"Later": O8 (Cardcom), win-back, O11 sign-off.**
Mockup (approved): https://claude.ai/artifact/KKydsANnztFGTvkituLp8T (frames 7-12 are B/R/T).

## B/R/T: shipped by Opus (2026-11-02)

- **Migration** `supabase/migrations/20261102120000_module14b_multi_plate_referral.sql`:
  - `public.offer_settings` (one row: duo 8900, family 17500, max_plates 4, referral friend 1500, reward 1500,
    reward days 60, monthly cap 10). Staff read; manager writes via `public.set_offer_settings(jsonb)` (keys left out
    keep their value; a new friend amount also rewrites every existing referral code's value).
  - `place_order` takes `plates: [{protein_id, carb_id, fiber_id, volume, title, signature_plate_id, nutrition}]`
    (1 to `max_plates`). Order-level fields stay top level. Answer adds `discount_plates`; new source `bundle`.
  - `private.best_order_discount(plates int[], base, credits, member_bp, coupon kind/value/min, duo, family)` →
    `(amount, source, credit_plates)`. `private.best_discount` is now a 1-plate wrapper of it.
  - Plan plates: all of the guest's lots locked by id, spent earliest expiry first, one `spend` row per lot.
    `cancel_orders` returns one `order_return` per spend row to its own lot. Unique index is now
    `credit_events_once_per_order_lot (order_id, lot_id, reason)`. `orders.discount_plates` added;
    `orders.credit_lot_id` no longer written or read.
  - Referral: `coupons.referrer_id`, `owner_phone`, `reward_for_order` (unique). `public.my_referral()` →
    `{eligible:false, reason: phone_unverified|no_completed_order}` or `{eligible, code (MZ-XXXXXX), friend_minor_units,
    reward_minor_units, rewards_earned}`. Trigger `orders_reward_referral` on → `COMPLETED` mints `RW-XXXXXXXX` (fixed,
    1 use, owner_phone = referrer's verified phone). `coupon_refusal` adds `own_code`, and answers `unknown` for
    someone else's reward.
  - `my_offers()` adds `bundles {duo_minor_units, family_minor_units, max_plates}` and `rewards [{code, value, ends_at}]`
    (unused, soonest expiry first).
- **Dart** `lib/core/pricing/offer_discount.dart`: `bestOrderDiscount({plates, basePlate, credits, memberBasisPoints,
  coupon, bundles})`, `BundlePrices(duo, family).savingFor(n, base)`, `DiscountSource.bundle`,
  `OfferDiscount.creditPlates`. `bestDiscount` is now its 1-plate wrapper, so current callers are unchanged.
  `discountSourceFrom('bundle')` in `offers_wire.dart`; placeholder `discountLabel(bundle)` in `offer_copy.dart`.
- **T1 copy** `lib/features/offers/domain/plan_terms.dart`: `PlanTerms.sections` (9 sections, ar + en),
  `PlanTerms.reviewedOn` (null), `PlanTerms.contactPhone` ('').
- **Tests**: `supabase/tests/module14b_multi_plate.sql`, `module14b_concurrency.sh` (3 races),
  generated `module14b_offer_parity.sql` (4368 combinations, includes 6 plates), `test/core/pricing/offer_discount_test.dart`
  (bestOrderDiscount group), `test/features/offers/plan_terms_test.dart`, catalogue_seed staleness test. All older SQL
  tests pass unchanged against the new functions. Run on a throwaway local Supabase (`supabase db start` in a scratch
  dir, ports 564xx), never the live `db_url`.
- **Proof of failure** (bug put back, test failed, restored): draws not summed per ingredient; cancel returning one
  plate per order; stock checked for all plates before any draw; latest lot spent first; own code allowed; reward
  usable by anyone; reward minted when paid; Duo saving not clamped; referral cap without the referrer lock (race:
  2 rewards); Dart: saving not clamped, credits on the cheapest plates, tie to the last option, coupon minimum per
  plate, credits not capped at plate count; terms pause days differing from the SQL constant.
- **Not proven by a test**: the lot-before-ingredient lock order in `cancel_orders`. Removing its lot lock didn't
  deadlock the race, because the interleaving needs a pause inside a function. Race 2 still proves the counts.

### Changed from this plan, and why

- **A payload without `plates` is one plate** (not refused): one line, and every Module 11-14 test stays valid.
- `spendable_lots` breaks ties by id: two lots made in one transaction had no stable order between two calls.
- Tie order is bundle, card, coupon, plates: a bundle costs the guest nothing to give up.
- Referral code is `MZ-` + 6 characters (mockup frame 11 shows 4). The cap counts calendar months in UTC.
- The reward trigger turns any failure into a warning: a broken reward must never stop the kitchen finishing an order.
- Pausing **does** move the plan's end and its plates' expiry (`pause_my_plan`); the terms say so.
- `PlanTerms.contactPhone` added: T2's guard must also refuse an empty contact.

## B/R/T: shipped by Sonnet (2026-11-02)

- **Cart (B5, B6)**: `OrderDraft.plates` (list; `firstPlate`/`summary` are for the one-meal readers only: reflection, the old
  ledger). `PriceBreakdown.forPlates` (delivery once; 2+ plates read as one counted line), `PriceBreakdown.plateOnly`,
  `OrderDraft.platePrices`, `withoutPlate` (null on the last). `previewOrder` calls `bestOrderDiscount` with
  `credits` as a count and `bundles` from the snapshot; no snapshot → no bundle. `OffersSnapshot.bundles/maxPlates/rewards`
  parsed in `offers_wire.dart`. `order_wire.dart` sends `plates` (`plateWire`), reads `discount_plates`.
  `checkout_sheet.dart`: `_CartList` (row per plate, remove), `_AddPlateRow` ("+ أضف طبقًا", hint from `bundleHint`),
  `discountLabel(source, plates:, creditPlates:)` (Duo for 2-3, Family from 4, "من خطتك: طبقان").
- **The cart lives in `OrderFlow`** (`_held`): "add a plate" closes the sheet, home shows `home.cart` ("في طلبك طبق واحد ·
  اختر الطبق التالي"), the next Order opens the sheet with held + the plate on show. `CheckoutResult.addPlate/emptied`.
  The sheet stays a list once it has held 2 plates, so removing down to the last plate ends at an empty cart (back to the
  builder), never at a single card with no remove button. Kiosk: `PremiumHomeScreen(multiPlate: false)` (no link at all);
  the builder home also says no (`allowAddPlate`).
- **Kitchen (B7)**: `KitchenTicket.plates` (`KitchenPlate`: instructions, scale, prepped), `toggle(station, plate:)`,
  `status` = a station counts for the ticket only when every plate has it (plated exactly when all are). Wire reads every
  `order_items` row, sorted by id (items have no position column), refs hold `itemIds`; an unknown component on ANY plate
  skips the whole order. `setStation(..., plate:)`; the chime and `markPlated` fire once, on the last plate. Card: plate
  headers "الطبق 2 · جاهز", chips "3 أطباق" and "جاهز: 1 من 3", reusing the station labels. Counter card shows the plate
  count; `UnpaidOrder.plateCount`.
- **Tracking/receipt**: `TrackedOrder.plates` (title + price from `order_items`), `discountPlates`; both the receipt and
  the tracker list every plate and name the discount; headline speaks of plates for 2+.
- **Referral UI (R2)**: `OffersController.ensureReferral()` (once per run, only with a proven phone: asking makes the
  code; asks again after a load if the answer was closed), "ادعُ صديقًا" chip on home when open → `InviteScreen` (card,
  share, copy, rewards). Reward chip in checkout fills the coupon field and checks it in 1 tap. `CouponRefusal.ownCode`.
- **R3** `share_plus: 13.3.1` pinned in pubspec (added 7 packages, moved none). Share text has the code and no link (no store
  link exists yet).
- **Terms (T1, T2)**: `PlanTermsScreen` + `PlanTermsLink` (under the join button and on the cashier's sale screen).
  `LaunchSwitches.planSales = false`; `planSalesAllowed(switchOn, reviewedOn, contactPhone)` / `planSalesOpen()` (two
  locks); `OffersScope.planSales` hides the plans chip for non-members, the join button ("الاشتراك في الخطط يفتح قريبًا"),
  My plan's "see the plans", and the cashier's "sell a plan" (`MawzoonCounterApp(planSales:)`). Members keep My plan.

### Proof (Sonnet, B/R/T)

- `dart analyze`: 0 errors, 10 issues (2 `cupertino` warnings in `app_theme.dart`; 8 trailing-comma infos in Opus's
  `offer_discount_test`, `offers_wire_test`, `catalogue_seed`). `flutter test --reporter failures-only`: **1271 passed**
  (1156 before). The 4 checkout goldens were regenerated: the only change is the new "+ أضف طبقًا" link.
- Screenshots (iPhone 17 Pro Max simulator, Arabic RTL, dark; preview harness steps `checkout2`, `kitchen`, `invite`,
  `terms`): checkout with 2 plates (Duo line -9.00, total 89.00, reward chip), a 3-plate kitchen ticket (plate 1 done,
  plate 2 half), the invite card. The kitchen card was shot at phone width, not the tablet. A screenshot caught the cutout
  sitting on the subtitle (RTL `start` is the right side); fixed with `end`.
- Non-vacuous (bug put back, test failed, restored): kitchen reading only the first item; ticket plated when ANY plate is;
  tap always landing on plate 0; preview ignoring bundles; credits as a bool; `planSales` on with unreviewed terms; reward
  chip not filling the coupon; removing the last plate not closing the sheet; payload sending only the first plate;
  tracking dropping plates; receipt/tracker not listing plates; Family labelled Duo; kiosk able to add plates; the invite
  message missing the code; "sell a plan" visible while closed; plans chip visible while closed.
- **Not run**: the server (migrations still not applied; `my_referral`, `my_offers` bundles and `place_order` with `plates`
  are covered by Opus's SQL tests and by wire tests here, not by a live round trip), real SMS, the system share sheet
  (injected in tests), a real tablet, VoiceOver/TalkBack, light theme and English by screenshot (tests only).

### Known gaps (B/R/T)

- Item order: plates show in id order on the kitchen ticket and the receipt, not the order the guest added them
  (`order_items` has no position column). Adding one is a server change; ask first.
- `maxPlates` falls back to 4 when no snapshot; the server enforces its own `max_plates` and a change there needs the
  snapshot, else the guest sees a generic "couldn't send".
- The invite chip is on home only (not on My plan); the invite is independent of plan sales.
- `ManagerSuiteController.recordPlacedOrder` (old in-memory ledger, called by nothing in the app) uses the first plate only.
- The kitchen board stacks plates inside one card (columns scroll at natural height), not the side-by-side layout of mockup
  frame 10.

## B, R, T plan (decided 2026-11-02; all shipped)

Ahmed's decisions: Duo/Family are **automatic by plate count** (no bundle product). A plan member uses **one plan plate
per plate** in the cart. **Referral now; win-back later** (it targets people who stopped opening the app, so it needs
push/SMS, which don't exist). **Terms page drafted in-app now**, blocked from selling until a lawyer reviews it.

| ID | Change | Why | Model |
|---|---|---|---|
| B1 ✅ | `place_order` takes `plates: [...]`, one `order_items` row per plate, nutrition summed | The schema already holds N plates per order; only the RPC was single-plate | Opus |
| B2 ✅ | `public.offer_settings` row + `set_offer_settings`; guests read it via `my_offers().bundles` | Bundle prices are server rows, tunable without a release | Opus |
| B3 ✅ | `best_order_discount` / `bestOrderDiscount`; parity for 1-4 and 6 plates | One bill, phone and server can't disagree | Opus |
| B4 ✅ | Plan plates per plate across lots, returned per lot | A 2-plate order may draw from 2 lots | Opus |
| B5 ✅ | Dart: `OrderDraft.plates` (list), `PriceBreakdown` per plate, `previewOrder` calls `bestOrderDiscount` with `bundles` and `credits` from the snapshot; `offers_wire` parses `bundles`, `rewards`; `order_wire` sends `plates` and reads `discount_plates` into `OrderPlaced`/`TrackedOrder` | App side of B1/B3 | Sonnet |
| B6 ✅ | Cart UI in `checkout_sheet.dart`: plate list with remove, "+ أضف طبقًا" link, quiet bundle hint (mockup frames 7, 8), discount line names the source | Lets a guest order for two without a new screen | Sonnet |
| B7 ✅ | Kitchen: `KitchenTicket` holds plates; `kitchen_wire` reads all `order_items`; ticket done when every plate is done (frame 10). Counter row shows plate count. Tracking/receipt list plates (frame 9) | Today the kitchen reads `items.first` and would silently drop plate 2 | Sonnet |
| R1 ✅ | Referral server (see "shipped" above) | Growth loop with no new money path: rewards are coupons | Opus |
| R2 ✅ | Referral UI: wire `my_referral()`; invite card on My plan / offers (code, copy, share), reward chip in checkout from `my_offers().rewards[0]` that fills the coupon field in 1 tap (frame 11); `CouponRefusal.ownCode` + copy line | Lazy user: 1 tap to share, 1 tap to use | Sonnet |
| R3 ✅ | Add `share_plus` (pin resolved version, comment why) for the system share sheet | WhatsApp is where invites travel; copy-paste loses most of them | Sonnet |
| T1 ✅ | Copy in `plan_terms.dart`; `plan_terms_screen.dart` renders it, linked from the join step and the cashier sale | O11's in-app half | Sonnet (screen) |
| T2 ✅ | `LaunchSwitches.planSales = false`. While off: join flow and "sell a plan" hidden. A test fails if `planSales` is on while `PlanTerms.reviewedOn` is null or `PlanTerms.contactPhone` is empty | Structurally blocks selling plans on unreviewed legal text | Sonnet |

### Rules (B)

- Bundle saving for n plates: `fours = n ~/ 4; pairs = (n % 4) ~/ 2; saving = fours*(4*base - family) + pairs*(2*base - duo)`,
  each term clamped at 0. n=2,3 → ₪9; n=4 → ₪21. Applies to the plate **base** only; surcharges and uplift stay.
- Still one discount source per order: bundle, member %, coupon, or credits; the biggest wins, the server says which.
- Credits: `k = min(credits left, n)`; covers `least(base, price)` of the k most expensive plates.
- Coupon `min_plate_minor_units` and member/coupon percent apply to the **plates subtotal** (delivery excluded).
  Fixed coupon applies once per order.
- VAT on the discounted total, as today.

### Edge cases (B, R, T)

Multi-plate
- 0 plates, or more than `max_plates`: `invalid_payload`. Two identical plates: allowed.
- Last salmon portion, 2 salmon plates: check and draw **plate by plate** after locking all ingredients, so plate 2 sees
  plate 1's draw and the order is refused `sold_out` (detail = component). Nothing is half-placed (one transaction).
- `order_draws` has primary key `(order_id, ingredient_id)`: sum per ingredient (`on conflict do update` adding),
  or the 2nd plate's insert fails.
- A dish drop on any plate refuses the whole order (`not_released`).
- Nutrition bounds stay per plate; order totals are sums.
- Old single-plate payload (no `plates`): read as one plate. The app should still always send `plates`.
- The offers snapshot is missing on the phone: the preview shows no bundle, the server still applies it; the receipt
  shows the server's number. Never charge more than the preview.
- Kiosk stays single-plate (shared device, its own flow): sends `plates` with one entry.
- Removing the last plate in checkout closes the sheet back to the builder.

Credits
- 2 plates, 1 credit left: credit covers one plate (₪49) vs Duo ₪9: credit wins; plate 2 at full price.
- Credits across 2 lots: both locked in id order, spent earliest-expiry first, 2 spend rows.
- Cancel: each spend row gets one `order_return` row back to **its** lot; a repeat cancel is a no-op (unique index).
- Lot expired by the time of cancel: plate returns to an expired lot (same as today, not refunded).
- Paused plan: no credits, no member %, but bundles still apply (they're for everyone).
- Refund of a plan sale with plates in open orders: read `refund_plan_sale` and keep its rule for each spend row.

Referral
- Own code: refused `own_code` (by verified phone, not account).
- Friend already ordered (any non-cancelled order on that account) or used any first-order coupon: `not_first_order`.
- Friend cancels: redemption released, no reward (reward waits for `COMPLETED`).
- Same friend phone can make the referrer earn once ever; referrer capped at 10 rewards per calendar month (server row).
- Reward coupon used by anyone else: refused as `unknown` (don't reveal it exists).
- Referrer's phone not verified, or no completed order yet: no code, invite card hidden.
- Reward expires after 60 days; checkout shows the soonest-expiring reward first.
- Two friends complete at the same moment: the cap check locks the referrer's profile row.

Terms
- `planSales` off: no join button, no cashier "sell a plan", the plans screen shows the plans only as information (or
  hides; keep the home chip hidden too). Existing members (none yet) still see My plan.

### Do on Opus (B, R, T)

Done: B1-B4, R1, T1 copy. Nothing left that needs Opus.

## Later (parked, not now)

- **O8 auto-renew**: Cardcom sandbox + real card. Ahmed talks to Cardcom in 1-2 months; launch is ~6 months out. Then:
  token, renewal job, dunning (1, 3, 5 days), reminders, Apple 4.9 disclosures, cancel in two taps, and restore the
  "renews monthly" copy only then.
- **Win-back coupons**: needs a push or SMS channel first. Then a daily `pg_cron` job mints a personal coupon
  (`owner_phone`, from R1) for guests lapsed 30 days, once per 90 days.
- **O11 sign-off**: lawyer reviews T1's text, then set `PlanTerms.reviewedOn` and `planSales = true`. Accountant: VAT
  timing on prepaid plates.
- Kiosk multi-plate, multi-plate at the counter app.
- Manager UI for `offer_settings` (the `set_offer_settings` RPC exists; edit by SQL until then).

## Shipped by Opus

- **O1** `lib/core/pricing/offer_discount.dart`: `bestDiscount`, `percentOf`, `CouponTerms`,
  `OfferDiscount`, `DiscountSource`. SQL twin `private.best_discount`. `tool/catalogue_seed.dart` generates
  `supabase/tests/module14_offer_parity.sql` (648 combinations); a test fails when it goes stale.
- **O2 logic** `SupabasePhoneVerifier` in `lib/services/supabase_offers.dart` (`requestCode`, `submitCode`).
  New number: upgrades the anonymous user (`updateUser` + `OtpType.phoneChange`). Number with an account:
  signs in (`signInWithOtp(shouldCreateUser: false)` + `OtpType.sms`). **Not run against real SMS:**
  no provider is set up, so only the error mapping and OTP-type choice are tested.
- **O3 / O5 / O7 server / O10 server**: `supabase/migrations/20261101130000_module14_offers.sql`.
  Guest: `my_offers`, `check_coupon`, `pause_my_plan`, `resume_my_plan`, `place_order` (`coupon_code`,
  `use_credit`). Staff: `sell_plan`. Manager: `refund_plan_sale`, `upsert_plan`, `upsert_coupon`, `set_dish_drop`.
- **App wiring** `OrderDraft.withCoupon/withCredit`, `placeOutcomeFrom`, `OrderPlaced.discount/discountSource`,
  `RefusalReason.phoneUnverified/couponInvalid/notReleased`, `OrderRefused.couponRefusal`,
  `lib/features/offers/domain/offers.dart`, `lib/services/offers_wire.dart`, `SupabaseOffers`,
  `lib/services/supabase_plan_counter.dart`.
- **Tests** `supabase/tests/module14_offers.sql`, `module14_concurrency.sh` (3 real races),
  `test/core/pricing/offer_discount_test.dart`, `test/services/offers_wire_test.dart`, `order_wire_test.dart`.
  Run on a throwaway Postgres, because the migration is not live.
- **Proof of failure** (bug put back, test failed, restored): no coupon lock, no profile lock, plate not returned on
  cancel, coupon not released, refund leaving the lot alive, unconfirmed phone trusted, early access ignoring the plan,
  paused plan keeping perks, sale replay, SQL rounding, Dart tie rule, card wiping plates, place_order brake off, chef
  drop skippable, staff making coupons. `withPhone` dropping the coupon was caught by its test on first run.
- **Not proven by a test:** the lot-before-ingredient lock order in `cancel_orders` and the profile lock in pause/resume
  remove deadlocks found by audit. Timing them reliably wasn't practical. Removing the unique-index guard alone changes
  nothing, because a second layer also stops a double return.

### Changed from this plan's first draft, and why

- **Plans don't auto-renew yet.** O8 needs Cardcom, so a plan is paid at the counter and lasts 30 days. The mockup's
  "renews every month until you cancel" is false for now: use "لا يتجدد تلقائيًا" and don't show a cancel button
  until O8. Pause stays. The price per plate and perks stay as designed.
- `credit_lots` + audit `credit_events`, not one ledger: expiry per purchase is simpler, and spending is earliest-expiry first.
- Redemptions store the verified phone, not a hash: `auth.users` already holds it and the table is staff-only.
- **New `profiles.is_manager`.** Kitchen tablets sign in as staff, and a stolen staff token could mint a 100% coupon.
- A bad coupon in `place_order` is **answered** (`{refused, detail}`), not raised, so the miss count survives.
- Buying the card keeps existing plates; a plate renewal carries up to `rollover_cap` and closes the rest.
- Reinstall: old anonymous orders stay on the old account. Merging was rejected as an account-takeover risk.
- Referral and win-back coupons are **not built**. Their rewards need a paid-order hook and a scheduled job. Remove the
  referral line from mockup frame 6. A manager can create a win-back code by hand.

## Shipped by Sonnet (screens)

All of it hides itself when the offers server doesn't answer: no snapshot means no offer UI and a full-price order.
`OffersController` (`features/offers/application`) keeps the last good answer and a server clock (`ServerClock`: the
snapshot's `serverNow` plus a stopwatch, never `DateTime.now()`); it wakes listeners when a dish unlocks.

- **O2 UI** `offers/presentation/phone_verify_sheet.dart`: number, then 6-digit code, then returns the proven `+972…`.
  Every failure keeps "not now" and says the guest can still order at full price. Opened by a coupon or by joining only.
  **Tested against a FAKE `PhoneVerifier`. No SMS provider exists, so the real round trip is untested.**
- **O4** `checkout_sheet.dart`: "have a coupon?" link, then a field. Previewed total comes from `previewOrder`
  (`offer_rules.dart`, wraps `bestDiscount`; VAT on the discounted total; delivery never discounted). One line per
  `CouponRefusal` (`offer_copy.dart`). If the server refuses the coupon at placing, the coupon is dropped, the reason is
  shown, and the button stays live at full price. A plan plate shows as a line with a "keep my plate" toggle
  (`OrderDraft.withCredit`). Receipt (`order_status_screen.dart`) shows `OrderPlaced.total` and `.discount`; they travel
  in `TrackedOrder.discount/discountSource`, also read from `orders` by `tracking_wire.dart`.
- **O6** `plans_screen.dart` (join: pick, phone proof, "show this number at the counter", polling every 5 s for the sale,
  then the welcome with plate tokens) and `my_plan_screen.dart` (saved, plates left, end date, one pause/resume). Packs sit
  in the same picker as plans. **No renewal date, no change-plan, no cancel button; every pitch says "لا يتجدد تلقائيًا".**
  Home entry: `offers_home_chips.dart` (plates left or "plans & offers", plus the gold early-access chip).
- **O6b** `counter_desk/presentation/plan_sale_screen.dart` + `application/plan_sale_controller.dart`, behind a "sell a plan"
  button on the cashier screen. Asks "did you take X?" first. One idempotency key per sale: kept after a lost answer, replaced
  when the phone or plan changes (the server answers a repeated key with the FIRST sale). `PlanDesk`/`PlanSaleResult` moved to
  `counter_desk/domain/plan_desk.dart`; `SupabasePlanCounter` implements it.
- **O7 UI** drops: a component drop closes in the menu as `SoldOutReason.notReleased` ("opens soon") through
  `MenuAvailability.withUnreleased`, applied in `main.dart` so every screen agrees; a chef-plate drop is filtered out of the home
  rail and hero by its id. Early-access screen (`early_access.dart`, mockup frame 3) for dishes open to this member only.
- **O10 UI** `manager_suite/presentation/offers_admin_screen.dart`: coupons, plans, held-back dishes, sales and refunds, in an
  "Offers" tab shown only after `is_manager()` says yes (`ManagerShell(offers: …)`, wired in `main_manager.dart`). Reads use the
  staff read policy; writes are `upsert_coupon/upsert_plan/set_dish_drop/refund_plan_sale`. Types: `domain/offers_admin.dart`;
  wire: `services/offers_admin_wire.dart`; gateway: `services/supabase_offers_admin.dart`.
- **Preview harness** `lib/main_offers_preview.dart` + `lib/dev/offers_preview.dart`: every new screen on fake data, driven by a
  control file (`--dart-define=CONTROL=<file>`), for simulator screenshots. Not shipped UI.

### Proof (Sonnet screens)

- Analyzer: 0 errors; 9 issues, all from before this work (2 `cupertino` warnings in `app_theme.dart`, 7 trailing-comma infos in
  Opus's test and tool files). Full suite: **1156 passed** (1029 before).
- Screenshots, iPhone 17 Pro Max simulator, Arabic RTL, dark: plans (12 / card / pack), phone sheet, "show this number",
  welcome with 12 tokens, My plan (and paused), home with both chips, early-access screen, checkout (plain, coupon accepted,
  plan plate), cashier sell (after a sale), manager coupons. The checkout/cashier/manager shots are phone width: the counter app
  is a landscape tablet, not shot there. Light theme and English are covered by tests only, not shot.
- Non-vacuous: each fix below was undone, its test watched fail, then restored. The harness is a throwaway script that is not
  in the repo; rerun by hand if needed. Server clock replaced by `DateTime.now()`; VAT on the undiscounted price; delivery
  discounted; pack join never detected; "does not renew" removed (English and Arabic); my-plan shows a renewal date; cashier key
  not replaced on a phone/plan change; refused coupon left on the draft; coupon not upper-cased; unverified phone skipping
  the proof; cutout and token animations ignoring reduce-motion; discount lost on a stage change; tracking not reading the
  discount columns; held-back dish overwriting a real sell-out; receipt not carrying the server's discount; held-back chef plate
  left on the rail; non-managers seeing the Offers tab; refund without asking; refunded sale still refundable; 5-digit code
  length; send button left enabled on a bad number; plan toggle ignored.
- Three tests were too weak the first time and were fixed: delivery (a plan plate hid the bug; now a coupon bigger than the
  plate), tokens under reduce-motion (checked after settling; now one frame in), and the send button (only the tap was ignored;
  now the button's `enabled` is asserted).
- **Not provable by test:** replacing the cashier key after a sale changes nothing observable, because clearing the phone
  already makes a new key. It is kept as a second layer.
- A real bug the tests caught: the price row overflowed on the pack screen (now a `Wrap`).
- **Not run:** real SMS (no provider), the live database (migration not applied), a physical cashier tablet, VoiceOver/TalkBack.

### Changed from the mockup, and why

- No referral line (not built). No Duo/Family cards (they need O9). No "20% first order" card: no coupon is seeded and a coupon's
  value is the server's to decide; the guest types the code at checkout.
- No "renews every month until you cancel", no "next renewal", no change-plan or cancel buttons, and no word "جدّد": plans are
  paid once at the counter and end after `period_days`. Rollover reads "bought again before it ends".
- "Saved so far" is the guest's lifetime discount (`my_offers.saved_minor_units`), not "since you joined".

### Known gaps (not bugs in the shipped code)

- The kiosk (`main_kiosk.dart`) has no `OffersScope`, so it doesn't hide unreleased dishes; the server still refuses them
  (`not_released`, shown on the button).
- A guest who assembles a held-back chef plate by hand in the builder is refused by the server with "not open to you yet".
- After "signing in" to an existing phone (reinstall), the old anonymous orders stay on the old account (by design). The sheet
  doesn't explain this.
- The join polling is a 5 s timer while the screen is open, not a push. The cashier's "sold" shows up within one tick.

## Ahmed must do before this works live

1. Approve applying both migrations (Module 14 and 14b) to the live database, after the `rls-auditor` agent reviews them.
2. Pick an SMS provider and enable phone auth in Supabase.
3. Set `is_manager = true` on your account.
4. Check prices against food cost; get O11 sign-off before selling plans. To open sales: fill `PlanTerms.reviewedOn` and
   `PlanTerms.contactPhone`, then set `LaunchSwitches.planSales = true` (the guard test fails until both are filled).

Visual direction (Ahmed asked for full premium): dark obsidian ground, food cutouts that
breathe over an ember glow, slow CTA shine, plate-token pop after joining. All motion must
stop under reduce-motion. Food images are placeholders until real photos replace them. No
invented member counts, no countdowns except real public-release times.

## Store fees (settled)

Real food eaten outside the app does not use Apple or Google billing, so it pays them no
commission. Selling inside the app is allowed; no outside-the-app signup is needed.

- Apple 3.1.3(e): physical goods or services consumed outside the app "must use purchase
  methods other than in-app purchase ... such as Apple Pay or traditional credit card entry".
- Apple 4.9 (only if Apple Pay is used for recurring): disclose renewal term and that it
  continues until cancelled, what each period provides, actual charges, how to cancel.
- Google Play payments policy section 3: Play billing must not be used for physical goods
  or physical services (its examples include gym memberships and food delivery).
- Boundary: nothing digital in a plan (no paid coaching content, no paid in-app features).
  Paying to unlock a digital feature is a different rule and would pull in store billing.
  Early access to a *dish* is food; keep it that way.
- The card company still takes its normal fee on each charge.

## What the code already forces

1. **Identity is anonymous** (`auth.uid()` per install, phone is unverified metadata). A
   paid plan would vanish on reinstall, and a first-order coupon could be farmed by
   reinstalling. Plans and one-per-person coupons need a verified phone (O2).
2. **Card payment is off** (`LaunchSwitches.cardPayment = false`) and
   `providerFromEnv` has no adapter. Auto-renew cannot go live until Cardcom exists (O8).
   Counter sale of a plan works without it (O5).
3. **Delivery is off.** No "free delivery" perk at launch: a perk that can't be used is a lie.
4. **Several plates per order**: the server (14b `plates` array) and the app (`OrderDraft.plates`) both hold a list.
5. **Menu is compiled into the app**, checked by `catalogue_fingerprint`. A new dish ships in
   an app update, hidden until its drop time (O7).
6. **Prices must match in two places.** `PriceBreakdown` (Dart) and `private.quote_plate`
   (SQL) are parity-tested by the generated `supabase/tests/module11_parity.sql`.

## Offer lineup (all values are server rows, tunable without an app release)

Base plate is ₪49. Prices include 18% VAT.

| Plan | Price/month | Per plate | Saves | Early access | Rollover |
|---|---|---|---|---|---|
| 12 plates (default) | ₪516 | ₪43 | ₪72 | 48 h | 4 plates, one month |
| 20 plates | ₪780 | ₪39 | ₪200 | 72 h | 4 plates, one month |
| Mawzoon Card | ₪29 | 10% off | pays off from plate 6 | 24 h | n/a |

Bundles: Week pack, 5 plates ₪219, one-time credits, 30 days. Duo ₪89, Family (4) ₪175 (O9).
Coupons: first order 20% off and manager-made codes. Later: referral (₪15 each side) and automatic win-back.

**These prices are placeholders until checked against real food cost.** ₪39 incl. VAT is
₪33.05 before VAT. No food cost exists in the repo.

Rules:
- A plan credit covers the ₪49 base only. Surcharges (salmon +₪6, entrecote +₪8) and the
  Athletic uplift (+₪15) are paid at checkout.
- One discount per order. The server picks the one that saves the guest most, and says so.
- Perks on plans (not packs): one pause of up to 30 days; plates stay until the plan ends. No cancel button until O8 (nothing renews).
- Rejected: unlimited plans (Panera capped its "unlimited" club at 30 drinks a month), points,
  tier names, skip-the-queue (it makes everyone else's food slower).

## Items

| ID | Item | Why | Model |
|---|---|---|---|
| O1 ✅ | Pure offer engine in Dart + matching SQL, extending parity test | One bill, phone and server can't disagree | Opus |
| O2 ✅ (UI on a fake verifier) | Phone OTP, upgrading the anonymous user in place | Plan survives reinstall; one coupon per person | Opus, UI Sonnet |
| O3 ✅ | Coupons: tables, redeem in `place_order`, release on cancel/expiry | First usable offer, no card company needed | Opus |
| O4 ✅ | Coupon entry + automatic best-discount in checkout, receipt line | Guest sees what they saved | Sonnet |
| O5 ✅ | Plans + credit lots, counter sale | Sell plans before Cardcom exists | Opus |
| O6 ✅, O6b ✅ | Plans, My plan screens (mockup frames 1, 2, 5), cashier sale | Buy, track, pause | Sonnet |
| O7 ✅ | Early access: `dish_drops`, server check in `place_order`, home card | The perk members feel first | Sonnet, Opus reviews SQL |
| O8 (Later) | Auto-renew: Cardcom token, renewal job, dunning, reminders | Recurring income | Opus, needs Cardcom sandbox |
| O9 → B1-B7 | Multi-plate orders, then Duo/Family bundles | Same-time bundles; touches kitchen + counter | see "Next build" |
| O10 ✅ | Manager screen: create coupons, edit plans, see subscribers | Change offers without a release | Sonnet |
| O11 → T1, T2 | Terms page + lawyer/accountant sign-off | Legal risk on money held for guests | T1/T2 build; sign-off Ahmed |

O8, win-back, O11 sign-off parked in "Later".

The data model is in the migration; read it rather than a copy here.

## Edge cases

Money
- Discount larger than the total: clamp at 0, never negative.
- Total is ₪0 (plain plate on a credit): skips payment, goes straight to the kitchen, writes no
  card row. Check `check_new_order`, `guard_order_status`, and the counter view all allow this.
- VAT is computed on the discounted total, with the existing rounding.
- Percent discount rounding: state one rule, same in Dart and SQL; add to parity test.
- Webhook amount must match the discounted `orders.total`, not the old quote.
- Price change while a guest has the screen open: server answer wins; show the new price before charging.

Concurrency
- Last credit used from two phones at once: lock the subscription/profile row; second gets `no_credits`.
- Coupon with one use left redeemed twice at once: lock the coupon row.
- Retried `place_order` with the same idempotency key: must not spend a second credit or coupon.
- (O8) Renewal job runs twice, or two workers overlap: unique on (subscription, period_start).
- Provider webhook replays a renewal: existing `unique (provider, provider_txn_id)` covers it; test it.

Reversals
- Order cancelled or expired unpaid: credit returned, coupon released. Both paths:
  `cancel_order` and `private.expire_unpaid_orders`.
- Late card payment on an expired order (`needs_refund`): restored credit must not be spent twice.
- Refund of a plan with credits already spent: refund the rest at the price per plate paid, not ₪49. Refund after the
  guest's open orders finish: a plate cancelled later returns to an expired lot and isn't refunded.

Lifecycle
- Renewal card declines: `past_due`, retry at 1, 3, 5 days, then `ended`. Credits already paid
  for stay until their expiry. No new credits, no early access.
- Pause across a renewal date: period shifts, no charge. Second pause in same period refused.
- Upgrade mid-month: new plan starts now, old unused credits kept to their expiry. Downgrade: at next period.
- Cancel then resubscribe in the same period: no double credits.
- Rollover over cap: cut to the cap; show it before the renewal.
- Plan price raised: existing subscribers keep theirs until told in advance and given a way out.
- Plan retired while subscribers remain: `active=false` hides it, doesn't end them.

Identity
- OTP phone already belongs to another account: this is a reinstall. Must merge anonymous
  orders into the verified account without letting a stranger take over. Hardest case in O2.
- Phone number changes owner, or guest gets a new number: support path via staff.
- SMS not delivered or OTP rate limited: guest can still order at full price.
- Kiosk: shared device. Never keep a member signed in; staff or kiosk flow stays full-price until decided.

Offline and UX
- Offline at checkout: last known balance is shown as stale; server decides.
- Coupon errors each get a plain Arabic line: expired, used up, not your first order, too small.
- Early access: clock taken from server only; changing the phone's clock unlocks nothing.
- Early-access dish sold out for members at public time: normal out-of-stock path.
- Arabic plate counts: طبق واحد, طبقان, 3-10 أطباق, 11+ طبقًا. Use the project's plural helper.

## Execution notes for the implementing model

- Read before writing: `20261101130000_module14_offers.sql` (latest `place_order`, `cancel_orders`),
  `20261022140000_module12_payment_state.sql` (`expire_unpaid_orders`, `mark_paid_*`), `private.quote_plate` in
  `20261022120000_module12_israel.sql`, `tool/catalogue_seed.dart`.
- `place_order`'s latest body is now in the Module 14 migration. Replace functions with `create or replace` in a new migration, copying the latest body. Don't
  edit old migrations. Function signatures change only with an explicit drop of the old one.
- Keep `set search_path = ''` and schema-qualified names, and `private.` for helpers.
- Money is `Money`, integers only, never doubles. Follow the rounding formula in `includedTax`.
- Don't run `dart format` over `lib/`; format only new files.
- Run `dart run tool/catalogue_seed.dart` after a price change; `test/tool/catalogue_seed_test.dart`
  fails on stale output.
- New provider calls go behind `PaymentProvider` in `supabase/functions/_shared/payment_provider.ts`;
  handlers don't know Cardcom exists. Amounts come from rows, never from the app.
- Verify on a real SMS provider: the anonymous-to-phone upgrade and its `phone_exists` path; the
  SDK source confirms the API, but neither has been run live. Cardcom v11 token
  and recurring flow against Cardcom's own docs, since the only sources found so far are third-party.
  Whether Cardcom's Apple Pay supports recurring.
- Run the `rls-auditor` agent on every migration before deploy. Extend `supabase/tests/module11_rls.sql`
  with a hostile guest spending someone else's credits, self-granting a plan, and redeeming unlimited coupons.
- UI: `flutter-design-rules` skill, real tokens, digits 0-9, match the mockup.
- Tests must be proven non-vacuous: double-spend and replay tests get the lock removed once, watched
  fail, and restored.

## Do on Opus

See "Do on Opus (B, R, T)". O8 later. These are money and identity: a subtle mistake gives away free
food or charges a guest twice, and it passes a casual test.

## Open for humans (O11)

Not legal advice. Sources found are law-firm notes and class-action commentary, not statute text.
- Lawyer: Israeli Consumer Protection Law on renewal notices (one firm's summary cites a 30 to 60 day
  window for fixed-term deals), explicit consent, cancel-any-time, cancellation fee, and refunds of unused credits.
- Accountant: when VAT and the tax invoice fall due on prepaid plates.

## Acceptance

Done when: a plate's bill matches in Dart and SQL for every combo with each discount type; two
concurrent spends of one credit yield one success; a retry spends nothing extra; a cancelled order returns
its credit; a hostile guest fails every RLS test; a verified member keeps their plan after reinstall;
cancel in two taps (O8, once plans renew); analyzer has 0 errors and the full suite passes.
B/R/T done when: a 2-plate order costs the same in Dart and SQL for 1-4 plates and every discount type; two plates of
the last portion are refused whole; a 2-plate credit spend across 2 lots and its cancel leave both lots exactly as before;
the kitchen shows every plate; a referral rewards once, after `COMPLETED`, never for your own code, never past the cap;
plans can't be sold while the terms are unreviewed.

## Sources

- https://developer.apple.com/app-store/review/guidelines/
- https://support.google.com/googleplay/android-developer/answer/9858738
- https://www.restaurantbusinessonline.com/marketing/sweetgreens-experiment-subscriptions-ending
- https://www.restaurantdive.com/news/panera-limits-sips-club-one-drink-daily/825122/
- https://www.ebnlaw.co.il/media-center/fixed-term-agreement-practices/
