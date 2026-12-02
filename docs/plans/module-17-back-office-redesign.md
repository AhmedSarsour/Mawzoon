# Module 17 — Back office redesign

**Status:** Shipped (R1–R12) and re-checked 2026-12-02. Analyzer 0 errors. Full suite: 1514 pass,
25 goldens fail with the same pixel counts as on `ce433d6` (which fails 31). Not committed.

Mockup: https://claude.ai/code/artifact/30cdd7c6-386b-42b9-81c9-254d213d34b2
Scope: `lib/features/manager_suite/**`, `lib/main_manager.dart`. No server, RPC or write-path changes.

## ⚠ Needs Ahmed's eye

- `stock_delivery_dialog.png` was regenerated (Ahmed approved): the page behind the dialog was
  redesigned. It was already failing before.
- Help copy in `office_help.dart` was wrong and was fixed (Ahmed approved): order search matches the
  last **2** phone digits, not 4; Recipes has no note field and shows no author.
- Open, older than this module: stock amounts are forced left-to-right (`inventory_screen.dart`
  `_StoreCard`), so Arabic shows the number left of «كجم»; read right-to-left the unit comes first.

## Re-check 2026-12-02

- Screenshots with real fonts (temporary test, deleted): all 7 pages, narrow and wide, Arabic.
- Fixed: coupon pane label now matches the form («أقصى عدد استخدامات»); inventory help writes
  «كجم» like the stock screen. New test in `office_help_test.dart`, seen failing with «كغ».

## What shipped

| Item | Where |
|------|-------|
| R1 rail / bottom bar | `manager_shell.dart`, `domain/manager_navigation.dart` |
| R2 page header, "⋯", the one filled button | `office_page_header.dart` |
| R3 "?" glow, side panel (wide) / bottom sheet (narrow), remembered per page | `office_help_ui.dart`, `domain/office_help.dart`, `services/shared_preferences_help_seen_store.dart` |
| R4 Today: dark hero, 3 tiles, funnel, top plates, money leaks | `office_today_screen.dart`, `office_today_cards.dart` |
| R5 needs-attention card | `office_attention_card.dart`, `domain/attention.dart`, `domain/attention_copy.dart` |
| R6 inventory dot, orders badge | `manager_shell.dart` |
| R7 inventory: 2 views, summary numbers, store cards, "⋯" | `inventory_screen.dart`, `ingredient_picker.dart`, `domain/stock_summary.dart` |
| R8 orders: list + pane (wide), sheet (narrow) | `office_orders_screen.dart` |
| R9 offers: ticket tiles, detail pane, success snackbar | `offers_admin_screen.dart`, `offer_rows.dart` |
| R10 customers (erase in "⋯"), activity, recipes | their screens |
| R11 layout constants, segmented switch | `manager_layout.dart`, `office_segmented.dart` |
| R12 tests + goldens | `office_redesign_test.dart`, `office_copy_redesign_test.dart`, `office_fakes.dart`, `manager_today_{light,dark,narrow}`, `manager_help_sheet` |

## Choices made while building

- An alert opens Orders over **30 days**, so nothing it counted is outside the span.
- The badge is first read when the server confirms "manager" (a non-manager asks nothing), then each
  time Orders is left.
- Today's 3 tiles stay in one row on a phone (as the mockup); they stack when a tile would be under
  `kpiMinTileWidth × text scale`. This replaces the old "1 column under ~520dp".
- Inventory opens on the store view (as the mockup). A summary number opens the matching dishes.
- No gauge on store cards: nothing records a "full" level. The status line is plates left on the dish
  that draws hardest on that ingredient.
- Only a plain success is a snackbar. Refusals and "hand the guest ₪X" stay on the page.
  Deal values keeps its own inline notice.
- Money on Today, Orders and Customers uses `shekels()` (no `.00`).
- Customers now show first order too (the help text promises it).

## Corrections to earlier plan facts

- The server **does** auto-cancel unpaid orders (`private.expire_unpaid_orders`, per-minute cron,
  `orders.payment_due_at`). Still no timer in the UI: the office models carry no due time.
- "Unpaid" filter (`AWAITING_PAYMENT`) and `unpaidOrders` (placed, `paid_at` null) are the same set:
  every order starts `AWAITING_PAYMENT` and only payment moves it on.

## Acceptance criteria — evidence

1. Reachable: `office_redesign_test.dart` "everything is still reachable" + the existing screen tests
   (count, write-off, calibrate, refunds, deal values).
2–3. Rail and bottom bar: `manager_shell_test.dart`.
4. Every page uses `OfficePageHeader`.
5. Help: 9 widget tests.
6. Today: `manager_today_*` goldens + simulator.
7. Goldens light / dark / narrow / English; 21 layout cases (7 pages × narrow 1.3, narrow 2.0,
   wide 2.0, English). Analyzer 0 errors.

Simulator (Arabic RTL): `flutter run -t lib/main_manager.dart` on iPhone 17 Pro Max with the saved
manager session (live data, an empty day): Today. Help sheet and iPad wide shots used a temporary
launcher, since deleted (iPad data was fake).

## Regression proofs (bug put back → test failed → restored)

Opus share: Today visible to non-manager · late "yes" resets the pick · `isManager` error unhandled ·
taken-off dish flagged · coupon window exclusive · Arabic-Indic digit in help · inventory dot off ·
section switch removed (first test was vacuous; now asserts the fetch).

Sonnet share: help says 4 digits · recipes help promises a note · hero figure with `ltr()` marks
(8px overflow) · bottom bar fixed at 52 · card aside not flexible · order row money column rigid ·
order detail header a `Row` · recipes heading rigid · sheet survives page change · sheet survives
breakpoint · glow ignores "seen" · glow ignores reduce-motion · marked seen when glow starts ·
alert opens 7 days · alert filter sticks · badge not re-read · picked offer lost on reload · refusal
hidden · coupon days counted in 24h blocks · attention card not live · non-manager reads office ·
badge off.

## Not in this module (mockup shows it, data or scope doesn't)

- Sparklines, coupon usage, unpaid timer, "future steps" on an order, counts inside filter labels.
- Moving a held-back dish's date: only by holding back the same dish again.

## Footguns for the next change

- A string wrapped in `ltr()` laid out with **unbounded width** (inside `FittedBox`) comes out two
  lines tall. For a lone figure use `Text(..., textDirection: TextDirection.ltr)`; keep `ltr()` for
  figures inside Arabic sentences.
- Test `setSurfaceSize` doesn't change `MediaQuery`. The help sheet reads it: use `tester.view`.
- On wide screens the picked row also appears in the detail pane: scope text finders to
  `orders.list` or `offer.<id>`.
- Don't `dart format` existing `lib/` files.
- Goldens draw text as boxes (no fonts loaded). To read a screen, load the fonts as
  `premium_home_golden_test.dart` does, plus an `Arial` stand-in for Arabic units.
- The 25 goldens that drift on this machine: plate, order_home, premium_home, checkout,
  kitchen_display, staff_gate, `stock_count_mode`, `menu_rail_guest`. The stop hook flags the last two
  whenever manager files change.
