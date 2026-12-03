import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/measure/quantity.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/domain/offer_copy.dart';

/// [quantity] as drawn on screen. In Arabic the figure is wrapped left-to-right
/// so a minus stays on its left inside the right-to-left line (bidi isolation).
String stockAmountText(Quantity quantity, AppLanguage language) {
  final String text = quantity.format(language);
  if (language != AppLanguage.arabic) return text;
  final int gap = text.indexOf(' ');
  return '${ltr(text.substring(0, gap))}${text.substring(gap)}';
}

/// A stock amount in the page's reading order: number first, then unit.
/// Don't wrap it in a forced direction.
class QuantityText extends StatelessWidget {
  /// Creates the label.
  const QuantityText(this.quantity, {required this.style, super.key});

  /// The amount.
  final Quantity quantity;

  /// How it is drawn.
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Text(
        stockAmountText(quantity, context.appLanguage),
        semanticsLabel: quantity.format(context.appLanguage),
        style: style,
      );
}
