import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/office_help.dart';
import 'manager_layout.dart';
import 'office_help_ui.dart';

/// A back-office page's top line: title, "?", then the page's controls, which
/// drop to a second line when they don't fit. Put at most one filled (ember)
/// button in [trailing], so the one action needs no comparing (Von Restorff).
class OfficePageHeader extends StatelessWidget {
  /// Creates the header.
  const OfficePageHeader({
    required this.title,
    this.subtitle,
    this.help,
    this.trailing = const <Widget>[],
    super.key,
  });

  /// The page's name.
  final String title;

  /// One quiet line under the title.
  final String? subtitle;

  /// Which help the "?" opens. Null: no "?".
  final OfficeHelpPage? help;

  /// Switches and buttons, in reading order.
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final OfficeHelpPage? page = help;
    final String? under = subtitle;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        context.space.snug,
        context.space.comfortable,
        context.space.base,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: context.space.comfortable,
          runSpacing: context.space.snug,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: MawzoonText(
                          title,
                          style: context.type.display,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (under != null)
                        MawzoonText(
                          under,
                          style: context.type.caption,
                          color: context.colors.inkSoft,
                        ),
                    ],
                  ),
                ),
                // Keyed by page: switching page gets a fresh pulse and closes
                // an open sheet.
                if (page != null)
                  OfficeHelpButton(
                    key: ValueKey<OfficeHelpPage>(page),
                    page: page,
                  ),
              ],
            ),
            if (trailing.isNotEmpty)
              Wrap(
                spacing: context.space.snug,
                runSpacing: context.space.snug,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: trailing,
              ),
          ],
        ),
      ),
    );
  }
}

/// A page's one filled button, sized to its words.
class OfficePrimaryButton extends StatelessWidget {
  /// Creates the button.
  const OfficePrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    super.key,
  });

  /// The words on it.
  final String label;

  /// Its glyph.
  final IconData? icon;

  /// Called on tap.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final IconData? glyph = icon;
    return TactileFeedbackWell(
      onPressed: onPressed,
      semanticLabel: label,
      child: Container(
        constraints:
            const BoxConstraints(minHeight: ManagerMetrics.touchTarget),
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.comfortable,
        ),
        decoration: BoxDecoration(
          color: context.colors.ember,
          borderRadius: context.space.controlRadius,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (glyph != null) ...<Widget>[
              Icon(glyph, size: 18, color: context.colors.onEmber),
              SizedBox(width: context.space.snug),
            ],
            Flexible(
              child: MawzoonText(
                label,
                style: context.type.buttonLabel,
                color: context.colors.onEmber,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One entry of an [OfficeMenuButton].
final class OfficeMenuAction {
  /// Creates an entry.
  const OfficeMenuAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.key,
  });

  /// What it says.
  final String label;

  /// Its glyph.
  final IconData icon;

  /// Called when picked.
  final VoidCallback onTap;

  /// Finds it in tests.
  final Key? key;
}

/// "⋯": where a page's rare actions wait, out of the way of the common one.
class OfficeMenuButton extends StatelessWidget {
  /// Creates the button.
  const OfficeMenuButton({required this.actions, super.key});

  /// The entries, in order.
  final List<OfficeMenuAction> actions;

  @override
  Widget build(BuildContext context) => PopupMenuButton<OfficeMenuAction>(
        tooltip: context.appLanguage == AppLanguage.arabic ? 'المزيد' : 'More',
        color: officeCardColor(context),
        position: PopupMenuPosition.under,
        onSelected: (OfficeMenuAction a) => a.onTap(),
        itemBuilder: (BuildContext context) =>
            <PopupMenuEntry<OfficeMenuAction>>[
          for (final OfficeMenuAction a in actions)
            PopupMenuItem<OfficeMenuAction>(
              key: a.key,
              value: a,
              child: Row(
                children: <Widget>[
                  Icon(a.icon, size: 18, color: context.colors.inkSoft),
                  SizedBox(width: context.space.base),
                  Flexible(
                    child: MawzoonText(a.label, style: context.type.body),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          width: ManagerMetrics.touchTarget,
          height: ManagerMetrics.touchTarget,
          decoration: BoxDecoration(
            color: officeCardColor(context),
            borderRadius: context.space.controlRadius,
            border: Border.all(color: context.colors.hairline),
          ),
          child: Icon(Icons.more_horiz, color: context.colors.inkSoft),
        ),
      );
}
