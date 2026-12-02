import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/measure/quantity.dart';
import 'package:mawzoon/features/manager_suite/application/manager_suite_controller.dart';
import 'package:mawzoon/features/manager_suite/domain/inventory_ledger.dart';
import 'package:mawzoon/features/manager_suite/domain/office.dart';
import 'package:mawzoon/features/manager_suite/domain/offers_admin.dart';
import 'package:mawzoon/features/manager_suite/domain/raw_ingredient.dart';
import 'package:mawzoon/features/manager_suite/presentation/inventory_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/manager_shell.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_orders_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_today_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/offers_admin_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/recipe_calibrator_screen.dart';

import '../offers/offers_fakes.dart';

/// Answers "manager?" when told to; every list is empty.
final class _Admin implements OffersAdmin {
  _Admin(this.answer);

  final Future<bool> Function() answer;

  @override
  Future<bool> isManager() => answer();

  /// How many times the Plans list was fetched (reset by each pump).
  static int plansLoads = 0;

  @override
  Future<List<AdminPlan>?> plans() async {
    plansLoads++;
    return const <AdminPlan>[];
  }

  @override
  Future<AdminResult> savePlan(AdminPlan plan) async => AdminResult.ok;
  @override
  Future<List<AdminCoupon>?> coupons() async => const <AdminCoupon>[];
  @override
  Future<AdminResult> saveCoupon(AdminCoupon coupon) async => AdminResult.ok;
  @override
  Future<List<AdminDrop>?> drops() async => const <AdminDrop>[];
  @override
  Future<AdminResult> setDrop(String itemId, DateTime? publicFrom) async =>
      AdminResult.ok;
  @override
  Future<List<AdminSale>?> sales() async => const <AdminSale>[];
  @override
  Future<RefundOutcome> refund(String saleId) async =>
      const RefundOutcome(AdminResult.failed);
}

/// An office that never answers (every page shows its failed state).
final class _Office implements OfficeGateway, OfferSettingsAdmin {
  @override
  Future<OfficeSummary?> summary(DateTime from, DateTime to) async => null;
  @override
  Future<OfficeFunnel?> funnel(DateTime from, DateTime to) async => null;
  @override
  Future<OrdersPage?> orders({
    required DateTime from,
    required DateTime to,
    OrderFilter filter = OrderFilter.all,
    String? search,
    int? before,
    int limit = 30,
  }) async =>
      null;
  @override
  Future<OfficeOrderDetail?> order(String id) async => null;
  @override
  Future<List<OfficeCustomer>?> customers(
    CustomerSort sort, {
    int offset = 0,
    int limit = 50,
  }) async =>
      null;
  @override
  Future<ActivityPage?> activity({
    String? area,
    int? before,
    int limit = 50,
  }) async =>
      null;
  @override
  Future<OfferSettings?> settings() async => null;
  @override
  Future<AdminResult> saveSettings(Map<String, Object?> changes) async =>
      AdminResult.failed;
}

