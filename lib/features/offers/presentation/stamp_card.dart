import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import 'offer_widgets.dart';

/// The stamp grid: [target] circles, [stamps] filled, filling from the start
/// side (right in Arabic). [pending] more are shown as the stamp about to
/// land, the first one popping in once (still under reduce-motion). [ghost]
/// greys the whole card: the signed-out preview, where [stamps] is the gift.
class StampGrid extends StatelessWidget {
  /// Creates the grid.
  const StampGrid({
    required this.stamps,
    required this.target,
    this.pending = 0,
    this.ghost = false,
    super.key,
  });

  /// Stamps earned.
  final int stamps;

  /// Stamps that make a free plate.
  final int target;

  /// Stamps this order will add once collected.
  final int pending;

  /// The signed-out preview.
  final bool ghost;

  /// Circles per row. A card of 8 or fewer is one row.
  static const int perRow = 8;

  /// Gap between circles.
  static const double gap = 6;

  /// Largest a circle gets, so a short card doesn't make giant dots.
  static const double maxDot = 36;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final int total = target < 1 ? 1 : target;
    final int columns = total < perRow ? total : perRow;
    return Semantics(
      label: ar ? '$stamps من $total أختام' : '$stamps of $total stamps',
      excludeSemantics: true,
      child: Opacity(
        opacity: ghost ? 0.6 : 1,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final double fit = (box.maxWidth - gap * (columns - 1)) / columns;
            final double dot = fit < maxDot ? fit : maxDot;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: <Widget>[
                for (int i = 0; i < total; i++)
                  _Dot(
                    size: dot,
                    index: i,
                    state: i < stamps
                        ? (ghost ? _DotState.gift : _DotState.filled)
                        : i < stamps + pending
                            ? (i == stamps
                                ? _DotState.landing
                                : _DotState.arriving)
                            : _DotState.empty,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

enum _DotState { empty, filled, gift, landing, arriving }

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.index, required this.state});

  final double size;
  final int index;
  final _DotState state;

  @override
  Widget build(BuildContext context) {
    final bool filled = state == _DotState.filled ||
        state == _DotState.landing ||
        state == _DotState.arriving;
    final Color gold = context.colors.carb;
    final Widget dot = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? context.colors.ember : null,
        border: filled
            ? null
            : Border.all(
                color: state == _DotState.gift ? gold : context.colors.hairline,
                width: 1.5,
              ),
        boxShadow: state == _DotState.landing
            ? <BoxShadow>[
                BoxShadow(
                  color: context.colors.ember.withValues(alpha: 0.3),
                  spreadRadius: 4,
                ),
              ]
            : null,
      ),
      child: filled
          ? Icon(Icons.check_rounded,
              size: size * 0.55, color: context.colors.onEmber)
          : MawzoonText(
              // Digits are always 0-9.
              '${index + 1}',
              style: context.type.caption,
              color: state == _DotState.gift ? gold : context.colors.inkFaint,
            ),
    );
    if (state != _DotState.landing || reduceMotion(context)) return dot;
    return TweenAnimationBuilder<double>(
      key: const ValueKey<String>('stamp.landing'),
      tween: Tween<double>(begin: 0.3, end: 1),
      duration: OfferMotion.stampPop,
      curve: Curves.elasticOut,
      builder: (BuildContext context, double scale, Widget? child) =>
          Transform.scale(scale: scale, child: child),
      child: dot,
    );
  }
}
