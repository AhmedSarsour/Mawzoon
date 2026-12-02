import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/manager_suite/application/manager_suite_controller.dart';
import 'package:mawzoon/features/manager_suite/domain/inventory_ledger.dart';
import 'package:mawzoon/features/manager_suite/domain/offers_admin.dart';
import 'package:mawzoon/features/manager_suite/presentation/manager_shell.dart';
import 'package:mawzoon/features/manager_suite/presentation/offers_admin_screen.dart';

import '../offers/offers_fakes.dart';

final class _Admin implements OffersAdmin {
  bool manager = true;
  AdminResult writeResult = AdminResult.ok;
  RefundOutcome refundOutcome =
      const RefundOutcome(AdminResult.ok, amount: Money(12900));
  List<AdminCoupon>? couponRows = <AdminCoupon>[
    const AdminCoupon(code: 'FIRST20', kind: CouponKind.percent, value: 2000),
  ];
  List<AdminSale> saleRows = <AdminSale>[
    AdminSale(
      id: 's1',
      planCode: 'plates_12',
      amount: const Money(51600),
      createdAt: DateTime.utc(2026, 11, 1),
    ),
    AdminSale(
      id: 's2',
      planCode: 'card',
      amount: const Money(2900),
      createdAt: DateTime.utc(2026, 10, 1),
      refund: const Money(2000),
      refundedAt: DateTime.utc(2026, 10, 5),
    ),
  ];
  final List<AdminCoupon> savedCoupons = <AdminCoupon>[];
  final List<AdminPlan> savedPlans = <AdminPlan>[];
  final List<(String, DateTime?)> droppedCalls = <(String, DateTime?)>[];
  final List<String> refunded = <String>[];

  @override
  Future<bool> isManager() async => manager;

  @override
  Future<List<AdminCoupon>?> coupons() async => couponRows;

  @override
  Future<AdminResult> saveCoupon(AdminCoupon coupon) async {
    savedCoupons.add(coupon);
    return writeResult;
  }

  @override
  Future<List<AdminPlan>?> plans() async => const <AdminPlan>[
        AdminPlan(
          code: 'plates_12',
          nameAr: '12 طبقًا في الشهر',
          nameEn: '12 plates a month',
          price: Money(51600),
          plates: 12,
        ),
      ];

  @override
  Future<AdminResult> savePlan(AdminPlan plan) async {
    savedPlans.add(plan);
    return writeResult;
  }

  @override
  Future<List<AdminDrop>?> drops() async => <AdminDrop>[
        AdminDrop(
          itemId: 'dish.unknown',
          publicFrom: DateTime.utc(2026, 11, 9),
        ),
      ];

  @override
  Future<AdminResult> setDrop(String itemId, DateTime? publicFrom) async {
    droppedCalls.add((itemId, publicFrom));
    return writeResult;
  }

  @override
  Future<List<AdminSale>?> sales() async => saleRows;

  @override
  Future<RefundOutcome> refund(String saleId) async {
    refunded.add(saleId);
    return refundOutcome;
  }
}

