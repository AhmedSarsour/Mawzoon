# Module 13 — Premium experience: open → see a plate → one tap

Status: **everything buildable is shipped (2026-11-01), behind
`LaunchSwitches.premiumHome = true`. `app_events` is applied live.** Open:
1. **F2 — blocks launch:** Ahmed confirmed (2026-11-01) the current
   `assets/food/components/*.webp` are AI or placeholder, which the "real photos only"
   decision bans. Replace all of them with real kitchen shots, plus the 5 missing: bulgur,
   smashed beef, pulled beef, sweet potato, quinoa. Same filenames: no code change.
2. **X4 push + X6 iOS Live Activity:** need a Firebase project and an APNs key.
3. **Q2 numbers:** need a mid-range Android device (`flutter run --profile`).
Mockup:
https://claude.ai/artifact/CnhDQ1UcVsSNREYDFVAxfX — 1 today (against), 2 first launch,
3 home (recommended, interactive), 4 returning guest, 5 swap sheet (interactive),
✕ full menu grid (rejected: Hick's Law), plus the real-plate component.

Supersedes the *layout* of `home-premium-restaurant.md` (track switch, carousel, macro
dock). Its **decisions still hold** — read them, don't re-litigate:
- Real kitchen photos only, no AI/stock food in the shipped app (see D6 below).
- Brand hexes in `MawzoonBrand` are immutable; colours via `context.colors.*`.
- Fonts: IBM Plex Sans Arabic + Plus Jakarta Sans. Units `45 غ بروتين`.
- Olive is the order-button colour (`colors.olive` / `onOlive`).

## Why (what's wrong today, from a live screenshot, 2026-10-27)

The first thing a hungry guest sees is an **empty grey plate** (top 40% of the screen), then
a mode switch ("أطباق الشيف / ابنِ طبقك" — a decision before they've seen food), a
half-cut card carousel, and a dock full of zeros ("0 kcal", "C0 F0 GL0", "0 / 40 g") with
a **disabled** order button. Every element asks for work; none of it is food. Fonts also
fall back to the system font on device (`google_fonts` runtime fetch fails offline/first
launch) — a big part of "doesn't look premium".

**The lazy guest's job:** "I'm hungry, show me something good, let me get it." Mawzoon has
6 chef plates, not 200 items — so we can beat McDonald's: no categories, no search, no
cart. **Open → a delicious plate is already chosen → one tap.**

Research takeaways (sources at the bottom):
- McDonald's/Sweetgreen: the home surfaces *ready meals and your last order*, not the
  builder. Customisation is a detour, sequenced like you'd build the bowl.
- DoorDash: defer anything that isn't food (accounts, permissions) until after value.
- Appetite: picture quality is the single strongest driver in food-app satisfaction
  studies (incl. a 2024 Saudi study); minimal UI around large food photography.
- Award-level apps (Apple Design Awards "Delight", "Visuals"): one idea per screen,
  motion only at the moment that matters, physical-feeling materials.

---

## Shipped (2026-10-27)

Code map:
- `lib/features/premium_home/domain/guest_habits.dart` — `GuestHabits` (welcomed,
  portion, last 30 plates by id), `heroFor` (usual → first orderable chef plate → null),
  `isOrderable`, `greetingAt`, `HabitStore` + `MemoryHabitStore`.
  `lib/services/shared_preferences_habit_store.dart` (key `mawzoon.guest_habits.v1`).
- `presentation/real_plate.dart` — painted porcelain in perspective + contact shadow +
  real cutouts with blurred shadows; stagger lives in one controller (`Interval`), no
  timers. Missing photo → tinted disc with the name. Knobs: `PillLayout.tilt` (moved from `RealPlate.tilt` by the pill plate, see home-pill-plate.md), `RealPlate.depth/drop`.
- `presentation/premium_home_screen.dart` — stage glow, top bar (greeting, theme), open-
  order chip, hero + badge ("مميز" / "طلبك المعتاد"), name/line/frequency, fact chips →
  nutrition sheet, portion switch (saved), chef rail (sold-out greyed, selected scrolled
  into view), olive order button (label "اطلب الآن" / "اطلبه مجددًا" / "طلبك بانتظار
  الدفع"), "عدّل المكوّنات" → `swap_sheet.dart`.
- `presentation/welcome_screen.dart`, `premium_entry.dart` (welcome vs home).
- `lib/features/order_home/application/order_flow.dart` — `OrderFlow` mixin (checkout →
  receipt, resume open order) now shared by the old and new homes.
- `signaturePlateFor` moved to `features/curated_menu/domain/signature_match.dart`
  (re-exported from `order_wire.dart`). `arabicTimes` added to `arabic_count.dart`.
- F1: fonts in `assets/fonts/` (OFL texts beside them), `pubspec.yaml` `fonts:`,
  `BundledMawzoonFonts` is the default in `AppTheme`/`MawzoonTypography`.

Proof:
- `dart analyze`: 0 errors (2 pre-existing warnings in `app_theme.dart`).
- `flutter test`: 980 pass (41 new: 14 domain, 20 widget, 5 golden, 2 font guard).
- `bash tool/live_e2e.sh` → E2E PASS.
- Goldens with the real fonts loaded: `test/features/premium_home/goldens/` (dark, light,
  EN, returning, welcome) — each looked at.
- Simulator screenshots (iPhone 17 Pro Max): home dark, welcome dark, returning light.
- Planted bugs, each caught then restored (11): last order ignored; sold-out hero kept;
  order not remembered; unpaid order ignored; portion not saved; sold-out rail tappable;
  welcome portion ignored; month ignored in counts; reduce motion ignored; frequency shown
  on one order; runtime-fetched fonts (font guard).

Deviations / notes for the next session:
- Q4: the plate is bundled and the menu defaults to "everything", so there's no loading
  screen to shimmer. While a photo decodes the slot shows a static soft silhouette.
- Welcome uses "حوالي 501 سعرة" (a `~` lands on the wrong side in RTL).
- The old `OrderHomeScreen` stays (switch off) with its tests; delete after a release.

## Shipped (2026-11-01): the rest

- **H3 complete:** old photo lifts (`AnimatedSwitcher`), plate wobbles only when the dish
  changes, not the portion.
- **Q2 (code part):** `_precacheMenu` decodes the menu after first frame. Decode width
  depends only on the screen (`RealPlate.decodeWidth`) so these are the same cache entries.
- **Edge 21:** home refreshes the open order and greeting on resume, flushes events on hide.
- **Q4:** `ServerMenuAvailability.reachable` → "بلا اتصال" pill.
- **O3 + Android half of X6:** `order_tracking/domain/ready_notice.dart` (`noticeFor` is
  pure), `services/local_ready_notifier.dart`, offer card on the receipt. Nothing is sent
  before payment. **Local only:** works while the app is alive in the background, and the
  card says so. iOS gets only "ready"; Android also gets a quiet ongoing line.
- **X3:** Hero (`orderHeroTag`) from the home plate into the receipt's check mark.
- **X1:** `sensors_plus` 7.1.1, `domain/plate_tilt.dart` (two low-pass filters),
  `services/sensor_plate_tilt.dart`. Off under reduced motion and in the background.
- **X2:** `shaders/steam.frag`, painted over the plate after a swap; waits for the photos
  to land. An earlier stronger version fogged the food: keep it faint.
- **Q5:** `app_events`: client may insert only `event, props`; server sets owner and time;
  no client reads; 300/hour cap; 512-byte props; 90-day cron trim. `BufferedEventLog`
  batches (20 events or 30 s, max 100 offline). Props are plate id and portion only.
  Mention anonymous usage events in the privacy policy before launch.
- **X5:** `lib/main_kiosk.dart`, `features/kiosk/`. **Each customer gets a new anonymous
  session (`KioskSession`)**: one tablet as one guest would refuse the 2nd customer with
  `unpaid_order_open`. 60 s idle or "انتهيت" resets. Attract loop shows only fully
  photographed plates. Portrait, not the plan's two columns. **Lock the tablet with
  Guided Access / screen pinning; an app can't do it itself.**
- `RealPlate` perspective now scales with size (a fixed term clipped the plate on a tablet).
- `tool/live_e2e.sh` printed through `head -40`, which hid the verdict; now `tail -80`.

Proof (2026-11-01): `dart analyze` 0 errors; `flutter test` 1009 pass; live E2E PASS incl.
real kiosk session reset; Android debug APK and iOS simulator build; SQL test passes on
local Postgres with stubbed `auth`/`cron` (5 planted holes caught) and on live (rolled
back); live E2E sends a real event; 27 more planted Dart
bugs caught. Bugs the checks found: steam controller created in `dispose` on a dead widget;
tablet clipping; reversed GLSL `smoothstep`; steam washing out the food. Not verified:
parallax and notifications on a real device; Hero flight by eye.

## Phases and items (stable IDs — approve a subset)

Order: **F → H → O → R → Q**, then **X** (beyond). Each item: what · why (effect) · who.

### F — Foundations (nothing looks premium without these)

- ✅ **F1 Bundle the fonts** · Sonnet. Ship IBM Plex Sans Arabic (400/500/600/700) and Plus
  Jakarta Sans (500/700/800) as assets; use `BundledMawzoonFonts` in `AppTheme` by default;
  `GoogleFonts.config.allowRuntimeFetching = false`. Why: today's device renders system
  fonts — the brand voice is lost (aesthetic-usability effect). Test: a test fails if any
  `TextStyle` in the default theme has a family not declared in `pubspec.yaml`.
- **F2 Real component photos, complete set** · Ahmed + Sonnet. Missing today: bulgur,
  smashed beef, pulled beef, sweet potato, quinoa (5 of 6 chef plates can't render fully).
  Spec (extend `docs/design/photo-spec.md`): top-down, 1024², transparent PNG/WebP, light
  from top-left, ~70% fill, same plate scale. **Structural guard:** a test fails if any
  orderable component lacks `imageAsset`, so a new dish can't ship without a photo.
- ✅ **F3 The Stage** · Sonnet. A warm spotlight behind the hero plate: a radial wash of
  `colors.ember` at ~0.20 alpha over `colors.canvas` (no new hex). Dark theme is the
  showcase (food on dark reads richer); light theme gets the same wash at lower alpha.
  Why: figure-ground — the plate is the only lit object, so the eye lands there first.

### H — Home (the screen the guest lands on)

- ✅ **H1 No empty state, ever** · Sonnet. Home opens with a complete chef plate already
  selected (first launch: the house plate `ember_standard`; returning: R1). Why: default
  effect + zero-decision start; the plate is food, not a form.
- ✅ **H2 RealPlate widget — photoreal 3D plate** · **Opus** (visual quality is the whole
  point and easy to get subtly cheap). Replaces the flat compartment painter on home:
  ceramic plate drawn in a `CustomPainter` (rim gradient, inner well with inset shadow,
  specular highlight, 8–10 pt edge thickness), tilted with
  `Matrix4.identity()..setEntry(3, 2, 0.0011)..rotateX(-0.8)`, contact shadow ellipse
  under it, the three real cutouts placed in a triangle with soft drop shadows. Decoded at
  display size (`ResizeImage`, ~2× logical width). Keep `TriPartitionPlate` for the
  builder sheet only if still used; otherwise delete (no dead code).
- ✅ **H3 Plate swap motion** · Sonnet (after H2). Picking another chef plate: the old food
  lifts and fades (120 ms), the new cutouts drop in one by one with a spring (protein →
  carb → fiber, 60 ms stagger) and the plate gives a 2° wobble. Light haptic on settle.
  Why: animation that confirms the action and shows where food came from; this is the
  screen's one peak moment (motion budget spent here, nowhere else).
- ✅ **H4 Chef rail** · Sonnet. Below the name: "أطباق الشيف" + 6 round thumbnails (the
  plate's protein cutout on porcelain), selected one ringed in `MawzoonBrand.warmMaize`.
  Replaces the carousel and the track switch. 6 items fits working memory (Miller) and
  Hick's Law stays flat because nothing is required — the default is already good.
- ✅ **H5 One live order button** · Sonnet. Bottom: "اطلب الآن · 49.00 ₪", always enabled
  (the plate is always complete), olive, 60 pt, opens the existing checkout sheet. Why: one
  primary action per screen; the price on the button removes a "how much?" glance.
- ✅ **H6 Name, two facts, portion** · Sonnet. Plate name (display), components line, two
  chips (`501 سعرة`, `54 غ بروتين` — `arabicKilocalories`, Western digits), and a small
  segmented "عادي / رياضي" that drives `PlateBuilderController.setScale`. Delete the macro
  dock (protein bar, GL, zeros). Nutrition detail moves behind a tap on the chips (sheet).
  Why: cognitive load — the guest wants food first; the health story is one tap away.
- ✅ **H7 "عدّل المكوّنات" → swap sheet** · Sonnet. A quiet text button under the CTA opens a
  bottom sheet: three photo-chip rows (protein, carb, fiber), the chosen chip ringed; the
  plate behind updates live; "تم · price" closes it. Replaces the "ابنِ طبقك" track.
  If the result equals a chef plate, show that plate's name (`signaturePlateFor`); else
  "طبقك". Why: progressive disclosure — the builder exists for the 10% who want it,
  without taxing the 90% who don't.
- ✅ **H8 Active-order chip** · Sonnet. If the guest has an open order (Module 12
  `OrderTracker.openOrder`), a slim card at the top: "طلبك M-41 في المطبخ" / "بانتظار
  الدفع" → opens `OrderStatusScreen`. And the order button becomes "طلبك بانتظار الدفع"
  while one is unpaid, so the guest never hits the `unpaidOrderOpen` refusal. Keep A5
  (cold launch lands on the order) — the chip covers the warm return.
- ✅ **H9 Sold-out honesty** · Sonnet. A chef plate with any component sold out
  (`MenuScope.of(context).availability`) shows greyed in the rail with "نفد اليوم"; the
  default/hero skips to the next orderable plate. Never a dead order button.

### O — First launch (onboarding is one question)

- ✅ **O1 Welcome = one question** · Sonnet. First launch only: the real plate, "صحن متوازن.
  جاهز بنقرة.", and two big cards — "وجبة عادية ~500 سعرة" / "بعد التمرين ~780 سعرة". Either
  tap stores `PortionScale` and lands on home with the house plate. No account, no
  permissions, no carousel of slides. Why: time-to-food; the one question is one the guest
  must answer anyway (portion), asked once (commitment + default).
- ✅ **O2 Remember the answer** · Sonnet. `shared_preferences` key `portion.default`; home
  and checkout start at it. Changing the segmented control on home updates it.
- ✅ **O3 Ask for notifications after value** · Sonnet. Not at launch. On the receipt screen
  (Module 12 A2): "نبلغك لما يجهز صحنك؟" → system prompt. Why: benefit-framed permission at
  the moment it's useful (DoorDash/CleverTap pattern). Needs Q-side push later (X4); until
  then use local notifications driven by the tracking stream while the app is open.

### R — Habit (the second visit is faster than the first)

- ✅ **R1 "طلبك المعتاد"** · Sonnet. Returning guest: the hero is their last placed plate
  (signature or custom, with its portion), labelled "طلبك المعتاد"; button "اطلبه مجددًا".
  Local store of the last 10 placed drafts (no PII). Why: habit loop — the second order
  is one tap with zero browsing.
- ✅ **R2 Frequency line** · Sonnet. "طلبته 4 مرات هذا الشهر" under the name when ≥2
  (counted noun via a new `arabicTimes` helper: مرة / مرتين / 3 مرات / 11 مرة). Why:
  identity ("this is my plate"); never a streak or guilt — no dark patterns.
- ✅ **R3 Greeting by time** · Sonnet. "صباح الخير" / "مساء الخير" in the top bar. Cheap
  warmth; no data.

### Q — Quality bar (what makes it "enterprise")

- ✅ **Q1 Feature switch** · Sonnet. `LaunchSwitches.premiumHome` (default true after QA).
  Old home kept until the switch has been on for a release, then deleted with its tests.
- ✅ **Q2 Performance budget** · Sonnet, proof on device by Ahmed. Hero ready in < 300 ms
  after first frame (precache the 3 hero cutouts + rail thumbs in
  `didChangeDependencies`); 60 fps during H3 on a mid-range Android (`--profile`,
  raster thread < 8 ms); app size growth from fonts+photos < 4 MB.
- ✅ **Q3 Accessibility** · Sonnet. Every rail item a real button with the plate name as its
  label; plate image `Semantics(label: name + components)`; text scale 1.3 without
  overflow; reduce-motion → H3 becomes a 150 ms cross-fade; 48 dp targets.
- ✅ **Q4 States** · Sonnet. Menu still loading → plate silhouette with a soft shimmer
  (no spinner); offline with cached menu → normal UI + small "بلا اتصال" pill, order
  button explains on tap; nothing cached → one friendly retry screen.
- ✅ **Q5 Funnel analytics (privacy-first)** · **Opus** (RLS + no PII). Supabase table
  `app_events(anon_id, event, props jsonb, at)`, insert-only RLS for the owner, no reads
  by clients. Events: `app_open`, `plate_viewed`, `plate_switched`, `customize_opened`,
  `order_tapped`, `order_placed`. Lets Ahmed see where lazy guests drop. Ask Ahmed first
  (D4).
- ✅ **Q6 Tests & goldens** · Sonnet. New goldens: home dark/light/EN, returning, welcome,
  swap sheet, sold-out rail, small phone (375×667). Rewrite the thumb-zone tests for the
  new layout contract: *everything tappable in the bottom 55% except the rail*; *order
  button always enabled with a complete plate*.

### X — Beyond (do after H/O/R ship and Ahmed has used it)

- ✅ **X1 Parallax tilt** · Sonnet. The plate tilts ±3° with device motion (`sensors_plus`,
  pinned) — the "it's real" feeling. Off under reduce-motion and when the app is in the
  background.
- ✅ **X2 Steam** · **Opus** (fragment shader). A faint steam shader over hot plates for 2 s
  after a swap. Cut if it costs frames.
- ✅ **X3 Order peak moment** · Sonnet. After "اطلب الآن" succeeds, the plate scales into
  the receipt's code card (shared-element `Hero`) — peak-end rule: the last moment of
  ordering is the most beautiful one.
- **X4 Push when ready** · **Opus**. Server push (FCM/APNs via an edge function on
  `orders.status → READY`). Needs Firebase setup (D5).
- ✅ **X5 In-store kiosk mode** · **Opus** for lockdown. `lib/main_kiosk.dart` on an iPad at
  the counter: same home, giant targets, idle attract loop (plates rotating), resets after
  60 s idle, pay-at-counter only, no guest data kept. The McDonald's kiosk, with 6 plates.
- **X6 iOS Live Activity / Android ongoing notification** for the order status · Opus.

---

## Decisions for Ahmed

| # | Question | Default if unanswered |
|---|---|---|
| D1 | Dark as the default look for guests? (Light stays available) | Follow the phone (today) — **taken** |
| D2 | Keep "ابنِ طبقك" as a visible tab, or only behind "عدّل المكوّنات"? | Behind the sheet (H7) |
| D3 | Portion question on first launch (O1), or skip onboarding entirely? | O1 |
| D4 | Funnel analytics (Q5) — OK to record anonymous events? | Ahmed: "build all" → built; live migration still needs his go |
| D5 | Push notifications (X4) — set up Firebase? | Later |
| D6 | Are the current `assets/food/components/*.webp` real kitchen photos? | **Ahmed: no, AI or placeholder.** All must be replaced before launch (F2) |

## Edge cases

1. First launch offline: welcome works (bundled assets); home shows Q4 "nothing cached".
2. Menu loads after home is shown: hero must not jump to a different plate unless the
   current one became unorderable (then H9 rule, with the swap animation, once).
3. House plate sold out on first launch → next orderable chef plate becomes the hero.
4. All 6 chef plates unorderable → hero shows the last orderable custom combination if any,
   else "القائمة تتجدّد — جرّب بعد قليل" with no order button (never a dead button).
5. Returning guest's last plate contains a removed/renamed component → fall back to the
   house plate; never crash on unknown ids (catalogue changed between versions).
6. Last plate was custom and equals a signature now → show the signature name.
7. Portion stored as athletic, plate swapped → keeps athletic; prices/kcal update.
8. Price changed since last order (catalogue fingerprint) → show today's price, not the
   remembered one; the server price is still the truth at checkout.
9. Open unpaid order exists → H8: button reads "طلبك بانتظار الدفع" and opens the receipt;
   no refusal round-trip.
10. Open paid order + guest wants another plate → allowed (only unpaid blocks); chip stays.
11. Rapid taps on the rail during H3 → last tap wins; animation retargets, no queue.
12. Swap sheet open while stock changes → the now-sold-out chip greys; if it was chosen,
    the "تم" button explains instead of closing.
13. Missing photo for a component (shouldn't ship — F2 guard) → porcelain disc with the
    component's colour wash and its name; never a broken-image icon.
14. Image decode failure at runtime → same fallback as 13 (`errorBuilder`).
15. Small phone (iPhone SE 375×667): plate scales to fit; CTA + rail stay visible without
    scrolling; name may drop the components line.
16. Text scale 1.3 / bold text: chips wrap, CTA grows; no overflow (golden).
17. English LTR: rail scrolls from the left; digits/price formatting via `Money.format`.
18. Reduce motion: H3 cross-fade, X1 off, X2 off.
19. Dark ↔ light switch mid-screen: the stage wash changes without rebuilding the plate.
20. Tablet/landscape (kiosk X5 only): two-column layout; phone stays portrait.
21. App resumed after hours: greeting (R3) and sold-out state refresh on resume.
22. Guest reinstalls → first launch again (local prefs gone); server-side open order is
    still found via A5 if the anonymous session survived (it won't on reinstall — fine).
23. Accessibility: VoiceOver reads hero as "جمرة التوازن، صدر مشوي وبطاطس وخضار، 501
    سعرة، 49 شيكل"; rail items announce selected state.
24. Analytics (if D4): no phone numbers, no free-text notes, batched, dropped offline
    after 100 queued events.

## Acceptance (I'll treat this as done when)

- A first-time guest goes from cold launch to the checkout sheet in **2 taps** (portion
  card → "اطلب الآن"); a returning guest in **1 tap**.
- No zero, no disabled button and no empty plate is ever visible on home.
- Every chef plate renders with real photos on the real plate (F2 complete).
- Goldens for every new screen in dark/light/EN, reviewed by eye; analyzer 0 errors;
  full suite green; `tool/live_e2e.sh` still passes.
- Q2 numbers measured on a real mid-range Android and recorded here.

## Execution notes (for the implementing model)

- **Don't run `dart format lib`** — the tree isn't formatter-clean; format only files you
  create. Trailing-comma lint: `dart fix --apply --code=require_trailing_commas <dir>`.
- Read before using: `PlateBuilderController` (`replaceSelection`, `setScale`,
  `selection`, `events`), `SignaturePlate.selectionAt(scale)`, `SignaturePlateCatalog.all`,
  `componentImagesFor(selection, decodeWidth:)`, `MenuScope.of(context).availability`,
  `OrderGatewayScope.tracker`, `arabicCounted` (`lib/core/localization/arabic_count.dart`).
- `signaturePlateFor` lives in `lib/services/order_wire.dart` but is pure domain logic and
  H7 needs it in presentation → move it to `features/curated_menu/domain/` (second use =
  extraction point) and re-export from the wire file.
- Real numbers (standard / athletic), from the code: ember_standard 501/744 kcal, 54/84 g,
  49/64 ₪; smokehouse_bulgur 555/831, 45/69, 57/72; smash_and_steam 523/777, 46/71, 49/64;
  slow_and_sweet 522/778, 43/67, 52/67; kofta_al_dente 545/813, 44/68, 49/64;
  sumac_and_quinoa 539/803, 48/74, 49/64. Never hard-code these — read from the domain.
- Tests that will break on purpose: `order_home_screen_test.dart` thumb-zone group, D1/D2/S2
  tests, curated carousel tests, `order_curated_*` goldens. Replace them with the new
  contract (Q6); don't delete coverage without a replacement.
- 3D plate: use a perspective `Transform` on a `Stack` of painted plate + `Image`s; keep
  the plate in a `RepaintBoundary`; precache images. Don't use a WebView or 3D engine.
- Fonts: tests already use `BundledMawzoonFonts` — copy that path for production and add
  the `.ttf` files under `assets/fonts/` with `fonts:` entries in `pubspec.yaml`.
- New packages (only X1): pin exactly with a "why" comment. No bulk upgrades.
- Colours: only `context.colors.*` and `MawzoonBrand`; the stage wash is
  `colors.ember.withValues(alpha: 0.20)`.
- Copy: Western digits always; counted nouns via helpers; keep existing labels
  ("طريقة الدفع", "تأكيد الطلب").

## Sources

- https://uxplanet.org/redesigning-mcdonalds-delivery-application-ui-redesign-project-d66e3c843dc8
- https://uxdesign.cc/mcdonalds-kiosk-ordering-system-ui-ux-case-study-fe7b3693f12c
- https://desirabilitylab.com/backfill/backfill-2025-379-sweetgreen-bowl-customization
- https://fueled.com/blog/sweetgreen/
- https://newsletter.plotline.so/p/onboarding-doordash-calm
- https://clevertap.com/blog/7-hacks-to-effectively-onboard-your-food-delivery-app-users/
- https://pnu.edu.sa/ar/Departments/ScientificSocieties/SaudiArtDesignJournal/Documents/2024/9.pdf
- https://www.apple.com/newsroom/2026/06/apple-reveals-winners-of-the-2026-apple-design-awards/
