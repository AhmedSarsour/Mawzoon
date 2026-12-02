import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/measure/quantity.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/manager_suite/application/manager_suite_controller.dart';
import 'package:mawzoon/features/manager_suite/domain/help_seen_store.dart';
import 'package:mawzoon/features/manager_suite/domain/inventory_ledger.dart';
import 'package:mawzoon/features/manager_suite/domain/office.dart';
import 'package:mawzoon/features/manager_suite/domain/office_help.dart';
import 'package:mawzoon/features/manager_suite/domain/offers_admin.dart';
import 'package:mawzoon/features/manager_suite/domain/raw_ingredient.dart';
import 'package:mawzoon/features/manager_suite/presentation/erase_customer_sheet.dart';
import 'package:mawzoon/features/manager_suite/presentation/inventory_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/manager_shell.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_orders_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_today_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/offers_admin_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/stock_movement_dialog.dart';
import 'package:mawzoon/ui_primitives/motion/spring_sheet.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

import '../offers/offers_fakes.dart';
import 'office_fakes.dart';

const Size _wide = Size(1200, 900);
const Size _narrow = Size(390, 844);

/// The view itself is resized (not just the surface), so MediaQuery follows.
void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

ManagerSuiteController _suite(WidgetTester tester) {
  final ManagerSuiteController suite = ManagerSuiteController(
    ledger: InventoryLedger.stockedFor(60),
  );
  addTearDown(suite.dispose);
  return suite;
}

