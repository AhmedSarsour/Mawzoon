import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import 'inventory_screen.dart' show ManagerMetrics;

/// A filter chip for the office tabs.
class OfficeChip extends StatelessWidget {
  /// Creates a chip.
  const OfficeChip({
    required this.label,
    required this.active,
    required this.onTap,
    super.key,
  });

  /// What it says.
  final String label;

  /// The chosen one.
  final bool active;

  /// Called on tap.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onTap,
        selected: active,
        semanticLabel: label,
        child: Container(
          constraints:
              const BoxConstraints(minHeight: ManagerMetrics.touchTarget),
          // Centered by a shrink-wrapped Center, not Container.alignment: that
          // would stretch the chip to the full width inside a Wrap.
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.base,
          ),
          decoration: BoxDecoration(
            color: active ? context.colors.structureElevated : null,
            borderRadius: context.space.pillRadius,
            border: Border.all(
              color: active ? context.colors.ember : context.colors.hairline,
            ),
          ),
          child: Center(
            widthFactor: 1,
            child: MawzoonText(
              label,
              style: context.type.capsuleLabel,
              color: active ? context.colors.ink : context.colors.inkSoft,
            ),
          ),
        ),
      );
}

/// A row of [OfficeChip]s that wraps on a narrow screen.
class OfficeChips extends StatelessWidget {
  /// Creates the row.
  const OfficeChips({required this.chips, super.key});

  /// The chips.
  final List<OfficeChip> chips;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: context.space.snug,
        runSpacing: context.space.snug,
        children: chips,
      );
}

/// A bordered surface.
class OfficeCard extends StatelessWidget {
  /// Wraps [child].
  const OfficeCard(
      {required this.child, this.onTap, this.selected = false, super.key});

  /// The content.
  final Widget child;

  /// Makes the card tappable.
  final VoidCallback? onTap;

  /// Marks the open one in a list.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final Widget box = Container(
      padding: EdgeInsetsDirectional.all(context.space.base),
      decoration: BoxDecoration(
        color: context.colors.structure,
        borderRadius: context.space.surfaceRadius,
        border: Border.all(
          color: selected ? context.colors.ember : context.colors.hairline,
        ),
      ),
      child: child,
    );
    return onTap == null
        ? box
        : TactileFeedbackWell(onPressed: onTap, child: box);
  }
}

/// Loading, failed, or empty: one place for the states every tab shares.
class OfficeStatus extends StatelessWidget {
  /// Creates the status. At most one of the flags is meant to be set.
  const OfficeStatus({
    this.loading = false,
    this.failed = false,
    this.emptyText,
    this.onRetry,
    super.key,
  });

  /// A load is in flight.
  final bool loading;

  /// The server didn't answer (or refused).
  final bool failed;

  /// What to say when there is nothing to show.
  final String? emptyText;

  /// Tries again.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Padding(
        padding: EdgeInsetsDirectional.all(context.space.section),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            MawzoonText(
              failed
                  ? (ar
                      ? 'تعذّر تحميل البيانات. تأكد من الاتصال'
                      : "Couldn't load. Check the connection")
                  : emptyText ?? '',
              style: context.type.body,
              color: context.colors.inkSoft,
              textAlign: TextAlign.center,
            ),
            if (failed && onRetry != null) ...<Widget>[
              SizedBox(height: context.space.base),
              OfficeChip(
                label: ar ? 'حاول مجددًا' : 'Try again',
                active: false,
                onTap: onRetry!,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Wraps a figure so it reads left to right inside Arabic text.
Widget ltrText(BuildContext context, String text, TextStyle style,
        {Color? color}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: Text(text, style: style.copyWith(color: color)),
    );
