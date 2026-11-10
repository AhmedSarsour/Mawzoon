import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/phone_verify_sheet.dart';
import 'package:mawzoon/ui_primitives/motion/motion.dart';

import 'offers_fakes.dart';

// Phone proof here runs against a FAKE verifier: no SMS provider is set up yet,
// so the real SMS round trip is untested.

void main() {
  late FakeVerifier verifier;
  String? proven;
  bool closed = false;

  Future<void> open(WidgetTester tester) async {
    verifier = FakeVerifier();
    proven = null;
    closed = false;
    await phoneSurface(tester);
    await tester.pumpWidget(
      offersApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  proven = await showPhoneVerifySheet(
                    context,
                    verifier: verifier,
                    reason: const LocalizedText(ar: 'لسبب ما', en: 'a reason'),
                  );
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.byKey(ValueKey<String>(key)), text);
    await tester.pump();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('the send button waits for a real Israeli mobile',
      (WidgetTester tester) async {
    await open(tester);
    await type(tester, 'number-field', '12345');
    expect(
      tester
          .widget<TactileFeedbackWell>(
            find.byWidgetPredicate(
              (Widget w) =>
                  w is TactileFeedbackWell && w.semanticLabel == 'أرسل الرمز',
            ),
          )
          .enabled,
      isFalse,
      reason: 'the button itself is off, not just ignoring taps',
    );
    await tapText(tester, 'أرسل الرمز');
    expect(verifier.requested, isEmpty);

    await type(tester, 'number-field', '050-123-4567');
    await tapText(tester, 'أرسل الرمز');
    expect(verifier.requested, <String>['+972501234567']);
  });

  testWidgets('number, then code, then it returns the proven number',
      (WidgetTester tester) async {
    await open(tester);
    await type(tester, 'number-field', '0501234567');
    await tapText(tester, 'أرسل الرمز');
    expect(find.byKey(const ValueKey<String>('code-field')), findsOneWidget);

    await type(tester, 'code-field', '123456');
    await tester.pump(const Duration(milliseconds: 500));
    expect(verifier.submitted, <String>['123456'], reason: 'auto-submits at 6');
    expect(proven, '+972501234567');
    expect(closed, isTrue);
  });

  testWidgets('a wrong code says so, clears the field and keeps the sheet',
      (WidgetTester tester) async {
    await open(tester);
    await type(tester, 'number-field', '0501234567');
    await tapText(tester, 'أرسل الرمز');
    verifier.result = PhoneCodeResult.wrongCode;
    await type(tester, 'code-field', '000000');
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('الرمز غير صحيح أو انتهت صلاحيته'), findsOneWidget);
    expect(closed, isFalse);
  });

  testWidgets('rate limits and bad numbers each get their own line',
      (WidgetTester tester) async {
    await open(tester);
    await type(tester, 'number-field', '0501234567');
    verifier.request = PhoneCodeRequest.rateLimited;
    await tapText(tester, 'أرسل الرمز');
    expect(find.text('محاولات كثيرة. جرّب بعد قليل'), findsOneWidget);

    verifier.request = PhoneCodeRequest.invalidNumber;
    await tapText(tester, 'أرسل الرمز');
    expect(find.textContaining('لم نستطع إرسال رمز'), findsOneWidget);
  });

  testWidgets('offline: says the guest can still order at full price',
      (WidgetTester tester) async {
    await open(tester);
    await type(tester, 'number-field', '0501234567');
    verifier.request = PhoneCodeRequest.failed;
    await tapText(tester, 'أرسل الرمز');
    expect(find.textContaining('بالسعر الكامل'), findsOneWidget);
  });

  testWidgets('"not now" always closes it with nothing proven',
      (WidgetTester tester) async {
    await open(tester);
    await tapText(tester, 'ليس الآن');
    expect(closed, isTrue);
    expect(proven, isNull);
  });
}
