import 'package:flutter/material.dart';

import '../motion/tactile_feedback_well.dart';
import '../text/mawzoon_text.dart';
import '../theme/mawzoon_colors.dart';
import '../theme/theme_context.dart';

/// Red is used only on destructive confirms, so the danger reads at a glance
/// (Von Restorff). The values are the approved mockup's; the app palette has no
/// red on purpose.
Color dangerRed(MawzoonColors colors) => colors.brightness == Brightness.dark
    ? const Color(0xFFF2B8B5)
    : const Color(0xFFB3261E);

/// A titled box on a confirm sheet: what is lost, what is kept.
class ConfirmBox extends StatelessWidget {
  /// Creates the box. [bullets] false renders [lines] as plain sentences.
  const ConfirmBox({
    required this.heading,
    required this.lines,
    this.bullets = true,
    super.key,
  });

  /// The small grey title.
  final String heading;

  /// The rows.
  final List<String> lines;

  /// Whether each row gets a bullet.
  final bool bullets;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.base,
          vertical: context.space.snug,
        ),
        decoration: BoxDecoration(
          color: context.colors.structureElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.colors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            MawzoonText(
              heading,
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
            SizedBox(height: context.space.tight),
            for (final String line in lines)
              MawzoonText(bullets ? '•  $line' : line, style: context.type.body),
          ],
        ),
      );
}

/// A full-width pill on a confirm sheet: filled ([background]) or outlined.
class ConfirmButton extends StatelessWidget {
  /// Creates the button. A null [onPressed] or `enabled: false` dims it.
  const ConfirmButton({
    required this.label,
    required this.foreground,
    required this.enabled,
    required this.onPressed,
    this.background,
    this.outlined = false,
    super.key,
  });

  /// What it says.
  final String label;

  /// The label colour.
  final Color foreground;

  /// The fill; ignored when [outlined].
  final Color? background;

  /// A hairline outline instead of a fill.
  final bool outlined;

  /// Whether a tap does anything.
  final bool enabled;

  /// Called on tap.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: enabled ? onPressed : null,
        enabled: enabled,
        semanticLabel: label,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(minHeight: context.space.thumbTarget),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: outlined ? null : background,
              borderRadius: context.space.pillRadius,
              border: outlined ? Border.all(color: context.colors.hairline) : null,
            ),
            child: MawzoonText(
              label,
              style: context.type.buttonLabel,
              color: foreground,
            ),
          ),
        ),
      );
}
