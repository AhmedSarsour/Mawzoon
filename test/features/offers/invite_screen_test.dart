import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/offers/domain/offer_copy.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/invite_screen.dart';
import 'package:mawzoon/core/localization/localized_text.dart';

import 'offers_fakes.dart';

const ReferralOpen _referral = ReferralOpen(
  code: 'MZ-4K7Q2X',
  friend: Money(1500),
  reward: Money(1500),
  rewardsEarned: 0,
);

void main() {
  testWidgets('the card shows the code and what both sides get',
      (WidgetTester tester) async {
    await phoneSurface(tester);
    await tester.pumpWidget(
      offersApp(home: const InviteScreen(referral: _referral)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('MZ-4K7Q2X'), findsOneWidget);
    expect(find.textContaining('لك'), findsWidgets);
    expect(find.textContaining('لصديقك'), findsWidgets);
    expect(find.text('شارك الرمز'), findsOneWidget);
    expect(find.text('انسخ الرمز'), findsOneWidget);
  });

  testWidgets('share sends the code in a message, nothing else invented',
      (WidgetTester tester) async {
    await phoneSurface(tester);
    final List<String> sent = <String>[];
    await tester.pumpWidget(
      offersApp(
        home: InviteScreen(
          referral: _referral,
          share: (String text, Rect? origin) async => sent.add(text),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('شارك الرمز'));
    await tester.pump();
    expect(sent, hasLength(1));
    expect(sent.single, contains('MZ-4K7Q2X'));
    expect(sent.single, isNot(contains('http')), reason: 'no made-up link');
    expect(sent.single, isNot(matches(RegExp('[٠-٩]'))));
  });

  testWidgets('copy puts the bare code on the clipboard and says so',
      (WidgetTester tester) async {
    await phoneSurface(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      offersApp(home: const InviteScreen(referral: _referral)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('انسخ الرمز'));
    await tester.pump();
    expect(copied, 'MZ-4K7Q2X');
    expect(find.text('تم النسخ'), findsOneWidget);
  });

  testWidgets('a waiting reward shows with its days left; none, no section',
      (WidgetTester tester) async {
    await phoneSurface(tester);
    final controller = controllerFor(
      FakeOffers(
        snap: snapshot(
          rewards: <OfferReward>[
            OfferReward(
              code: 'RW-1',
              value: const Money(1500),
              endsAt: serverNow.add(const Duration(days: 52)),
            ),
          ],
        ),
      ),
    );
    await controller.load();
    await tester.pumpWidget(
      offersApp(
        controller: controller,
        home: const InviteScreen(referral: _referral),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('مكافآتك'), findsOneWidget);
    expect(find.textContaining('تنتهي بعد 52 يومًا'), findsOneWidget);

    final empty = controllerFor(FakeOffers(snap: snapshot()));
    await empty.load();
    await tester.pumpWidget(
      offersApp(
        controller: empty,
        home: const InviteScreen(referral: _referral),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('مكافآتك'), findsNothing);
  });

  test('the message reads in both languages, digits 0-9', () {
    expect(
      inviteMessage(_referral, AppLanguage.english),
      contains('MZ-4K7Q2X'),
    );
    expect(
      inviteMessage(_referral, AppLanguage.arabic),
      contains(shekels(_referral.friend, AppLanguage.arabic)),
    );
  });
}
