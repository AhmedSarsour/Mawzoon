import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import 'account_scope.dart';

/// Opens [url]. If nothing can (no browser, no network plugin), shows the plain
/// address in a toast so the guest can copy it by hand.
Future<void> openLegalUrl(BuildContext context, Uri url) async {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  final AppLanguage language = context.appLanguage;
  final TextStyle style = context.type.capsuleLabel;
  final Color color = context.colors.ink;
  final bool opened = await AccountScope.open(context, url);
  if (opened || messenger == null) return;
  messenger.showSnackBar(
    SnackBar(
      content: Directionality(
        textDirection: TextDirection.ltr,
        child: Text(
          language == AppLanguage.arabic
              ? 'تعذّر فتح الرابط: $url'
              : "Couldn't open the link: $url",
          style: style.copyWith(color: color),
        ),
      ),
    ),
  );
}

/// A small underlined word that opens a legal page. At least 48dp tall to tap.
class LegalLink extends StatelessWidget {
  /// Creates the link.
  const LegalLink({
    required this.label,
    required this.url,
    super.key,
  });

  /// What it says.
  final String label;

  /// Where it goes.
  final Uri url;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: () => openLegalUrl(context, url),
        semanticLabel: label,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          child: Center(
            widthFactor: 1,
            child: MawzoonText(
              label,
              style: context.type.caption
                  .copyWith(decoration: TextDecoration.underline),
              color: context.colors.inkSoft,
            ),
          ),
        ),
      );
}
