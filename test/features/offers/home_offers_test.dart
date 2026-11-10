import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_placement.dart';
import 'package:mawzoon/features/cart_checkout/presentation/checkout_sheet.dart';
import 'package:mawzoon/features/cart_checkout/presentation/order_gateway_scope.dart';
import 'package:mawzoon/features/curated_menu/data/signature_plate_catalog.dart';
import 'package:mawzoon/features/curated_menu/domain/signature_plate.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/early_access.dart';
import 'package:mawzoon/features/offers/presentation/my_plan_screen.dart';
import 'package:mawzoon/features/offers/presentation/invite_screen.dart';
import 'package:mawzoon/features/offers/presentation/offers_scope.dart';
import 'package:mawzoon/features/offers/presentation/plans_screen.dart';
import 'package:mawzoon/features/order_tracking/domain/tracked_order.dart';
import 'package:mawzoon/features/order_tracking/presentation/order_status_screen.dart';
import 'package:mawzoon/features/premium_home/domain/guest_habits.dart';
import 'package:mawzoon/features/premium_home/presentation/premium_home_screen.dart';
import 'package:mawzoon/ui_primitives/menu/menu_scope.dart';
import 'package:mawzoon/ui_primitives/motion/motion.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

import 'offers_fakes.dart';

final DateTime _now = DateTime.utc(2026, 11, 1, 12);
final GuestHabits _welcomed =
    GuestHabits.fresh.welcome(PortionScale.standardBalance);

SignaturePlate get _kofta => SignaturePlateCatalog.all
    .firstWhere((SignaturePlate p) => p.id == 'signature.kofta_al_dente');

Finder _well(String label) => find.byWidgetPredicate(
      (Widget w) => w is TactileFeedbackWell && w.semanticLabel == label,
    );

Finder _wellStarting(String prefix) => find.byWidgetPredicate(
      (Widget w) =>
          w is TactileFeedbackWell &&
          (w.semanticLabel?.startsWith(prefix) ?? false),
    );

final class _Tracker implements OrderTracker {
  @override
  Stream<TrackedOrder?> watch(String orderId) =>
      Stream<TrackedOrder?>.value(null);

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
      const OrderPlaced(
        orderId: 'o-1',
        orderNumber: 50,
        total: Money(3920),
        awaitingPayment: true,
        discount: Money(980),
        discountSource: DiscountSource.coupon,
      );
}