void main() {
  const Size wide = Size(1200, 900);
  const Size narrow = Size(420, 900);

  Future<ManagerSuiteController> pump(
    WidgetTester tester, {
    required Future<bool> Function() manager,
    Size size = wide,
    bool settings = true,
    bool office = true,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ManagerSuiteController suite = ManagerSuiteController(
      ledger: InventoryLedger.stockedFor(60),
    );
    addTearDown(suite.dispose);
    _Admin.plansLoads = 0;
    final _Office o = _Office();
    await tester.pumpWidget(
      offersApp(
        mode: ThemeMode.light,
        home: ManagerShell(
          controller: suite,
          offers: _Admin(manager),
          office: office ? o : null,
          offerSettings: settings ? o : null,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return suite;
  }

  Future<bool> yes() async => true;
  Future<bool> no() async => false;

  group('wide: the rail', () {
    testWidgets('a manager sees three named groups and Activity',
        (WidgetTester tester) async {
      await pump(tester, manager: yes);
      for (final String label in <String>[
        'المتجر',
        'المطبخ',
        'النمو',
        'اليوم',
        'الطلبات',
        'الزبائن',
        'المخزون',
        'المقادير',
        'العروض',
        'السجل',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.byType(OfficeTodayScreen), findsOneWidget);
      // Offers' parts stay folded until Offers is open.
      expect(find.text('الخطط'), findsNothing);
    });

    testWidgets('Offers unfolds its five parts; a part drives the screen',
        (WidgetTester tester) async {
      await pump(tester, manager: yes);
      await tester.tap(find.text('العروض'));
      await tester.pumpAndSettle();
      for (final String label in <String>[
        'الكوبونات',
        'الخطط',
        'أطباق جديدة',
        'المبيعات والاسترداد',
        'قيم العروض',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      await tester.tap(find.text('الخطط').first);
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is OffersAdminScreen && w.section == OffersSection.plans,
        ),
        findsOneWidget,
      );
      // The screen really switched, not just its argument.
      expect(_Admin.plansLoads, 1);
    });

    testWidgets('no settings editor: four parts, no Deal values',
        (WidgetTester tester) async {
      await pump(tester, manager: yes, settings: false);
      await tester.tap(find.text('العروض'));
      await tester.pumpAndSettle();
      expect(find.text('قيم العروض'), findsNothing);
      expect(find.text('المبيعات والاسترداد'), findsWidgets);
    });

    testWidgets('a non-manager sees the kitchen only, with no group names',
        (WidgetTester tester) async {
      await pump(tester, manager: no);
      expect(find.byType(OfficeTodayScreen), findsNothing);
      expect(find.text('اليوم'), findsNothing);
      expect(find.text('العروض'), findsNothing);
      expect(find.text('المطبخ'), findsNothing);
      expect(find.text('المقادير'), findsOneWidget);
    });

    testWidgets(
        'while the server is still deciding, nothing manager-only '
        'shows; a late "yes" does not move a page already picked',
        (WidgetTester tester) async {
      final Completer<bool> answer = Completer<bool>();
      await pump(tester, manager: () => answer.future);
      expect(find.byType(OfficeTodayScreen), findsNothing);
      expect(find.text('العروض'), findsNothing);
      expect(find.byType(InventoryScreen), findsOneWidget);

      await tester.tap(find.text('المقادير'));
      await tester.pumpAndSettle();
      answer.complete(true);
      await tester.pumpAndSettle();

      expect(find.byType(RecipeCalibratorScreen), findsOneWidget);
      expect(find.text('العروض'), findsOneWidget);
    });

    testWidgets('a late "yes" with no pick settles on Today',
        (WidgetTester tester) async {
      final Completer<bool> answer = Completer<bool>();
      await pump(tester, manager: () => answer.future);
      answer.complete(true);
      await tester.pumpAndSettle();
      expect(find.byType(OfficeTodayScreen), findsOneWidget);
    });

    testWidgets('a failed check shows what a non-manager sees, quietly',
        (WidgetTester tester) async {
      await pump(tester, manager: () => Future<bool>.error(StateError('x')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(OfficeTodayScreen), findsNothing);
      expect(find.text('العروض'), findsNothing);
    });

    testWidgets('the inventory dot follows the count, live',
        (WidgetTester tester) async {
      final ManagerSuiteController suite = await pump(tester, manager: yes);
      final Finder dot =
          find.byKey(const ValueKey<String>('rail-inventory-dot'));
      expect(dot, findsNothing);
      suite.setCount(RawStore.parsley, Quantity.grams(38));
      await tester.pump();
      expect(dot, findsOneWidget);
    });
  });

  group('narrow: the bottom bar', () {
    testWidgets(
        'a manager gets four slots; Growth opens Offers with its '
        'parts as a switch', (WidgetTester tester) async {
      await pump(tester, manager: yes, size: narrow);
      expect(find.text('المتجر'), findsOneWidget);
      expect(find.text('النمو'), findsOneWidget);
      // Store's siblings switch at the top.
      expect(find.text('الزبائن'), findsOneWidget);
      await tester.tap(find.text('النمو'));
      await tester.pumpAndSettle();
      expect(find.byType(OffersAdminScreen), findsOneWidget);
      await tester.tap(find.text('الخطط'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is OffersAdminScreen && w.section == OffersSection.plans,
        ),
        findsOneWidget,
      );
      expect(_Admin.plansLoads, 1);
    });

    testWidgets('a non-manager gets no bar, just the kitchen switch',
        (WidgetTester tester) async {
      await pump(tester, manager: no, size: narrow);
      expect(find.text('المطبخ'), findsNothing);
      await tester.tap(find.text('المقادير'));
      await tester.pumpAndSettle();
      expect(find.byType(RecipeCalibratorScreen), findsOneWidget);
    });
  });

  testWidgets('crossing the breakpoint keeps the page',
      (WidgetTester tester) async {
    await pump(tester, manager: yes);
    await tester.tap(find.text('الطلبات'));
    await tester.pumpAndSettle();
    expect(find.byType(OfficeOrdersScreen), findsOneWidget);

    await tester.binding.setSurfaceSize(narrow);
    await tester.pumpAndSettle();
    expect(find.byType(OfficeOrdersScreen), findsOneWidget);
    expect(find.text('النمو'), findsOneWidget); // the bar is up

    await tester.binding.setSurfaceSize(wide);
    await tester.pumpAndSettle();
    expect(find.byType(OfficeOrdersScreen), findsOneWidget);
  });
}
