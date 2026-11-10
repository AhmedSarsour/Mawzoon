import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/features/offers/domain/offer_copy.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/my_plan_screen.dart';
import 'package:mawzoon/features/offers/presentation/plans_screen.dart';
import 'package:mawzoon/ui_primitives/text/mawzoon_text.dart';

import 'offers_fakes.dart';

/// Every string on screen, joined: what a guest could read.
String _screenText(WidgetTester tester) => <String>[
      for (final Text t in tester.widgetList<Text>(find.byType(Text)))
        t.data ?? t.textSpan?.toPlainText() ?? '',
    ].join(' | ');

/// The string of the text widget keyed [key].
String _keyed(WidgetTester tester, String key) {
  final Widget w = tester.widget(find.byKey(ValueKey<String>(key)));
  return switch (w) {
    Text(:final String? data) => data ?? '',
    MawzoonText(:final String data) => data,
    _ => throw StateError('not a text widget: $w'),
  };
}

/// Taps a plan chip, scrolling the chip row to it first.
Future<void> _chip(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text(name));
  await tester.pump();
  await tester.tap(find.text(name));
  await tester.pump(const Duration(milliseconds: 400));
}

final RegExp _easternDigits = RegExp('[٠-٩۰-۹]');

/// Wording that would promise a renewal, a charge, or a way to cancel one.
const List<String> _forbidden = <String>[
  'يتجدد كل شهر',
  'التجديد القادم',
  'إلغاء الاشتراك',
  'حتى تلغي',
  'جدّد',
];

OfferMembership _member({
  DateTime? pausedUntil,
  bool pauseUsed = false,
}) =>
    OfferMembership(
      planCode: 'plates_12',
      periodEnd: DateTime.utc(2026, 12, 1, 12),
      pausedUntil: pausedUntil,
      pauseUsed: pauseUsed,
    );

