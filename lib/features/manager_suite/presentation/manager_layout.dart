import 'package:flutter/widgets.dart';

import '../../../ui_primitives/theme/theme_context.dart';

/// Back-office sizes: one place to tune them (Module 17).
abstract final class ManagerLayout {
  /// Width at and above which the side rail replaces the bottom bar.
  static const double railBreakpoint = 900;

  /// The side rail's width.
  static const double railWidth = 236;

  /// The detail pane beside a list (orders, coupons) on wide screens.
  static const double detailPaneWidth = 340;

  /// The "?" help sheet's width on wide screens.
  static const double helpSheetWidth = 380;

  /// Times the "?" glows on a page's first visit. 0 = never.
  static const int helpPulseCount = 2;

  /// Most items the "needs attention" card lists.
  static const int attentionCap = 4;

  /// An active coupon ending within this many days is flagged.
  static const int couponExpiryWarnDays = 3;

  /// Corner radius of the dark hero card.
  static const double heroRadius = 22;

  /// The hero's money figure. It shrinks to fit, never wraps.
  static const double heroFigureSize = 52;

  /// Height of the hero's orders-by-hour bars.
  static const double heroChartHeight = 112;

  /// Content width at which Today puts cards side by side.
  static const double todayColumnsBreakpoint = 760;

  /// Narrowest a Today number tile may be (at text scale 1.0) before the three
  /// stack into one column.
  static const double kpiMinTileWidth = 104;

  /// Content width at which a list gets a detail pane beside it.
  static const double splitBreakpoint = 720;

  /// Most best sellers Today lists.
  static const int topPlatesShown = 5;

  /// Narrowest a storage-area column gets before Inventory drops a column.
  static const double storeColumnMinWidth = 240;

  /// The "?" circle. Its tap area stays [ManagerMetrics.touchTarget].
  static const double helpButtonSize = 28;

  /// One glow of the "?".
  static const Duration helpPulseCycle = Duration(milliseconds: 1400);

  /// How far the glow spreads past the "?".
  static const double helpPulseSpread = 12;

  /// How strong the glow starts; it fades to nothing as it spreads.
  static const double helpPulseOpacity = 0.45;

  /// The wide help sheet's slide.
  static const Duration helpSlide = Duration(milliseconds: 280);

  /// Tallest the narrow help sheet gets, as a share of the screen.
  static const double helpSheetMaxHeight = 0.85;

  /// Strength of a tinted background (badges, alerts, ticket codes).
  static const double washAlpha = 0.11;

  /// How faint old numbers go while new ones load.
  static const double staleOpacity = 0.5;
}

/// A page card: lighter than the canvas by day, one step up by night. Never
/// the hero's colour, so the hero stays the one block that stands out.
Color officeCardColor(BuildContext context) =>
    context.colors.brightness == Brightness.dark
        ? context.colors.structure
        : context.colors.porcelain;

/// A quiet tint of [tone].
Color officeWash(Color tone) =>
    tone.withValues(alpha: ManagerLayout.washAlpha);

/// Minimum sizes shared by every back-office screen. Platform 48dp, not the
/// kitchen's 64: it is read at a desk by someone looking at it, and the space
/// saved goes to showing more at once.
abstract final class ManagerMetrics {
  /// Minimum edge of anything tappable.
  static const double touchTarget = 48;

  /// The width a stock column wants before the board adds another.
  static const double columnWidth = 420;
}

/// The dark hero card's colours: the one dark block on a page (Von Restorff).
/// Dark mode can't go darker than the canvas, so it lifts to the elevated
/// surface and leans on a hairline border instead.
({Color background, Color ink, Color inkSoft, Color bar, Color? border})
    officeHeroColors(BuildContext context) {
  final bool dark = context.colors.brightness == Brightness.dark;
  final Color ink = dark ? context.colors.ink : context.colors.canvas;
  return (
    background: dark ? context.colors.structureElevated : context.colors.ink,
    ink: ink,
    inkSoft: ink.withValues(alpha: 0.62),
    bar: ink.withValues(alpha: dark ? 0.13 : 0.16),
    border: dark ? context.colors.hairline : null,
  );
}