Future<void> _open(WidgetTester tester, _Admin admin) async {
  await tester.binding.setSurfaceSize(const Size(900, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    offersApp(
      mode: ThemeMode.light,
      home: Scaffold(body: OffersAdminScreen(admin: admin)),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('the Offers tab', () {
    Future<void> shell(WidgetTester tester, _Admin admin) async {
      await tester.binding.setSurfaceSize(const Size(900, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ManagerSuiteController suite = ManagerSuiteController(
        ledger: InventoryLedger.stockedFor(60),
      );
      addTearDown(suite.dispose);
      await tester.pumpWidget(
        offersApp(
          mode: ThemeMode.light,
          home: ManagerShell(controller: suite, offers: admin),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('a manager sees it', (WidgetTester tester) async {
      await shell(tester, _Admin());
      expect(find.text('العروض'), findsOneWidget);
    });

    testWidgets('a non-manager account never sees it',
        (WidgetTester tester) async {
      await shell(tester, _Admin()..manager = false);
      expect(find.text('العروض'), findsNothing);
      expect(find.text('المقادير'), findsOneWidget);
    });
  });

  group('coupons', () {
    testWidgets('lists them with their worth', (WidgetTester tester) async {
      await _open(tester, _Admin());
      final Finder row = find.byKey(const ValueKey<String>('offer.FIRST20'));
      expect(
        find.descendant(of: row, matching: find.text('FIRST20')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.textContaining('خصم')),
        findsOneWidget,
      );
    });

    testWidgets('a new percent coupon is saved in basis points',
        (WidgetTester tester) async {
      final _Admin admin = _Admin();
      await _open(tester, admin);
      await tester.tap(find.text('كوبون جديد'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
        find.byKey(const ValueKey<String>('coupon-code')),
        'welcome15',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('coupon-value')),
        '15',
      );
      await tester.tap(find.byKey(const ValueKey<String>('coupon-save')));
      await tester.pump(const Duration(milliseconds: 400));

      final AdminCoupon saved = admin.savedCoupons.single;
      expect(saved.code, 'WELCOME15');
      expect(saved.kind, CouponKind.percent);
      expect(saved.value, 1500);
      expect(find.text('تم الحفظ'), findsOneWidget);
    });

    testWidgets('a bad code or value is refused before it is sent',
        (WidgetTester tester) async {
      final _Admin admin = _Admin();
      await _open(tester, admin);
      await tester.tap(find.text('كوبون جديد'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
        find.byKey(const ValueKey<String>('coupon-code')),
        'ab',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('coupon-value')),
        '15',
      );
      await tester.tap(find.byKey(const ValueKey<String>('coupon-save')));
      await tester.pump();
      expect(admin.savedCoupons, isEmpty);
      expect(find.textContaining('3 إلى 24'), findsOneWidget);
    });

    testWidgets('switching one off sends the same coupon, inactive',
        (WidgetTester tester) async {
      final _Admin admin = _Admin();
      await _open(tester, admin);
      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(milliseconds: 300));
      expect(admin.savedCoupons.single.code, 'FIRST20');
      expect(admin.savedCoupons.single.active, isFalse);
      expect(admin.savedCoupons.single.value, 2000);
    });

    testWidgets('the server saying no is shown, not swallowed',
        (WidgetTester tester) async {
      final _Admin admin = _Admin()..writeResult = AdminResult.notManager;
      await _open(tester, admin);
      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('هذا الحساب ليس حساب مدير'), findsOneWidget);
    });

    testWidgets('unreachable: says so and shows no stale list',
        (WidgetTester tester) async {
      await _open(tester, _Admin()..couponRows = null);
      expect(find.textContaining('تعذّر التحميل'), findsOneWidget);
      expect(find.text('FIRST20'), findsNothing);
    });
  });

  group('plans', () {
    testWidgets('editing a plan sends its code and the new price in agorot',
        (WidgetTester tester) async {
      final _Admin admin = _Admin();
      await _open(tester, admin);
      await _tab(tester, 'الخطط');
      // Wide: the first plan is already open in the pane.
      await tester.tap(find.byKey(const ValueKey<String>('offer.edit')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
        find.widgetWithText(TextField, '516.00'),
        '530.50',
      );
      await tester.tap(find.byKey(const ValueKey<String>('plan-save')));
      await tester.pump(const Duration(milliseconds: 400));

      final AdminPlan saved = admin.savedPlans.single;
      expect(saved.code, 'plates_12');
      expect(saved.price, const Money(53050));
      expect(saved.plates, 12);
    });

    testWidgets('a zero price never leaves the form',
        (WidgetTester tester) async {
      final _Admin admin = _Admin();
      await _open(tester, admin);
      await _tab(tester, 'الخطط');
      // Wide: the first plan is already open in the pane.
      await tester.tap(find.byKey(const ValueKey<String>('offer.edit')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.widgetWithText(TextField, '516.00'), '0');
      await tester.tap(find.byKey(const ValueKey<String>('plan-save')));
      await tester.pump();
      expect(admin.savedPlans, isEmpty);
    });
  });

  group('held-back dishes', () {
    testWidgets('releasing one sends a null time', (WidgetTester tester) async {
      final _Admin admin = _Admin();
      await _open(tester, admin);
      await _tab(tester, 'أطباق جديدة');
      await tester.tap(find.text('افتحه الآن'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(admin.droppedCalls.single, ('dish.unknown', null));
    });
  });

  group('refunds', () {
    testWidgets('asks first, then tells the manager what to hand back',
        (WidgetTester tester) async {
      final _Admin admin = _Admin();
      await _open(tester, admin);
      await _tab(tester, 'المبيعات والاسترداد');
      await tester.tap(find.text('استرداد'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('استرداد هذا البيع؟'), findsOneWidget);
      expect(admin.refunded, isEmpty, reason: 'asked, not done');

      await tester.tap(find.text('استرد'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(admin.refunded, <String>['s1']);
      expect(find.textContaining('129 ₪'), findsOneWidget);
    });

    testWidgets('an already-refunded sale has no refund button',
        (WidgetTester tester) async {
      await _open(tester, _Admin());
      await _tab(tester, 'المبيعات والاسترداد');
      expect(find.text('استرداد'), findsOneWidget, reason: 's1 is picked');
      expect(find.textContaining('مُسترد'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('offer.s2')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('استرداد'), findsNothing);
    });

    testWidgets('backing out refunds nothing', (WidgetTester tester) async {
      final _Admin admin = _Admin();
      await _open(tester, admin);
      await _tab(tester, 'المبيعات والاسترداد');
      await tester.tap(find.text('استرداد'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('رجوع'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(admin.refunded, isEmpty);
    });
  });
}