Future<void> _shell(
  WidgetTester tester, {
  FakeOffice? office,
  FakeOffersAdmin? offers,
  ManagerSuiteController? suite,
  HelpSeenStore? seen,
  ManagerTab? tab,
  Size size = _wide,
  bool reduceMotion = false,
  bool settle = true,
}) async {
  _size(tester, size);
  final Widget shell = ManagerShell(
    controller: suite ?? _suite(tester),
    office: office ?? FakeOffice(),
    offers: offers ?? FakeOffersAdmin(),
    eraser: FakeEraser(),
    helpSeen: seen,
    initialTab: tab,
  );
  await tester.pumpWidget(
    offersApp(
      mode: ThemeMode.light,
      home: reduceMotion
          ? Builder(
              builder: (BuildContext context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: shell,
              ),
            )
          : shell,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _key(String k) => find.byKey(ValueKey<String>(k));

final Finder _help = find.bySemanticsLabel('ما هذه الصفحة؟');
final Finder _sheet = _key('help-sheet');
final Finder _pulse = _key('help-pulse');

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  group('the "?"', () {
    testWidgets('opens this page\'s help; Esc closes it',
        (WidgetTester tester) async {
      await _shell(tester);
      expect(_sheet, findsNothing);
      await _tap(tester, _help);
      expect(find.text('صفحة اليوم'), findsOneWidget);
      // Wide: a panel from the end (left, in Arabic), not a bottom sheet.
      expect(tester.getTopLeft(_sheet).dx, lessThan(100));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });

    testWidgets('narrow: a bottom sheet, closed by its ✕ or the scrim',
        (WidgetTester tester) async {
      await _shell(tester, size: _narrow);
      await _tap(tester, _help);
      expect(find.byType(SpringSheet), findsOneWidget);
      await _tap(tester, _key('help-close'));
      expect(_sheet, findsNothing);
      await _tap(tester, _help);
      await tester.tapAt(const Offset(20, 10));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });

    testWidgets('each Offers part has its own', (WidgetTester tester) async {
      await _shell(tester, tab: ManagerTab.offers);
      await _tap(tester, find.text('الخطط'));
      await _tap(tester, _help);
      expect(find.text('صفحة الخطط'), findsOneWidget);
    });

    testWidgets('a page change under an open sheet closes it',
        (WidgetTester tester) async {
      final Completer<bool> answer = Completer<bool>();
      await _shell(
        tester,
        offers: FakeOffersAdmin(manager: () => answer.future),
      );
      expect(find.byType(InventoryScreen), findsOneWidget);
      await _tap(tester, _help);
      expect(_sheet, findsOneWidget);
      answer.complete(true); // the shell settles on Today
      await tester.pumpAndSettle();
      expect(find.byType(OfficeTodayScreen), findsOneWidget);
      expect(_sheet, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('crossing the breakpoint closes it too',
        (WidgetTester tester) async {
      await _shell(tester);
      await _tap(tester, _help);
      tester.view.physicalSize = _narrow;
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('glows on a first visit, then is remembered',
        (WidgetTester tester) async {
      final MemoryHelpSeenStore seen = MemoryHelpSeenStore();
      await _shell(tester, seen: seen, settle: false);
      expect(_pulse, findsOneWidget);
      await tester.pumpAndSettle();
      expect(_pulse, findsNothing);
      expect(await seen.seen(OfficeHelpPage.today), isTrue);
    });

    testWidgets('no glow once seen', (WidgetTester tester) async {
      await _shell(
        tester,
        seen: MemoryHelpSeenStore(<OfficeHelpPage>{OfficeHelpPage.today}),
        settle: false,
      );
      expect(_pulse, findsNothing);
    });

    testWidgets('no glow with animations off, and not marked seen',
        (WidgetTester tester) async {
      final MemoryHelpSeenStore seen = MemoryHelpSeenStore();
      await _shell(tester, seen: seen, reduceMotion: true, settle: false);
      expect(_pulse, findsNothing);
      await tester.pumpAndSettle();
      expect(await seen.seen(OfficeHelpPage.today), isFalse);
    });

    testWidgets('leaving mid-glow leaves the page unseen; opening marks it',
        (WidgetTester tester) async {
      final MemoryHelpSeenStore seen = MemoryHelpSeenStore();
      await _shell(tester, seen: seen, settle: false);
      await tester.tap(find.text('الزبائن'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(await seen.seen(OfficeHelpPage.today), isFalse);
      await tester.tap(_help);
      await tester.pump();
      expect(await seen.seen(OfficeHelpPage.customers), isTrue);
      expect(_pulse, findsNothing);
      await tester.pumpAndSettle();
    });
  });

  group('needs attention', () {
    testWidgets('unpaid goes to Orders, filtered, over 30 days',
        (WidgetTester tester) async {
      final FakeOffice office = FakeOffice();
      await _shell(tester, office: office);
      await _tap(tester, _key('attention.unpaid'));
      expect(find.byType(OfficeOrdersScreen), findsOneWidget);
      final (OrderFilter filter, String span, _) = office.orderCalls.single;
      expect(filter, OrderFilter.unpaid);
      final (DateTime from, DateTime to) =
          OfficeRange.month.span(DateTime.now());
      expect(span, '${sqlDate(from)}..${sqlDate(to)}');
    });

    testWidgets('Orders opened from the rail afterwards is not filtered',
        (WidgetTester tester) async {
      final FakeOffice office = FakeOffice();
      await _shell(tester, office: office);
      await _tap(tester, _key('attention.unpaid'));
      await _tap(tester, find.text('الزبائن'));
      await _tap(tester, find.text('الطلبات'));
      expect(office.orderCalls.last.$1, OrderFilter.all);
    });

    testWidgets('sold out goes to Inventory; a coupon goes to Coupons',
        (WidgetTester tester) async {
      final ManagerSuiteController suite = _suite(tester);
      suite.setCount(RawStore.parsley, Quantity.grams(38));
      final FakeOffersAdmin offers = FakeOffersAdmin(
        coupons: <AdminCoupon>[
          AdminCoupon(
            code: 'SUMMER10',
            kind: CouponKind.percent,
            value: 1000,
            endsAt: DateTime.now().add(const Duration(days: 2)),
          ),
        ],
      );
      await _shell(tester, suite: suite, offers: offers);
      await _tap(tester, _key('attention.coupon.SUMMER10'));
      expect(find.byType(OffersAdminScreen), findsOneWidget);
      expect(_key('offer.SUMMER10'), findsOneWidget);
      await _tap(tester, find.text('اليوم').first);
      await _tap(tester, _key('attention.soldOut'));
      expect(find.byType(InventoryScreen), findsOneWidget);
    });

    testWidgets('a delivery logged elsewhere clears its line',
        (WidgetTester tester) async {
      final ManagerSuiteController suite = _suite(tester);
      suite.setCount(RawStore.parsley, Quantity.grams(38));
      await _shell(tester, suite: suite);
      expect(_key('attention.soldOut'), findsOneWidget);
      suite.receive(RawStore.parsley, Quantity.kilograms(20));
      await tester.pump();
      expect(_key('attention.soldOut'), findsNothing);
    });

    testWidgets('nothing wrong still answers', (WidgetTester tester) async {
      await _shell(
        tester,
        office: FakeOffice(unpaid: 0),
        offers: FakeOffersAdmin(coupons: <AdminCoupon>[]),
      );
      expect(find.text('كل شيء على ما يرام'), findsOneWidget);
    });
  });

  group('the orders badge', () {
    final Finder badge = _key('orders-badge');
    String count(WidgetTester t) => t
        .widget<Text>(find.descendant(of: badge, matching: find.byType(Text)))
        .data!;

    testWidgets('shows today\'s unpaid, and is re-read on leaving Orders',
        (WidgetTester tester) async {
      final FakeOffice office = FakeOffice(unpaid: 3);
      await _shell(tester, office: office, tab: ManagerTab.inventory);
      expect(count(tester), '3');
      await _tap(tester, find.text('الطلبات'));
      office.unpaid = 1;
      expect(count(tester), '3', reason: 'not polled while on the page');
      await _tap(tester, find.text('المقادير'));
      expect(count(tester), '1');
    });

    testWidgets('nothing unpaid, no badge', (WidgetTester tester) async {
      await _shell(tester, office: FakeOffice(unpaid: 0));
      expect(badge, findsNothing);
    });

    testWidgets('narrow: on the bottom bar\'s Orders slot',
        (WidgetTester tester) async {
      await _shell(tester, office: FakeOffice(unpaid: 12), size: _narrow);
      expect(count(tester), '12');
    });

    testWidgets('a non-manager asks the office nothing',
        (WidgetTester tester) async {
      final FakeOffice office = FakeOffice();
      await _shell(
        tester,
        office: office,
        offers: FakeOffersAdmin(manager: () async => false),
      );
      expect(office.summaries, isEmpty);
      expect(badge, findsNothing);
    });
  });

  group('everything is still reachable', () {
    testWidgets('Orders: range, search, filter, and detail on a phone',
        (WidgetTester tester) async {
      final FakeOffice office = FakeOffice();
      await _shell(
        tester,
        office: office,
        tab: ManagerTab.orders,
        size: _narrow,
      );
      await _tap(tester, find.text('30 يومًا'));
      await _tap(tester, find.text('ملغاة'));
      await tester.enterText(_key('orders.search'), '1047');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(office.orderCalls.last.$1, OrderFilter.cancelled);
      expect(office.orderCalls.last.$3, '1047');
      expect(find.byType(OrderDetailView), findsNothing);
      await _tap(tester, _key('order.1047'));
      expect(find.byType(OrderDetailView), findsOneWidget);
    });

    testWidgets('Customers: sort, and erase behind ⋯',
        (WidgetTester tester) async {
      final FakeOffice office = FakeOffice();
      await _shell(tester, office: office, tab: ManagerTab.customers);
      await _tap(tester, find.text('الأحدث'));
      expect(office.sorts.last, CustomerSort.recent);
      expect(find.textContaining('أول طلب'), findsOneWidget);
      await _tap(tester, _key('customers.more'));
      await _tap(tester, _key('customers.erase'));
      expect(find.byType(EraseCustomerSheet), findsOneWidget);
    });

    testWidgets('Activity: filter by area', (WidgetTester tester) async {
      final FakeOffice office = FakeOffice();
      await _shell(tester, office: office, tab: ManagerTab.activity);
      await _tap(tester, find.text('الفريق'));
      expect(office.areas.last, 'staff');
      await _tap(tester, find.text('الكل'));
      expect(office.areas.last, isNull);
    });

    testWidgets('Activity: older days by cursor', (WidgetTester tester) async {
      final FakeOffice office = FakeOffice(moreActivity: 41);
      await _shell(tester, office: office, tab: ManagerTab.activity);
      await _tap(tester, find.text('عرض المزيد'));
      expect(office.activityBefores, <int?>[null, 41]);
    });

    testWidgets('Offers: each part\'s one button opens its form',
        (WidgetTester tester) async {
      await _shell(tester, tab: ManagerTab.offers);
      for (final (String part, String button, String form)
          in <(String, String, String)>[
        ('الخطط', 'خطة جديدة', 'plan-save'),
        ('أطباق جديدة', 'تأجيل طبق', 'drop-save'),
        ('الكوبونات', 'كوبون جديد', 'coupon-save'),
      ]) {
        await _tap(tester, find.text(part).first);
        await _tap(tester, find.bySemanticsLabel(button));
        expect(_key(form), findsOneWidget, reason: part);
        await _tap(tester, find.text('رجوع'));
      }
    });

    testWidgets('Inventory ⋯: receive and write off open on that movement',
        (WidgetTester tester) async {
      await _shell(tester, tab: ManagerTab.inventory);
      for (final (String entry, String action) in <(String, String)>[
        ('inventory.receive', 'سجّل الاستلام'),
        ('inventory.writeOff', 'سجّل الهدر'),
      ]) {
        await _tap(tester, _key('inventory.more'));
        await _tap(tester, _key(entry));
        await _tap(tester, _key('pick.${RawStore.salmonFillet.id}'));
        expect(find.byType(StockMovementDialog), findsOneWidget);
        expect(find.text(action), findsOneWidget);
        await _tap(tester, find.text('إلغاء'));
      }
    });

    testWidgets('Inventory: a summary number lists its dishes, and back',
        (WidgetTester tester) async {
      final ManagerSuiteController suite = _suite(tester);
      suite.setCount(RawStore.parsley, Quantity.grams(38));
      await _shell(tester, suite: suite, tab: ManagerTab.inventory);
      final Finder rows = find.bySemanticsLabel(RegExp(r', take off$'));
      await _tap(tester, _key('stock.out'));
      final int out = rows.evaluate().length;
      expect(out, suite.availability.soldOut.length);
      await _tap(tester, _key('stock.out'));
      expect(rows.evaluate().length, greaterThan(out));
    });

    testWidgets('Coupons on a phone: a tap opens the form',
        (WidgetTester tester) async {
      await _shell(tester, tab: ManagerTab.offers, size: _narrow);
      expect(_key('offer.detail'), findsNothing);
      await _tap(tester, find.text('FIRST20'));
      // The row's words, not only the ticket, are the target.
      expect(find.text('تعديل الكوبون'), findsOneWidget);
    });

    testWidgets(
        'Coupons wide: the pane acts on the picked one, and it stays '
        'picked after the save', (WidgetTester tester) async {
      final FakeOffersAdmin offers = FakeOffersAdmin();
      await _shell(tester, offers: offers, tab: ManagerTab.offers);
      await _tap(tester, find.text('RAMADAN'));
      await _tap(tester, _key('offer.toggle'));
      expect(offers.saved.single.code, 'RAMADAN');
      expect(offers.saved.single.active, isTrue);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.descendant(
          of: _key('offer.detail'),
          matching: find.text('RAMADAN'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a refusal stays on the page, not in a passing snackbar',
        (WidgetTester tester) async {
      final FakeOffersAdmin offers = FakeOffersAdmin()
        ..writeResult = AdminResult.failed;
      await _shell(tester, offers: offers, tab: ManagerTab.offers);
      await _tap(tester, _key('offer.toggle'));
      expect(find.byType(SnackBar), findsNothing);
      expect(_key('admin-notice'), findsOneWidget);
    });
  });

  group('large text, English, narrow: every page lays out', () {
    for (final (Size size, double scale) in <(Size, double)>[
      (_narrow, 2),
      (_narrow, 1.3),
      (_wide, 2),
    ]) {
      for (final ManagerTab tab in ManagerTab.values) {
        testWidgets('${tab.name} at ${size.width.round()} × $scale',
            (WidgetTester tester) async {
          _size(tester, size);
          final ManagerSuiteController suite = _suite(tester);
          suite.setCount(RawStore.parsley, Quantity.grams(38));
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light(
                language: AppLanguage.english,
                fonts: fonts,
              ),
              locale: const Locale('en'),
              supportedLocales: mawzoonSupportedLocales,
              localizationsDelegates: mawzoonLocalizationsDelegates,
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: ManagerShell(
                controller: suite,
                office: FakeOffice(),
                offers: FakeOffersAdmin(),
                initialTab: tab,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
