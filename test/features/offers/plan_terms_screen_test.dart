import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/features/counter_desk/application/plan_sale_controller.dart';
import 'package:mawzoon/features/counter_desk/domain/plan_desk.dart';
import 'package:mawzoon/features/counter_desk/presentation/plan_sale_screen.dart';
import 'package:mawzoon/features/offers/domain/plan_terms.dart';
import 'package:mawzoon/features/offers/presentation/my_plan_screen.dart';
import 'package:mawzoon/features/offers/presentation/plan_terms_screen.dart';
import 'package:mawzoon/features/offers/presentation/plans_screen.dart';

import 'offers_fakes.dart';

final class _Desk implements PlanDesk {
  @override
  Future<PlanSaleResult> sell({
    required String phone,
    required String planCode,
    required String idempotencyKey,
  }) async =>
      PlanSaleResult.sold;
}

Finder get _terms => find.byKey(const ValueKey<String>('terms.link'));

void main() {
  group('the terms screen', () {
    testWidgets('renders every section of PlanTerms, heading and text',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 6000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(offersApp(home: const PlanTermsScreen()));
      for (final TermsSection s in PlanTerms.sections) {
        expect(find.text(s.heading.ar), findsOneWidget);
        expect(find.text(s.body.ar), findsOneWidget);
      }
    });

    testWidgets('an unreviewed text says it is a draft',
        (WidgetTester tester) async {
      await tester.pumpWidget(offersApp(home: const PlanTermsScreen()));
      expect(find.byKey(const ValueKey<String>('terms.draft')), findsOneWidget);
    });

    testWidgets('no invented phone: the footer stays out while it is empty',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 6000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(offersApp(home: const PlanTermsScreen()));
      expect(find.textContaining('للتواصل'), findsNothing);
    });
  });

  group('where the terms are linked', () {
    testWidgets('under the join button, opening the screen',
        (WidgetTester tester) async {
      await phoneSurface(tester);
      final controller = controllerFor(FakeOffers(snap: snapshot()));
      await controller.load();
      await tester.pumpWidget(
        offersApp(
          controller: controller,
          home: const PlansScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(_terms, findsOneWidget);
      await tester.tap(_terms);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PlanTermsScreen), findsOneWidget);
    });

    testWidgets('on the cashier\'s sale screen', (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1180, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final PlanSaleController sale = PlanSaleController(
        desk: _Desk(),
        loadPlans: () async => seededPlans,
      );
      addTearDown(sale.dispose);
      await tester.pumpWidget(
        offersApp(home: PlanSaleScreen(controller: sale)),
      );
      await tester.pump();
      expect(_terms, findsOneWidget);
    });
  });

  group('plan sales closed', () {
    testWidgets('the plans are information: no join button, a plain line',
        (WidgetTester tester) async {
      await phoneSurface(tester);
      final controller = controllerFor(FakeOffers(snap: snapshot()));
      await controller.load();
      await tester.pumpWidget(
        offersApp(
          controller: controller,
          planSales: false,
          home: const PlansScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('اشترِ بـ'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('plans-closed')),
        findsOneWidget,
      );
    });

    testWidgets('My plan with nothing in it has no way into the plans',
        (WidgetTester tester) async {
      await phoneSurface(tester);
      final controller = controllerFor(FakeOffers(snap: snapshot()));
      await controller.load();
      await tester.pumpWidget(
        offersApp(
          controller: controller,
          planSales: false,
          home: const MyPlanScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('لا خطة لديك بعد'), findsOneWidget);
      expect(find.text('شاهد الخطط'), findsNothing);
    });

    testWidgets('with sales open the same screen offers the plans',
        (WidgetTester tester) async {
      await phoneSurface(tester);
      final controller = controllerFor(FakeOffers(snap: snapshot()));
      await controller.load();
      await tester.pumpWidget(
        offersApp(controller: controller, home: const MyPlanScreen()),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('شاهد الخطط'), findsOneWidget);
    });
  });
}
