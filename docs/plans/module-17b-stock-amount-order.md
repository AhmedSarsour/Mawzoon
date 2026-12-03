# Module 17b — Stock amounts read in Arabic order

**Status:** Shipped: version B (`c80ed62`) and the write-off fix below (the commit after it).
Analyzer 0 errors. Full suite: 1526 pass, 25 goldens fail (the known set). Nothing pushed.
Mockup: https://claude.ai/code/artifact/ea44db5a-096e-40a9-b0cd-ab5ecd690bfd

## ⚠ Needs Ahmed's eye

- `InventoryLedger.deduct` (order draws) still floors at zero while the server's `place_order` lets
  the book go below. Only tests call it today (`recordPlacedOrder`). Wiring it to the app needs the
  same change as the write-off.
- Not checked on a device. On the store card the space before «كجم» looks tight in test renders,
  which use a stand-in for the system Arabic font.

## What shipped

| Item | Where |
|------|-------|
| `QuantityText` / `stockAmountText` | `quantity_text.dart` |
| Six read-only amounts | `inventory_screen.dart`, `stock_movement_dialog.dart` (3), `stock_count_screen.dart`, `recipe_calibrator_screen.dart` |
| Typing box, Arabic: unit, sign, number (right-aligned) | `StockAmountField` in `stock_count_screen.dart` |
| Count line "في الدفتر" wraps (overflowed 13px at 390 wide, text ×2, also before this change) | `stock_count_screen.dart` |
| Tests | `stock_amount_order_test.dart`; one finder in `stock_entry_test.dart` |

Goldens redrawn after reading the diffs: `manager_calibrator_dark`, `manager_inventory_{dark,light,narrow}`,
`stock_delivery_dialog`. `stock_count_mode` was already failing and was left; its diff is now larger.

## Write-off past zero (Ahmed chose "show the negative")

- Preview and local book use `Quantity.minusIntoShortfall`, matching `adjust_stock`. No server change.
- `Quantity.howManyFit` returns 0 for a book in shortfall (no "-4 plates").
- A negative amount on a store card is in the warning colour, like zero.

## Regression proofs (bug put back → test failed → restored)

Forced left-to-right · minus not isolated · old typing box layout · typed text right-to-left ·
count line as a `Row` · preview floors · local book floors · negative plate count · negative card in
ink.

## Footguns for the next change

- `Quantity -` still floors at zero on purpose; only a write-off goes below.
- Don't change `Quantity.format`: its tests and the screen reader labels depend on it.
- Keep the TextField's text direction LTR, or a trailing `.` moves to the wrong end.
- In Arabic, find an amount with `find.text(stockAmountText(...))`: it carries isolate characters.
- Ask "does it fit" with the bundled fonts loaded. The default test font is far wider and reports
  overflows that don't happen.
- Negative amounts never switch to the large unit (`-2500 جم`). Older behaviour of `format`.
- The unit is drawn by `macroUnit` on cards and recipes (Latin face, so Arabic uses a system font).
