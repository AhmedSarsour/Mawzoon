import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/manager_suite/application/manager_suite_controller.dart';
import 'package:mawzoon/features/manager_suite/domain/inventory_ledger.dart';
import 'package:mawzoon/features/manager_suite/domain/office.dart';
import 'package:mawzoon/features/manager_suite/domain/offers_admin.dart';
import 'package:mawzoon/features/manager_suite/presentation/manager_shell.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_activity_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_customers_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_orders_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_today_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/offer_settings_panel.dart';

import '../offers/offers_fakes.dart';

OfficePeriod _period({int collected = 0, int orders = 0, int unpaid = 6}) => OfficePeriod(
      collected: Money(collected),
      collectedOrders: orders,
      unpaid: const Money(28800),
      unpaidOrders: unpaid,
      completedOrders: orders,
      customers: 10,
      returningCustomers: 4,
      newCustomers: 6,
    );

final class _Office implements OfficeGateway, OfferSettingsAdmin {
  OfficeSummary? summaryAnswer = OfficeSummary(
    current: _period(collected: 585200, orders: 119),
    previous: _period(collected: 0, orders: 0),
    byHour: <int>[
      for (int h = 0; h < 24; h++) h == 13 ? 22 : (h == 19 ? 21 : 0)
    ],
    topPlates: const <TopPlate>[TopPlate(title: 'جمرة التوازن', plates: 41)],
    discounts: const <String, Money>{
      'welcome': Money(28500),
      'bundle': Money(9800)
    },
    cancelledOrders: 3,
    cancelled: const Money(14100),
    expiredOrders: 1,
    welcomeRedeemed: 74,
    welcomeGiven: const Money(111000),
    welcomeOrderedAgain: 34,
  );
  final List<String> calls = <String>[];
  final List<int?> orderBefores = <int?>[];
  final List<Map<String, Object?>> saved = <Map<String, Object?>>[];

  @override
  Future<OfficeSummary?> summary(DateTime from, DateTime to) async {
    calls.add('summary ${sqlDate(from)}..${sqlDate(to)}');
    return summaryAnswer;
  }

  @override
  Future<OfficeFunnel?> funnel(DateTime from, DateTime to) async =>
      const OfficeFunnel(
        appOpen: 412,
        plateViewed: 356,
        orderTapped: 141,
        orderPlaced: 118,
        oldestEventAt: null,
      );

  OfficeOrderRow row(int n) => OfficeOrderRow(
        id: 'id$n',
        number: n,
        createdAt: DateTime.utc(2026, 11, 10, 17),
        status: 'COMPLETED',
        paid: true,
        paymentMethod: 'counter',
        orderType: 'PICKUP',
        plates: 1,
        total: const Money(4900),
        discount: Money.zero,
        discountLabel: null,
        customerName: null,
        phoneTail: '71',
        customerOrders: 1,
      );

  @override
  Future<OrdersPage?> orders({
    required DateTime from,
    required DateTime to,
    OrderFilter filter = OrderFilter.all,
    String? search,
    int? before,
    int limit = 30,
  }) async {
    orderBefores.add(before);
    return before == null
        ? OrdersPage(rows: <OfficeOrderRow>[row(30), row(29)], nextBefore: 29)
        : OrdersPage(rows: <OfficeOrderRow>[row(28)], nextBefore: null);
  }

  @override
  Future<OfficeOrderDetail?> order(String id) async => null;

  @override
  Future<List<OfficeCustomer>?> customers(
    CustomerSort sort, {
    int offset = 0,
    int limit = 50,
  }) async =>
      <OfficeCustomer>[
        OfficeCustomer(
          hasPhone: true,
          name: 'رامي',
          phoneTail: '42',
          orders: 23,
          spent: const Money(110400),
          firstAt: null,
          lastAt: DateTime.utc(2026, 10, 7),
          stamps: 7,
          stampTarget: 8,
        ),
      ];

  @override
  Future<ActivityPage?> activity(
          {String? area, int? before, int limit = 50}) async =>
      ActivityPage(
        rows: <ActivityRow>[
          ActivityRow(
            id: 5,
            at: DateTime.utc(2026, 11, 10, 8),
            actorName: null,
            area: 'offers',
            action: 'update',
            target: 'x',
            changes: <String, (Object?, Object?)>{
              'welcome_minor_units': (1000, 1500),
            },
          ),
        ],
        nextBefore: null,
      );

  OfferSettings current = const OfferSettings(
    duo: Money(8900),
    family: Money(17500),
    referralFriend: Money(1500),
    referralReward: Money(1500),
    welcome: Money(1500),
    welcomeDays: 30,
    stampTarget: 8,
    stampSignupBonus: 1,
    stampRewardDays: 60,
  );

  @override
  Future<OfferSettings?> settings() async => current;

  @override
  Future<AdminResult> saveSettings(Map<String, Object?> changes) async {
    saved.add(changes);
    return AdminResult.ok;
  }
}

final class _Admin implements OffersAdmin {
  _Admin(this.manager);
  final bool manager;

  @override
  Future<bool> isManager() async => manager;