void main() {
  late FakeOffers offers;
  late OffersController controller;
  late FakeVerifier verifier;

  Future<void> openPlans(
    WidgetTester tester, {
    OffersSnapshot? snap,
    String? Function()? verifiedPhone,
    bool reducedMotion = false,
  }) async {
    offers = FakeOffers(snap: snap ?? snapshot());
    controller = controllerFor(offers);
    verifier = FakeVerifier();
    await controller.load();
    await phoneSurface(tester);
    await tester.pumpWidget(
      offersApp(
        controller: controller,
        verifier: verifier,
        verifiedPhone: verifiedPhone,
        reducedMotion: reducedMotion,
        home: const PlansScreen(poll: Duration(seconds: 1)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('plans screen (join)', () {
    testWidgets('opens on the house plan with the per-plate price big',
        (WidgetTester tester) async {
      await openPlans(tester);
      expect(
        _keyed(tester, 'plan-price'),
        '43 ₪',
      );
      expect(find.text('انضم بـ ${ltr('43 ₪')} للطبق'), findsOneWidget);
      expect(find.text('12 طبقًا'), findsOneWidget);
      expect(find.text('الأنسب'), findsOneWidget);
      expect(find.text('الأوفر'), findsOneWidget);
    });

    testWidgets('picking another plan changes the price, perks and button',
        (WidgetTester tester) async {
      await openPlans(tester);
      await _chip(tester, '20 طبقًا');
      expect(
        _keyed(tester, 'plan-price'),
        '39 ₪',
      );
      expect(find.textContaining('72 ساعة'), findsOneWidget);
    });

    testWidgets('never promises a renewal, a charge, or a cancel button',
        (WidgetTester tester) async {
      await openPlans(tester);
      for (final String chip in <String>[
        '12 طبقًا',
        '20 طبقًا',
        'بطاقة موزون',
        'غداء الأسبوع',
      ]) {
        await _chip(tester, chip);
        final String text = _screenText(tester);
        expect(text, contains('لا يتجدد تلقائيًا'), reason: chip);
        for (final String word in _forbidden) {
          expect(text, isNot(contains(word)), reason: '$chip: $word');
        }
        expect(text, isNot(matches(_easternDigits)), reason: chip);
      }
    });

    testWidgets('joining proves the phone, then ends at "show this number"',
        (WidgetTester tester) async {
      await openPlans(tester, snap: snapshot(phoneVerified: false));
      await tester.tap(find.textContaining('انضم بـ'));
      // The sheet slides in over two frames; give it time to land.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      await tester.enterText(
        find.byKey(const ValueKey<String>('number-field')),
        '0501234567',
      );
      await tester.pump();
      await tester.tap(find.text('أرسل الرمز'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
        find.byKey(const ValueKey<String>('code-field')),
        '123456',
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('اعرض هذا الرقم عند الصندوق'), findsOneWidget);
      expect(
        _keyed(tester, 'counter-number'),
        '050-123-4567',
      );
      expect(find.textContaining('516 ₪'), findsWidgets);
      final String text = _screenText(tester);
      for (final String word in _forbidden) {
        expect(text, isNot(contains(word)), reason: word);
      }
    });

    testWidgets('an already-proven phone skips the sheet',
        (WidgetTester tester) async {
      await openPlans(
        tester,
        verifiedPhone: () => '972501234567',
      );
      await tester.tap(find.textContaining('انضم بـ'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('أرسل الرمز'), findsNothing);
      expect(find.text('اعرض هذا الرقم عند الصندوق'), findsOneWidget);
      expect(
        _keyed(tester, 'counter-number'),
        '050-123-4567',
        reason: 'Supabase stores it as 9725…; the cashier needs 05…',
      );
    });

    testWidgets('closing the phone sheet leaves the guest on the plans',
        (WidgetTester tester) async {
      await openPlans(tester, snap: snapshot(phoneVerified: false));
      await tester.tap(find.textContaining('انضم بـ'));
      // The sheet slides in over two frames; give it time to land.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('ليس الآن'), findsOneWidget);
      await tester.tap(find.text('ليس الآن'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('ليس الآن'), findsNothing, reason: 'the sheet closed');
      expect(find.byKey(const ValueKey<String>('plan-legal')), findsOneWidget);
      expect(find.text('اعرض هذا الرقم عند الصندوق'), findsNothing);
    });

    testWidgets('the welcome appears when the cashier has sold the plan',
        (WidgetTester tester) async {
      await openPlans(tester, verifiedPhone: () => '972501234567');
      await tester.tap(find.textContaining('انضم بـ'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('أهلًا بك في موزون'), findsNothing);

      // The cashier records the sale; the next poll sees it.
      offers.snap = snapshot(credits: 12, membership: _member());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('أهلًا بك في موزون'), findsOneWidget);
      expect(find.text('12 طبقًا جاهز لك'), findsOneWidget);
    });

    testWidgets('polling stops once the plan landed',
        (WidgetTester tester) async {
      await openPlans(tester, verifiedPhone: () => '972501234567');
      await tester.tap(find.textContaining('انضم بـ'));
      await tester.pump(const Duration(milliseconds: 400));
      offers.snap = snapshot(credits: 12, membership: _member());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 600));
      final int loads = offers.loads;
      await tester.pump(const Duration(seconds: 5));
      expect(offers.loads, loads);
    });

    testWidgets('reduce-motion: nothing keeps animating, tokens are all there',
        (WidgetTester tester) async {
      await openPlans(
        tester,
        verifiedPhone: () => '972501234567',
        reducedMotion: true,
      );
      // pumpAndSettle only returns when no animation is left running.
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('انضم بـ'));
      await tester.pumpAndSettle();
      offers.snap = snapshot(credits: 12, membership: _member());
      await tester.pump(const Duration(seconds: 1));
      // One frame after the welcome appears, not settled: with motion on, the
      // tokens would still be invisible here.
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.text('أهلًا بك في موزون'), findsOneWidget);
      final Iterable<Opacity> fades = tester.widgetList<Opacity>(
        find.byType(Opacity),
      );
      expect(
        fades.where((Opacity o) => o.opacity < 1),
        isEmpty,
        reason: 'every token is lit at once; none is mid-pop',
      );
    });

    testWidgets('with motion on, the screen does keep moving',
        (WidgetTester tester) async {
      await openPlans(tester);
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('a pack counts as sold when its plates arrive',
        (WidgetTester tester) async {
      await openPlans(tester, verifiedPhone: () => '972501234567');
      await _chip(tester, 'غداء الأسبوع');
      await tester.tap(find.textContaining('اشترِ بـ'));
      await tester.pump(const Duration(milliseconds: 400));
      offers.snap = snapshot(credits: 5);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('5 أطباق جاهز لك'), findsOneWidget);
    });

    testWidgets('offers unreachable: a plain message, no plans',
        (WidgetTester tester) async {
      offers = FakeOffers();
      controller = controllerFor(offers);
      await controller.load();
      await phoneSurface(tester);
      await tester.pumpWidget(
        offersApp(controller: controller, home: const PlansScreen()),
      );
      await tester.pump();
      expect(find.text('العروض غير متاحة الآن'), findsOneWidget);
    });
  });

  group('my plan', () {
    Future<void> openMine(
      WidgetTester tester,
      OffersSnapshot snap,
    ) async {
      offers = FakeOffers(snap: snap);
      controller = controllerFor(offers);
      await controller.load();
      await phoneSurface(tester);
      await tester.pumpWidget(
        offersApp(controller: controller, home: const MyPlanScreen()),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('shows plates left, savings and the end date, no renewal',
        (WidgetTester tester) async {
      await openMine(
        tester,
        snapshot(
          credits: 9,
          saved: const Money(21600),
          membership: _member(),
        ),
      );
      expect(
        _keyed(tester, 'plates-left'),
        'بقي 9 أطباق من 12',
      );
      expect(
        _keyed(tester, 'saved-figure'),
        '216 ₪',
      );
      final String text = _screenText(tester);
      expect(text, contains('ينتهي 1 ديسمبر'));
      expect(text, contains('لا يتجدد تلقائيًا'));
      for (final String word in _forbidden) {
        expect(text, isNot(contains(word)), reason: word);
      }
      expect(text, isNot(matches(_easternDigits)));
    });

    testWidgets('pausing asks first, then pauses', (WidgetTester tester) async {
      await openMine(
        tester,
        snapshot(credits: 9, membership: _member()),
      );
      await tester.tap(find.text('إيقاف مؤقت حتى 30 يومًا'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('إيقاف الخطة مؤقتًا؟'), findsOneWidget);
      expect(offers.calls, isEmpty, reason: 'asked, not done');

      await tester.tap(find.text('أوقف الآن'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(offers.calls, <String>['pause']);
    });

    testWidgets('backing out of the question pauses nothing',
        (WidgetTester tester) async {
      await openMine(tester, snapshot(credits: 9, membership: _member()));
      await tester.tap(find.text('إيقاف مؤقت حتى 30 يومًا'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('رجوع'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(offers.calls, isEmpty);
    });

    testWidgets('a refused pause says so plainly', (WidgetTester tester) async {
      await openMine(tester, snapshot(credits: 9, membership: _member()));
      offers.pauseOk = false;
      await tester.tap(find.text('إيقاف مؤقت حتى 30 يومًا'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('أوقف الآن'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('لم يتم ذلك'), findsOneWidget);
    });

    testWidgets('paused: says until when, offers resume, not pause',
        (WidgetTester tester) async {
      await openMine(
        tester,
        snapshot(
          membership: _member(
            pausedUntil: serverNow.add(const Duration(days: 20)),
            pauseUsed: true,
          ),
        ),
      );
      final String text = _screenText(tester);
      expect(text, contains('الخطة متوقفة مؤقتًا حتى 21 نوفمبر'));
      expect(find.text('استأنف الخطة الآن'), findsOneWidget);
      expect(find.text('إيقاف مؤقت حتى 30 يومًا'), findsNothing);

      await tester.tap(find.text('استأنف الخطة الآن'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(offers.calls, <String>['resume']);
    });

    testWidgets('the one pause already used: no pause button',
        (WidgetTester tester) async {
      await openMine(
        tester,
        snapshot(credits: 9, membership: _member(pauseUsed: true)),
      );
      expect(find.text('إيقاف مؤقت حتى 30 يومًا'), findsNothing);
    });

    testWidgets('no plan yet: a way to the plans, nothing else',
        (WidgetTester tester) async {
      await openMine(tester, snapshot());
      expect(find.text('لا خطة لديك بعد'), findsOneWidget);
      expect(find.text('شاهد الخطط'), findsOneWidget);
    });

    testWidgets('the card shows its percentage, not a plate count',
        (WidgetTester tester) async {
      await openMine(
        tester,
        snapshot(
          memberBasisPoints: 1000,
          membership: OfferMembership(
            planCode: 'card',
            periodEnd: DateTime.utc(2026, 12, 1, 12),
            pausedUntil: null,
            pauseUsed: false,
          ),
        ),
      );
      expect(find.byKey(const ValueKey<String>('plates-left')), findsNothing);
      expect(find.textContaining('10%'), findsOneWidget);
    });
  });
}
