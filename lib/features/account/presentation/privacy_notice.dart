import 'package:flutter/material.dart';

import '../../../core/config/legal_links.dart';
import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import 'legal_link.dart';

/// Israel's privacy law (section 11) wants a notice where personal details are
/// asked for. One quiet line, with the policy one tap away. Whether a field is
/// required is already shown by the field itself.
class PrivacyNotice extends StatelessWidget {
  /// Creates the line.
  const PrivacyNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    return Wrap(
      key: const ValueKey<String>('privacy.notice'),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        MawzoonText(
          ar
              ? 'نستخدم هذه البيانات لطلبك ومكافآتك فقط. '
              : 'We use this only for your order and rewards. ',
          style: context.type.caption,
          color: context.colors.inkSoft,
        ),
        LegalLink(
          label: ar ? 'الخصوصية' : 'Privacy',
          url: LegalLinks.privacy(language),
        ),
      ],
    );
  }
}
