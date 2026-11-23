import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/config/legal_links.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/features/account/domain/analytics_consent.dart';
import 'package:mawzoon/features/account/presentation/account_scope.dart';
import 'package:mawzoon/features/account/presentation/privacy_notice.dart';
import 'package:mawzoon/features/offers/presentation/phone_verify_sheet.dart';
import 'package:mawzoon/features/premium_home/presentation/welcome_screen.dart';

import '../offers/offers_fakes.dart';
import 'account_test_helpers.dart';

void main() {
  testWidgets('the notice says what the data is for and opens the policy',
      (tester) async {
    final List<Uri> opened = <Uri>[];
    await phoneSurface(tester);
    await tester.pumpWidget(
      offersApp(
        wrap: (Widget app) => AccountScope(
          openUrl: (Uri url) async {
            opened.add(url);
            return true;
          },
          child: app,
        ),
        home: const Scaffold(body: PrivacyNotice()),
      ),
    );
    expect(find.textContaining('لطلبك ومكافآتك فقط'), findsOneWidget);
    await tester.tap(find.text('الخصوصية'));
    await tester.pump();
    expect(opened, <Uri>[LegalLinks.privacy(AppLanguage.arabic)]);
  });

  testWidgets('the phone-confirm step carries the notice', (tester) async {
    await phoneSurface(tester);
    await tester.pumpWidget(
      offersApp(
        home: Scaffold(
          body: PhoneVerifySheet(
            verifier: FakeVerifier(),
            reason: const LocalizedText(ar: 'سبب', en: 'reason'),
          ),
        ),
      ),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey<String>('privacy.notice')), findsOneWidget);
  });

  for (final bool withSwitch in <bool>[true, false]) {
    testWidgets(
        'first launch ${withSwitch ? 'discloses' : 'does not mention'} '
        'analytics when the switch ${withSwitch ? 'exists' : 'is absent (kiosk)'}',
        (tester) async {
      await phoneSurface(tester);
      await tester.pumpWidget(
        offersApp(
          wrap: (Widget app) => withSwitch
              ? AccountScope(
                  analytics: AnalyticsConsent(store: FakeConsentStore()),
                  child: app,
                )
              : app,
          home: WelcomeScreen(onChoose: (_) {}),
        ),
      );
      await settle(tester);
      expect(
        find.byKey(const ValueKey<String>('welcome.analytics')),
        withSwitch ? findsOneWidget : findsNothing,
      );
    });
  }
}