Future<OffersController> _pump(
  WidgetTester tester, {
  OffersSnapshot? snap,
  MenuAvailability availability = MenuAvailability.everything,
  bool planSales = true,
  FakeOffers? gateway,
  bool multiPlate = true,
}) async {
  final OffersController controller =
      controllerFor(gateway ?? FakeOffers(snap: snap));
  await controller.load();
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(fonts: fonts),
      locale: const Locale('ar'),
      supportedLocales: mawzoonSupportedLocales,
      localizationsDelegates: mawzoonLocalizationsDelegates,
      builder: (BuildContext context, Widget? app) => OffersScope(
        controller: controller,
        planSales: planSales,
        child: OrderGatewayScope(
          gateway: _Gateway(),
          tracker: _Tracker(),
          child: MenuScope(
            // As main.dart does: held-back dishes close in the menu.
            availability: availability.withUnreleased(controller.lockedItems),
            child: app!,
          ),
        ),
      ),
      home: PremiumHomeScreen(
        store: MemoryHabitStore(_welcomed),
        habits: _welcomed,
        clock: () => _now,
        multiPlate: multiPlate,
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  return controller;
}

/// Takes the screen down, then stops the controller's unlock timer; flutter's
/// timer check runs before tearDown, so this can't wait for one.
Future<void> _finish(WidgetTester tester, OffersController controller) async {
  await tester.pumpWidget(const SizedBox());
  controller.dispose();
}

void main() {
  testWidgets('no answer from the offers server: home shows no offer chip',
      (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('خطط وعروض'), findsNothing);
    expect(find.textContaining('بقي لك'), findsNothing);
    expect(_wellStarting('اطلب الآن'), findsOneWidget);
  });

  testWidgets('a guest with no plan gets a way into the plans',
      (WidgetTester tester) async {
    await _pump(tester, snap: snapshot());
    await tester.tap(find.text('خطط وعروض'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PlansScreen), findsOneWidget);
  });

  testWidgets('a member sees plates left, and it opens My plan',
      (WidgetTester tester) async {
    await _pump(
      tester,
      snap: snapshot(
        credits: 9,
        membership: OfferMembership(
          planCode: 'plates_12',
          periodEnd: _now.add(const Duration(days: 20)),
          pausedUntil: null,
          pauseUsed: false,
        ),
      ),
    );
    expect(find.text('بقي لك 9 أطباق'), findsOneWidget);
    await tester.tap(find.text('بقي لك 9 أطباق'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MyPlanScreen), findsOneWidget);
  });

  testWidgets(
      'a chef plate held back is not on the rail for a guest with no '
      'early access', (WidgetTester tester) async {
    final OffersController c = await _pump(
      tester,
      snap: snapshot(
        drops: <DishDrop>[
          DishDrop(
            itemId: _kofta.id,
            publicFrom: _now.add(const Duration(hours: 30)),
            openToMe: false,
          ),
        ],
      ),
    );
    expect(_well(_kofta.name.ar), findsNothing);
    expect(_well(SignaturePlateCatalog.all.first.name.ar), findsWidgets);
    await _finish(tester, c);
  });

  testWidgets(
      'a member inside their window sees it, with the early chip, '
      'and ordering it puts it on the hero', (WidgetTester tester) async {
    final OffersController c = await _pump(
      tester,
      snap: snapshot(
        credits: 9,
        earlyAccessHours: 48,
        membership: OfferMembership(
          planCode: 'plates_12',
          periodEnd: _now.add(const Duration(days: 20)),
          pausedUntil: null,
          pauseUsed: false,
        ),
        drops: <DishDrop>[
          DishDrop(
            itemId: _kofta.id,
            publicFrom: _now.add(const Duration(hours: 30)),
            openToMe: true,
          ),
        ],
      ),
    );
    expect(
      _well(_kofta.name.ar),
      findsOneWidget,
      reason: 'open to this member',
    );
    await tester.tap(find.text('لك قبل الجميع'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(EarlyAccessScreen), findsOneWidget);
    expect(find.text(_kofta.name.ar), findsWidgets);
    expect(find.byKey(const ValueKey<String>('public-from')), findsOneWidget);

    await tester.tap(find.text('اطلبه من خطتك'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(EarlyAccessScreen), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PremiumHomeScreen),
        matching: find.text(_kofta.name.ar),
      ),
      findsNWidgets(2),
      reason: 'the title and the rail label: the hero is now the kofta plate',
    );
    await _finish(tester, c);
  });

  testWidgets('a drop for a dish this build does not have stays hidden',
      (WidgetTester tester) async {
    final OffersController c = await _pump(
      tester,
      snap: snapshot(
        credits: 9,
        earlyAccessHours: 48,
        drops: <DishDrop>[
          DishDrop(
            itemId: 'dish.from_the_future',
            publicFrom: _now.add(const Duration(hours: 30)),
            openToMe: true,
          ),
        ],
      ),
    );
    expect(find.text('لك قبل الجميع'), findsNothing);
    await _finish(tester, c);
  });

  testWidgets('the receipt shows the server\'s total and its discount line',
      (WidgetTester tester) async {
    await _pump(tester, snap: snapshot());
    await tester.tap(_wellStarting('اطلب الآن'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(_well('تأكيد الطلب'));
    await tester.pump();
    await tester.tap(_well('تأكيد الطلب'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(OrderStatusScreen), findsOneWidget);
    expect(find.text('39.20 ₪'), findsOneWidget, reason: 'OrderPlaced.total');
    expect(find.text('خصم الكوبون: ‎9.80 ₪'), findsOneWidget);
  });

  testWidgets('plan sales closed: a guest without a plan sees no plans chip',
      (WidgetTester tester) async {
    await _pump(tester, snap: snapshot(), planSales: false);
    expect(find.text('خطط وعروض'), findsNothing);
  });

  testWidgets('plan sales closed: a member still sees their plates',
      (WidgetTester tester) async {
    await _pump(tester, snap: snapshot(credits: 3), planSales: false);
    expect(find.textContaining('بقي لك'), findsOneWidget);
  });

  testWidgets('a guest who can invite sees the chip, and it opens the card',
      (WidgetTester tester) async {
    final FakeOffers gateway = FakeOffers(snap: snapshot())
      ..referralAnswer = const ReferralOpen(
        code: 'MZ-4K7Q2X',
        friend: Money(1500),
        reward: Money(1500),
        rewardsEarned: 0,
      );
    await _pump(tester, gateway: gateway, planSales: false);
    expect(find.text('ادعُ صديقًا'), findsOneWidget);
    await tester.tap(find.text('ادعُ صديقًا'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(InviteScreen), findsOneWidget);
    expect(find.text('MZ-4K7Q2X'), findsOneWidget);
  });

  testWidgets('no invite chip while the code is closed (no finished order)',
      (WidgetTester tester) async {
    final FakeOffers gateway = FakeOffers(snap: snapshot())
      ..referralAnswer =
          const ReferralClosed(ReferralWhy.noCompletedOrder);
    await _pump(tester, gateway: gateway, planSales: false);
    expect(find.text('ادعُ صديقًا'), findsNothing);
  });

  testWidgets('a guest with no proven phone never asks for a code',
      (WidgetTester tester) async {
    final FakeOffers gateway = FakeOffers(snap: snapshot(phoneVerified: false));
    await _pump(tester, gateway: gateway, planSales: false);
    expect(gateway.calls, isNot(contains('referral')));
  });

  group('ordering for two', () {
    const BundlePrices bundles =
        BundlePrices(duo: Money(8900), family: Money(17500));
    Finder add() => find.byKey(const ValueKey<String>('cart.add'));
    Finder row(int i) => find.byKey(ValueKey<String>('cart.row.$i'));
    Finder cartLine() => find.byKey(const ValueKey<String>('home.cart'));

    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets(
        'add a plate: the sheet closes, home keeps the cart, and the next '
        'order holds both', (WidgetTester tester) async {
      final OffersController c = await _pump(
        tester,
        snap: snapshot(bundles: bundles),
        planSales: false,
      );
      expect(cartLine(), findsNothing);
      await tester.tap(_wellStarting('اطلب الآن'));
      await settle(tester);
      await tester.tap(add());
      await settle(tester);

      // Back on home, with a cue that one plate is already in the order.
      expect(cartLine(), findsOneWidget);
      expect(find.textContaining('طبق واحد'), findsWidgets);

      await tester.tap(_wellStarting('اطلب الآن'));
      await settle(tester);
      expect(row(0), findsOneWidget);
      expect(row(1), findsOneWidget);
      expect(find.text('سعر الطبقين'), findsOneWidget);
      await _finish(tester, c);
    });

    testWidgets('emptying the cart in the sheet clears it on home too',
        (WidgetTester tester) async {
      final OffersController c = await _pump(
        tester,
        snap: snapshot(bundles: bundles),
        planSales: false,
      );
      await tester.tap(_wellStarting('اطلب الآن'));
      await settle(tester);
      await tester.tap(add());
      await settle(tester);
      await tester.tap(_wellStarting('اطلب الآن'));
      await settle(tester);
      // Two rows; take both out.
      for (int i = 0; i < 2; i++) {
        await tester.tap(
          find
              .byWidgetPredicate(
                (Widget w) =>
                    w is TactileFeedbackWell &&
                    (w.semanticLabel?.startsWith('احذف') ?? false),
              )
              .first,
        );
        await settle(tester);
      }
      expect(find.byType(CheckoutSheet), findsNothing);
      expect(cartLine(), findsNothing);
      await _finish(tester, c);
    });

    testWidgets('a kiosk (one plate per customer) has no way to add',
        (WidgetTester tester) async {
      final OffersController c = await _pump(
        tester,
        snap: snapshot(bundles: bundles),
        planSales: false,
        multiPlate: false,
      );
      await tester.tap(_wellStarting('اطلب الآن'));
      await settle(tester);
      expect(find.byType(CheckoutSheet), findsOneWidget);
      expect(add(), findsNothing);
      await _finish(tester, c);
    });
  });

  group('menu lock', () {
    test('a held-back component reads as "opens soon", not sold out', () {
      final String id = MawzoonCatalog.grilledSalmon.id;
      final MenuAvailability closed =
          MenuAvailability.everything.withUnreleased(<String>{id});
      expect(closed.canOrder(id), isFalse);
      expect(
        (closed.statusOf(id) as SoldOut).reason,
        SoldOutReason.notReleased,
      );
      expect(closed.canOrder(MawzoonCatalog.steamedBasmati.id), isTrue);
    });

    test('a real sell-out keeps its own reason', () {
      final String id = MawzoonCatalog.grilledSalmon.id;
      final MenuAvailability base = MenuAvailability(<String, StockStatus>{
        id: const SoldOut(
          reason: SoldOutReason.takenOff,
          portionsRemaining: 0,
        ),
      });
      expect(
        (base.withUnreleased(<String>{id}).statusOf(id) as SoldOut).reason,
        SoldOutReason.takenOff,
      );
    });

    test('nothing held back changes nothing', () {
      expect(
        MenuAvailability.everything.withUnreleased(const <String>{}),
        MenuAvailability.everything,
      );
    });
  });
}
