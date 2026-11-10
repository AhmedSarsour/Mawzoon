import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/features/counter_desk/application/plan_sale_controller.dart';
import 'package:mawzoon/features/counter_desk/domain/plan_desk.dart';
import 'package:mawzoon/features/counter_desk/presentation/plan_sale_screen.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';

import '../offers/offers_fakes.dart';

final class _Desk implements PlanDesk {
  PlanSaleResult next = PlanSaleResult.sold;
  final List<({String phone, String plan, String key})> sales =
      <({String phone, String plan, String key})>[];

  @override
  Future<PlanSaleResult> sell({
    required String phone,
    required String planCode,
    required String idempotencyKey,
  }) async {
    sales.add((phone: phone, plan: planCode, key: idempotencyKey));
    return next;
  }
}

PlanSaleController _controller(_Desk desk, {List<OfferPlan>? plans}) {
  int n = 0;
  return PlanSaleController(
    desk: desk,
    loadPlans: () async => plans ?? seededPlans,
    newKey: () => 'key-${n++}',
  );
}

Future<PlanSaleController> _ready(_Desk desk) async {
  final PlanSaleController c = _controller(desk);
  await c.start();
  c.setPhone('050-123-4567');
  c.selectPlan('plates_12');
  return c;
}

void main() {
  group('PlanSaleController', () {
    test('needs a real mobile and a plan before it will ask', () async {
      final PlanSaleController c = _controller(_Desk());
      await c.start();
      expect(c.canAsk, isFalse);
      c.setPhone('12345');
      c.selectPlan('plates_12');
      expect(c.canAsk, isFalse);
      c.setPhone('0501234567');
      expect(c.canAsk, isTrue);
      expect(c.phone, '+972501234567');
    });

    test('asks first; only "yes" sells, with the normalised number', () async {
      final _Desk desk = _Desk();
      final PlanSaleController c = await _ready(desk);
      c.ask();
      expect(c.phase, PlanSalePhase.confirming);
      expect(desk.sales, isEmpty, reason: 'asking records nothing');

      await c.confirm();
      expect(desk.sales.single.phone, '+972501234567');
      expect(desk.sales.single.plan, 'plates_12');
      expect(c.result, PlanSaleResult.sold);
      expect(c.lastSold!.code, 'plates_12');
    });

    test('backing out sells nothing', () async {
      final _Desk desk = _Desk();
      final PlanSaleController c = await _ready(desk);
      c.ask();
      c.back();
      expect(c.phase, PlanSalePhase.editing);
      expect(desk.sales, isEmpty);
    });

    test('a lost answer retries with the SAME key, so it cannot sell twice',
        () async {
      final _Desk desk = _Desk()..next = PlanSaleResult.failed;
      final PlanSaleController c = await _ready(desk);
      c.ask();
      await c.confirm();
      expect(
        c.phase,
        PlanSalePhase.confirming,
        reason: 'still on the question',
      );

      desk.next = PlanSaleResult.sold;
      await c.confirm();
      expect(desk.sales, hasLength(2));
      expect(desk.sales[0].key, desk.sales[1].key);
    });

    test('changing the phone or the plan makes a NEW key', () async {
      // The server answers a repeated key with the FIRST sale, so reusing it
      // for another guest would report a sale that never happened.
      final _Desk desk = _Desk()..next = PlanSaleResult.failed;
      final PlanSaleController c = await _ready(desk);
      c.ask();
      await c.confirm();
      final String first = desk.sales.single.key;

      c.setPhone('0529999999');
      c.ask();
      await c.confirm();
      expect(desk.sales[1].key, isNot(first));

      c.selectPlan('plates_20');
      c.ask();
      await c.confirm();
      expect(desk.sales[2].key, isNot(desk.sales[1].key));
    });

    test('after a sale the next one is a fresh sale, even to the same guest',
        () async {
      final _Desk desk = _Desk();
      final PlanSaleController c = await _ready(desk);
      c.ask();
      await c.confirm();
      expect(c.phoneText, isEmpty);
      expect(c.selected, isNull);

      c.setPhone('0501234567');
      c.selectPlan('plates_12');
      c.ask();
      await c.confirm();
      expect(desk.sales[0].key, isNot(desk.sales[1].key));
    });

    test('refusals go back to editing with their reason', () async {
      final _Desk desk = _Desk()..next = PlanSaleResult.needsVerifiedPhone;
      final PlanSaleController c = await _ready(desk);
      c.ask();
      await c.confirm();
      expect(c.result, PlanSaleResult.needsVerifiedPhone);
      expect(c.phase, PlanSalePhase.editing);
    });

    test('plans that fail to load are reported, not an empty list', () async {
      final PlanSaleController c = PlanSaleController(
        desk: _Desk(),
        loadPlans: () async => null,
      );
      await c.start();
      expect(c.plansFailed, isTrue);
    });
  });

  group('PlanSaleScreen', () {
    Future<_Desk> open(WidgetTester tester) async {
      final _Desk desk = _Desk();
      final PlanSaleController c = _controller(desk);
      await tester.binding.setSurfaceSize(const Size(1024, 768));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        offersApp(home: PlanSaleScreen(controller: c), mode: ThemeMode.light),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return desk;
    }

    testWidgets('type the number, pick a plan, ask, confirm, see the result',
        (WidgetTester tester) async {
      final _Desk desk = await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey<String>('sale-phone')),
        '0501234567',
      );
      await tester.tap(find.text('12 طبقًا في الشهر'));
      await tester.pump();
      await tester.tap(find.text('تم الدفع'));
      await tester.pump();

      expect(find.textContaining('استلمت'), findsOneWidget);
      expect(find.textContaining('516 ₪'), findsWidgets);
      expect(desk.sales, isEmpty);

      await tester.tap(find.text('نعم'));
      await tester.pump();
      await tester.pump();
      expect(desk.sales, hasLength(1));
      expect(find.byKey(const ValueKey<String>('sale-result')), findsOneWidget);
      expect(find.textContaining('تم البيع'), findsOneWidget);
    });

    testWidgets('"paid" stays off until the number and plan are valid',
        (WidgetTester tester) async {
      await open(tester);
      await tester.tap(find.text('تم الدفع'));
      await tester.pump();
      expect(find.textContaining('استلمت'), findsNothing);
    });

    testWidgets('an unconfirmed phone tells the cashier what to ask the guest',
        (WidgetTester tester) async {
      final _Desk desk = await open(tester);
      desk.next = PlanSaleResult.needsVerifiedPhone;
      await tester.enterText(
        find.byKey(const ValueKey<String>('sale-phone')),
        '0501234567',
      );
      await tester.tap(find.text('12 طبقًا في الشهر'));
      await tester.pump();
      await tester.tap(find.text('تم الدفع'));
      await tester.pump();
      await tester.tap(find.text('نعم'));
      await tester.pump();
      await tester.pump();
      expect(
        find.textContaining('اطلب من الزبون أن يضغط «انضم»'),
        findsOneWidget,
      );
    });
  });
}
