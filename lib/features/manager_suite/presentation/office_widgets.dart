import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import 'manager_layout.dart';

/// A quiet outlined button: "load more", "try again", the pane's actions.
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
      padding: EdgeInsetsDirectional.all(context.space.comfortable),
      decoration: BoxDecoration(
        color: officeCardColor(context),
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

/// A card's heading, with a quiet word at its end.
class OfficeCardTitle extends StatelessWidget {
  /// Creates the heading.
  const OfficeCardTitle(this.title, {this.aside, super.key});

  /// What the card is.
  final String title;

  /// A count or a scope, at the end.
  final String? aside;

  @override
  Widget build(BuildContext context) {
    final String? end = aside;
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: context.space.base),
      child: Row(
        // Both may wrap; the aside stays pinned to the end.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Flexible(
            child: MawzoonText(title, style: context.type.sectionTitle),
          ),
          if (end != null)
            Flexible(
              child: MawzoonText(
                end,
                style: context.type.caption,
                color: context.colors.inkFaint,
              ),
            ),
        ],
      ),
    );
  }
}

/// One card of rows with hairlines between them: a list reads as one thing,
/// not as a stack of separate boxes.
class OfficeList extends StatelessWidget {
  /// Creates the list.
  const OfficeList({required this.rows, super.key});

  /// The rows, in order.
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: officeCardColor(context),
          borderRadius: context.space.surfaceRadius,
          border: Border.all(color: context.colors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < rows.length; i++) ...<Widget>[
              if (i > 0) Divider(height: 1, color: context.colors.hairline),
              rows[i],
            ],
          ],
        ),
      );
}

/// A small status or count pill.
class OfficeTag extends StatelessWidget {
  /// Creates the pill. Null [tone]: neutral.
  const OfficeTag(this.text, {this.tone, super.key});

  /// What it says.
  final String text;

  /// Its colour.
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final Color? c = tone;
    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: context.space.snug,
        vertical: context.space.micro,
      ),
      decoration: BoxDecoration(
        color: c == null ? context.colors.track : officeWash(c),
        borderRadius: context.space.pillRadius,
      ),
      child: MawzoonText(
        text,
        style: context.type.caption,
        color: c ?? context.colors.inkSoft,
        maxLines: 1,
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