  @override
  Future<List<AdminCoupon>?> coupons() async => const <AdminCoupon>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> _show(WidgetTester tester, Widget home) async {
  await tester.binding.setSurfaceSize(const Size(1000, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(offersApp(home: Scaffold(body: home)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  final DateTime today = DateTime(2026, 11, 10);

  testWidgets('Today: collected money, "—" with no last week, the leak named',
      (WidgetTester tester) async {
    final _Office office = _Office();
    await _show(tester, OfficeTodayScreen(office: office, today: today));
    expect(office.calls.first, 'summary 2026-11-10..2026-11-10');
    expect(find.text('5852 ₪'), findsOneWidget);
    // Nothing last week: a dash, never an infinite percent.
    expect(find.textContaining('∞'), findsNothing);
    expect(find.textContaining('▲'), findsNothing);
    expect(find.textContaining('288 ₪'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('today.hours')), findsOneWidget);
    expect(find.textContaining('أكبر خسارة'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('today.welcome')), findsOneWidget);
    expect(find.textContaining('46%'), findsOneWidget);
  });

  testWidgets('Today: a week asks for 7 days; a failure offers retry',
      (WidgetTester tester) async {
    final _Office office = _Office();
    await _show(tester, OfficeTodayScreen(office: office, today: today));
    await tester.tap(find.text('7 أيام'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(office.calls.last, 'summary 2026-11-04..2026-11-10');
    office.summaryAnswer = null;
    await tester.tap(find.text('30 يومًا'));
    await tester.pump(const Duration(milliseconds: 300));
    // A different range's numbers must not stay up under the new chip.
    expect(find.text('حاول مجددًا'), findsOneWidget);
    expect(find.text('5852 ₪'), findsNothing);
  });

  testWidgets('Today with no orders says so', (WidgetTester tester) async {
    final _Office office = _Office()
      ..summaryAnswer = OfficeSummary(
        current: _period(unpaid: 0),
        previous: _period(unpaid: 0),
        byHour: List<int>.filled(24, 0),
        topPlates: const <TopPlate>[],
        discounts: const <String, Money>{},
        cancelledOrders: 0,
        cancelled: Money.zero,
        expiredOrders: 0,
        welcomeRedeemed: 0,
        welcomeGiven: Money.zero,
        welcomeOrderedAgain: 0,
      );
    await _show(tester, OfficeTodayScreen(office: office, today: today));
    expect(find.text('لا طلبات في هذه الفترة بعد'), findsOneWidget);
  });

  testWidgets('Orders: phone shows only …71; load more pages by number',
      (WidgetTester tester) async {
    final _Office office = _Office();
    await _show(tester, OfficeOrdersScreen(office: office, today: today));
    // Wide: the first order is also open in the pane, so look in the list.
    Finder inList(String text) => find.descendant(
          of: find.byKey(const ValueKey<String>('orders.list')),
          matching: find.text(text),
        );
    expect(find.textContaining('…71'), findsWidgets);
    expect(inList('#30'), findsOneWidget);
    expect(find.byType(OrderDetailView), findsOneWidget);
    await tester.tap(find.text('عرض المزيد'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(office.orderBefores, <int?>[null, 29]);
    expect(inList('#28'), findsOneWidget);
    expect(find.text('عرض المزيد'), findsNothing);
  });

  testWidgets('Customers: masked phone, spend, stamps',
      (WidgetTester tester) async {
    await _show(
      tester,
      OfficeCustomersScreen(office: _Office(), now: DateTime.utc(2026, 11, 10)),
    );
    expect(find.textContaining('…42'), findsOneWidget);
    expect(find.textContaining('7/8'), findsOneWidget);
    expect(find.textContaining('قبل 34 يومًا'), findsOneWidget);
    expect(find.textContaining('23'), findsWidgets);
  });

  testWidgets('Activity: a system row, old to new, money as shekels',
      (WidgetTester tester) async {
    await _show(tester, OfficeActivityScreen(office: _Office()));
    expect(find.textContaining('النظام'), findsOneWidget);
    expect(find.textContaining('10 ₪'), findsOneWidget);
    expect(find.textContaining('15 ₪'), findsOneWidget);
  });

  group('the shell', () {
    Future<void> shell(WidgetTester tester, bool manager) async {
      await tester.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ManagerSuiteController suite = ManagerSuiteController(
        ledger: InventoryLedger.stockedFor(60),
      );
      addTearDown(suite.dispose);
      await tester.pumpWidget(
        offersApp(
          home: ManagerShell(
            controller: suite,
            offers: _Admin(manager),
            office: _Office(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('a manager lands on Today and sees the four office tabs',
        (WidgetTester tester) async {
      await shell(tester, true);
      expect(find.byType(OfficeTodayScreen), findsOneWidget);
      for (final String label in <String>['الطلبات', 'الزبائن', 'السجل']) {
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets('anyone else gets inventory and none of the office',
        (WidgetTester tester) async {
      await shell(tester, false);
      expect(find.byType(OfficeTodayScreen), findsNothing);
      expect(find.text('اليوم'), findsNothing);
      expect(find.text('الزبائن'), findsNothing);
      expect(find.text('المخزون'), findsWidgets);
    });
  });

  testWidgets(
      'settings: only the changed keys are sent; a bad pair is held '
      'back', (WidgetTester tester) async {
    final _Office office = _Office();
    await _show(tester, OfferSettingsPanel(admin: office));
    await tester.enterText(
      find.byKey(const ValueKey<String>('setting.welcome')),
      '20',
    );
    await tester.tap(find.text('حفظ'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(office.saved, <Map<String, Object?>>[
      <String, Object?>{'welcome_minor_units': 2000},
    ]);

    await tester.enterText(
      find.byKey(const ValueKey<String>('setting.stampBonus')),
      '8',
    );
    await tester.tap(find.text('حفظ'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(office.saved.length, 1, reason: 'gift stamps >= target: not sent');
    expect(
        find.byKey(const ValueKey<String>('settings.notice')), findsOneWidget);
  });
}
