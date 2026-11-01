import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_placement.dart';
import 'package:mawzoon/features/curated_menu/data/signature_plate_catalog.dart';
import 'package:mawzoon/features/curated_menu/domain/signature_plate.dart';
import 'package:mawzoon/features/order_tracking/domain/tracked_order.dart';
import 'package:mawzoon/features/order_tracking/presentation/order_status_screen.dart';
import 'package:mawzoon/features/premium_home/presentation/premium_home_screen.dart';
import 'package:mawzoon/features/kiosk/domain/kiosk_session.dart';
import 'package:mawzoon/features/kiosk/presentation/kiosk_shell.dart';
import 'package:mawzoon/features/cart_checkout/presentation/order_gateway_scope.dart';
import 'package:mawzoon/ui_primitives/menu/menu_scope.dart';
import 'package:mawzoon/ui_primitives/motion/motion.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

final class _Session implements KioskSession {
  int resets = 0;
  @override
  Future<void> reset() async => resets++;
}

final class _Tracker implements OrderTracker {
  @override
  Stream<TrackedOrder?> watch(String orderId) =>
      const Stream<TrackedOrder?>.empty();
  @override
  Future<TrackedOrder?> openOrder() async => null;
  @override
  Future<CancelResult> cancel(String orderId) async => CancelResult.cancelled;
}

final class _Gateway implements OrderGateway {
  @override
  Future<PlaceOrderOutcome> place(
    OrderDraft draft, {
    required String idempotencyKey,
  }) async =>
      OrderPlaced(
        orderId: 'o-1',
        orderNumber: 50,
        total: const Money(4900),
        awaitingPayment: true,
        paymentDueAt: DateTime(2026, 11, 1, 14),
      );
}

Finder _well(String prefix) => find.byWidgetPredicate(
      (Widget w) =>
          w is TactileFeedbackWell &&
          (w.semanticLabel?.startsWith(prefix) ?? false),
    );

Future<void> _settle(WidgetTester t) async {
  await t.pump(const Duration(seconds: 1));
  await t.pump(const Duration(seconds: 1));
}

void main() {
  late _Session session;

  Future<void> open(WidgetTester tester) async {
    session = _Session();
    final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
    final KioskController kiosk = KioskController();
    await tester.binding.setSurfaceSize(const Size(820, 1180));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: AppTheme.dark(fonts: const BundledMawzoonFonts()),
        locale: const Locale('ar'),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        builder: (BuildContext context, Widget? app) => Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => kiosk.touched(),
          child: MenuScope(
            availability: MenuAvailability.everything,
            child: OrderGatewayScope(
              gateway: _Gateway(),
              tracker: _Tracker(),
              onOrderFinished: kiosk.finished,
              child: app!,
            ),
          ),
        ),
        home: KioskShell(
          session: session,
          navigatorKey: nav,
          controller: kiosk,
        ),
      ),
    );
    await _settle(tester);
  }

  Future<void> placeOrder(WidgetTester tester) async {
    await tester.tap(find.text('المس للطلب'));
    await _settle(tester);
    await tester.tap(_well('اطلب الآن'));
    await _settle(tester);
    await tester.ensureVisible(_well('تأكيد الطلب'));
    await tester.pump();
    await tester.tap(_well('تأكيد الطلب'));
    await _settle(tester);
    await _settle(tester);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('starts on the attract loop with a fresh identity',
      (WidgetTester tester) async {
    await open(tester);
    expect(find.text('المس للطلب'), findsOneWidget);
    expect(find.byType(PremiumHomeScreen), findsNothing);
    expect(session.resets, 1);
    await leave(tester);
  });

  testWidgets('the attract loop turns over the plates',
      (WidgetTester tester) async {
    await open(tester);
    final String first = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text t) => t.data)
        .join();
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    final String next = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text t) => t.data)
        .join();
    expect(next, isNot(first));
    await leave(tester);
  });

  testWidgets('the loop never advertises a plate missing photos',
      (WidgetTester tester) async {
    await open(tester);
    for (int i = 0; i < 7; i++) {
      for (final SignaturePlate p in SignaturePlateCatalog.all) {
        final bool complete = p.protein.imageAsset != null &&
            p.carb.imageAsset != null &&
            p.fiber.imageAsset != null;
        if (!complete) expect(find.text(p.name.ar), findsNothing);
      }
      await tester.pump(const Duration(seconds: 5));
    }
    await leave(tester);
  });

  testWidgets('a touch starts ordering; 60 s of nothing resets',
      (WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.text('المس للطلب'));
    await _settle(tester);
    expect(find.byType(PremiumHomeScreen), findsOneWidget);

    await tester.pump(const Duration(seconds: 57));
    expect(find.byType(PremiumHomeScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect(find.byType(PremiumHomeScreen), findsNothing);
    expect(find.text('المس للطلب'), findsOneWidget);
    expect(session.resets, 2, reason: 'the next customer is a new guest');
    await leave(tester);
  });

  testWidgets('touching keeps the session alive', (WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.text('المس للطلب'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 50));
    await tester.tap(find.byType(PremiumHomeScreen), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 50));
    expect(find.byType(PremiumHomeScreen), findsOneWidget);
    await leave(tester);
  });

  testWidgets('receipt has no back; done starts clean for the next customer',
      (WidgetTester tester) async {
    await open(tester);
    await placeOrder(tester);
    expect(find.byType(OrderStatusScreen), findsOneWidget);
    expect(find.text('M-50'), findsOneWidget);
    expect(find.byType(BackButtonIcon), findsNothing);

    await tester.tap(_well('انتهيت'));
    await _settle(tester);
    expect(find.byType(OrderStatusScreen), findsNothing);
    expect(find.text('المس للطلب'), findsOneWidget);
    expect(session.resets, 2);
    await leave(tester);
  });

  testWidgets('idle on the receipt also clears it',
      (WidgetTester tester) async {
    await open(tester);
    await placeOrder(tester);
    await tester.pump(const Duration(seconds: 61));
    await _settle(tester);
    expect(find.byType(OrderStatusScreen), findsNothing);
    expect(find.text('M-50'), findsNothing);
    await leave(tester);
  });
}
