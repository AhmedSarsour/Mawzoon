# Module 18: move the app to the logo's emerald and gold

Status: **on hold, Ahmed is consulting the team.** No app colour code changed yet.
Mockup: `docs/design/brand/app-colours-mockup.html`
(https://claude.ai/code/artifact/4e8a4ca4-d139-4033-ae52-28072bf55a4b, private).
Already done: logo files, app icons installed (`docs/design/brand/logo/`).

## The idea

- Emerald = the brand's surfaces. Gold = rare premium marks.
- **Ember stays the one action button.** It is the salmon in the logo, and orange
  stands out against green (Von Restorff).
- Green button is rejected: green already means "balanced" (olive).

## Palette

Checked against the rules in `test/ui_primitives/theme/mawzoon_colors_test.dart`
(36 checks per mode, 0 failures; lowest text ratio 5.13 light, 5.73 dark).

| role | light | dark |
|---|---|---|
| canvas | FBF7EC | 07140F |
| structure | EFE8D8 | 0F221B |
| structureElevated | F5F0E3 | 162C23 |
| porcelain | FFFFFF | 162C23 |
| kcalTint | F6EEDA | 10241C |
| hairline | DBD2BC | 2A473B |
| ink | 11271E | F4EEDC |
| inkSoft | 46584E | A9BDB0 |
| inkFaint | 54645B | 91A69A |
| ember / onEmber | AE4A1B / FFFFFF | E8743F / 07140F |
| olive / onOlive | 2F6B43 / FFFFFF | 72AD7C / 07140F |
| protein | B44527 | E56A4B |
| carb | 8C6114 | E3B04E |
| fiber | 2F6B43 | 72AD7C |
| **emerald** (new) | 0F3B2C | 123B2D |
| **onEmerald** (new) | F8EFD9 | F8EFD9 |
| **gold** (new) | 7D5A12 | E3B75E |

`track` = ink at 10% alpha. `scrim` unchanged. Gold on emerald uses `E3B75E` in
both modes (the light `gold` is for text on cream only).

## Steps

**M1. Tokens.** `lib/ui_primitives/theme/mawzoon_brand.dart` and
`mawzoon_colors.dart`. Why: widgets ask for roles, so most screens follow for free.
- A new role touches 7 places: constructor, field, `dark()`, `light()`,
  `copyWith`, `lerp`, `==`/`hashCode`.
- `bestInkOn` and `toColorScheme` use `MawzoonBrand.smokedObsidian` as the dark
  inverse. Point them at the new dark canvas.

**M2. Tests.** Why: the old hexes are pinned on purpose.
- Update the "brand constants are never altered" group to the new values.
- Add contrast cases: `onEmerald` on `emerald`, `gold` on `canvas`.
- Prove it bites: set light `inkFaint` to `8A9A90`, see the failure, restore.

**M3. Direct brand uses** (these ignore the theme, so M1 will not reach them).
Why: otherwise old cream and charcoal patches stay.
- `features/premium_home/presentation/real_plate.dart` (linen, stone, obsidian)
- `features/premium_home/presentation/premium_home_screen.dart` (maize, obsidian, stone)
- `features/premium_home/presentation/swap_sheet.dart` (maize highlight)
- `features/curated_menu/presentation/curated_track.dart` (maize badge, brown bowl gradient)
- Find them with `grep -rn "MawzoonBrand\.\|Color(0x" lib`. Keep the error red in
  `confirm_sheet_parts.dart`.

**M4. Logo on screens.** Why: text "موزون" and the new logo side by side look like
two brands.
- Full logo: `welcome_screen.dart`, `kiosk_shell.dart`, `staff_gate.dart`.
- Small headers (`premium_home_screen.dart`, `manager_shell.dart`) stay text: the
  logo is unreadable at that height.
- Export transparent PNGs (1x/2x/3x) from `export_icons.py`; do **not** add
  `flutter_svg` (new dependency, patchy mask support).
- The art is Arabic in every language. Give it a semantic label per language.

**M5. Splash.** Why: today it is plain white, then the app turns green (a flash).
- Android `drawable/launch_background.xml`, `drawable-v21/`, `values*/styles.xml`;
  Android 12+ needs `values-v31` with `windowSplashScreenBackground`.
- iOS `Base.lproj/LaunchScreen.storyboard`.

**M6. Web and site.** Why: customers see them too.
- `web/manifest.json` still has Flutter's blue `#0175C2`.
- `/web/` is in `.gitignore` (line 132), so its icons and manifest are never
  committed. Ask Ahmed before un-ignoring it.
- `site/assets/legal.css` repeats the old hexes.

**M7. Goldens and docs.** Why: the brief must show what the app really looks like.
- `flutter test --update-goldens --tags golden`, then **open every changed image**.
- Update the colour sections of `docs/design/brand/mawzoon-brand-brief.html`.

## Edge cases

- Dark mode: the whole ground is green, so the olive "balanced" reward pops less.
  Check on a real phone; keep the check mark and words, never colour alone.
- Gold looks close to the carb colour. Never put gold on a plate, macro bar or chart.
- Red-green colour blindness: protein and fibre must keep their text labels.
- Food photos sit in dark stoneware: check they do not sink into dark emerald.
- Kitchen display and counter: check from 2 m away under bright light.
- Manager screens use olive and ember as status. Colours change, meanings do not.
- Theme switch animates between palettes (`lerp`): a missed new role jumps.
- Store screenshots in `docs/store/` go stale after this.

## Done when

1. `flutter analyze`: 0 errors.
2. `flutter test` passes, goldens inspected.
3. `grep` shows no old hex (`F8F7F3`, `EAE6DF`, `111312`, `1C1F1D`) in `lib/`.
4. Screenshots of home, welcome, kiosk, kitchen in light and dark approved by Ahmed.

## Execution notes

- Never run `dart format` on `lib/`; format only new files.
- Use a failures-only test reporter.
- Verify line numbers and widget names against the source before editing.
- Order: M1, M2, M3 together (one commit), then M4, M5, M6, M7.
- No step needs Opus: values are fixed above and tests guard them.
