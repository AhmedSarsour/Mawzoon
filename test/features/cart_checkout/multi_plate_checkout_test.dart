import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_placement.dart';
import 'package:mawzoon/features/cart_checkout/presentation/checkout_sheet.dart';
import 'package:mawzoon/features/cart_checkout/presentation/order_gateway_scope.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/offers_scope.dart';
import 'package:mawzoon/features/curated_menu/domain/signature_match.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';
import 'package:mawzoon/ui_primitives/text/mawzoon_text.dart';
import 'package:mawzoon/ui_primitives/motion/motion.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

import '../offers/offers_fakes.dart';

final PlateSelection _chicken = PlateSelection.empty
    .select(MawzoonCatalog.herbGrilledBreast)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);

/// Salmon carries a 6 ₪ upgrade (4900 + 600).
final PlateSelection _salmon = PlateSelection.empty
    .select(MawzoonCatalog.grilledSalmon)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);

/// What the server sends in `my_offers().bundles` today.
const BundlePrices _bundles =
    BundlePrices(duo: Money(8900), family: Money(17500));

final class _Orders implements OrderGateway {
  final List<OrderDraft> drafts = <OrderDraft>[];

  @override
  Future<PlaceOrderOutcome> place(
    OrderDraft draft, {
    required String idempotencyKey,
  }) async {
    drafts.add(draft);
    return const OrderPlaced(
      orderId: 'id-1',
      orderNumber: 7,
      total: Money(9500),
      discount: Money(900),
      discountSource: DiscountSource.bundle,
    );
  }
}

Finder get _place => find.byWidgetPredicate(
      (Widget w) =>
          w is TactileFeedbackWell && w.semanticLabel == 'تأكيد الطلب',
    );

Finder get _add => find.byKey(const ValueKey<String>('cart.add'));
Finder get _hint => find.byKey(const ValueKey<String>('cart.hint'));
Finder _row(int i) => find.byKey(ValueKey<String>('cart.row.$i'));
Finder _remove(String name) => find.byWidgetPredicate(
      (Widget w) => w is TactileFeedbackWell && w.semanticLabel == 'احذف $name',
    );

void main() {
  late _Orders orders;
  late FakeOffers gateway;
  CheckoutResult? result;

  Future<void> open(
    WidgetTester tester, {
    required List<PlateSelection> plates,
    OffersSnapshot? snap,
    bool allowAddPlate = true,
    CouponCheck? coupon,
  }) async {
    orders = _Orders();
    gateway = FakeOffers(snap: snap, coupon: coupon);
    result = null;
    final OffersController controller = controllerFor(gateway);
    await controller.load();
    await phoneSurface(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(fonts: fonts),
        locale: const Locale('ar'),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        builder: (BuildContext context, Widget? app) => OrderGatewayScope(
          gateway: orders,
          child: OffersScope(controller: controller, child: app!),
        ),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showCheckoutSheet(
                    context,
                    plates: plates,
                    phone: '+972501234567',
                    offerDelivery: false,
                    offerCard: false,
                    allowAddPlate: allowAddPlate,
                  );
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

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('two plates', () {
    testWidgets('a row per plate, Duo named, and the total is the server\'s',
        (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_salmon, _chicken],
        snap: snapshot(bundles: _bundles),
      );
      expect(_row(0), findsOneWidget);
      expect(_row(1), findsOneWidget);
      expect(find.text('55.00 ₪'), findsWidgets, reason: 'salmon: 49 + 6');
      expect(find.text('49.00 ₪'), findsWidgets);
      expect(find.text('سعر الطبقين'), findsOneWidget);
      // 104.00 - 9.00, the figure mockup frame 7 shows.
      expect(find.text('95.00 ₪'), findsWidgets);
    });

    testWidgets('without the offers snapshot there is no bundle in the preview',
        (WidgetTester tester) async {
      await open(tester, plates: <PlateSelection>[_salmon, _chicken]);
      expect(find.text('سعر الطبقين'), findsNothing);
      expect(find.text('104.00 ₪'), findsWidgets);
    });

    testWidgets('four plates are priced as a Family, and say so',
        (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_chicken, _chicken, _chicken, _chicken],
        snap: snapshot(bundles: _bundles),
      );
      expect(find.text('سعر العائلة'), findsOneWidget);
      // 196 - 21.
      expect(find.text('175.00 ₪'), findsWidgets);
      expect(_add, findsNothing, reason: 'the cart is full');
      expect(find.textContaining('الحد الأقصى'), findsOneWidget);
    });

    testWidgets('removing one leaves one; the discount goes with it',
        (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_salmon, _chicken],
        snap: snapshot(bundles: _bundles),
      );
      await tester.tap(_remove('سلمون مشوي'));
      await settle(tester);
      expect(_row(1), findsNothing);
      expect(find.text('سعر الطبقين'), findsNothing);
      expect(find.text('49.00 ₪'), findsWidgets);
    });

    testWidgets('removing the last plate closes the sheet, nothing to order',
        (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_salmon, _chicken],
        snap: snapshot(bundles: _bundles),
      );
      await tester.tap(_remove('سلمون مشوي'));
      await settle(tester);
      // One row is left and it still has its remove button.
      await tester.tap(
        _remove(
          signaturePlateFor(_chicken)?.name.ar ??
              MawzoonCatalog.herbGrilledBreast.name.ar,
        ),
      );
      await settle(tester);
      expect(find.byType(CheckoutSheet), findsNothing);
      expect(result?.emptied, isTrue);
      expect(orders.drafts, isEmpty);
    });

    testWidgets('placing sends every plate', (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_salmon, _chicken],
        snap: snapshot(bundles: _bundles),
      );
      await tester.tap(_place);
      await settle(tester);
      expect(orders.drafts.single.plates, <PlateSelection>[_salmon, _chicken]);
      expect(result?.placed?.total, const Money(9500));
    });
  });

  group('add a plate', () {
    testWidgets('one plate: a quiet link and the Duo price under it',
        (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_chicken],
        snap: snapshot(bundles: _bundles),
      );
      expect(_add, findsOneWidget);
      final String hint = tester.widget<MawzoonText>(_hint).data;
      expect(hint, contains('الطبقان بـ'));
      expect(hint, contains('89 ₪'));
      expect(hint, contains('98 ₪'));
    });

    testWidgets('no bundle prices: the link stays, the hint is silent',
        (WidgetTester tester) async {
      await open(tester, plates: <PlateSelection>[_chicken]);
      expect(_add, findsOneWidget);
      expect(_hint, findsNothing);
    });

    testWidgets('a kiosk (one plate per customer) has no link at all',
        (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_chicken],
        snap: snapshot(bundles: _bundles),
        allowAddPlate: false,
      );
      expect(_add, findsNothing);
      expect(_hint, findsNothing);
    });

    testWidgets('tapping it hands the plates back for the builder',
        (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_chicken],
        snap: snapshot(bundles: _bundles),
      );
      await tester.tap(_add);
      await settle(tester);
      expect(find.byType(CheckoutSheet), findsNothing);
      expect(result?.addPlate, isTrue);
      expect(result?.draft.plates, <PlateSelection>[_chicken]);
      expect(orders.drafts, isEmpty, reason: 'nothing was placed');
    });
  });

  group('reward chip', () {
    final OfferReward reward = OfferReward(
      code: 'RW-7KQ2M9XA',
      value: const Money(1500),
      endsAt: serverNow.add(const Duration(days: 52)),
    );
    const CouponAccepted accepted = CouponAccepted(
      CouponTerms(kind: CouponKind.fixed, value: 1500),
    );

    testWidgets('one tap puts the code in the coupon field and checks it',
        (WidgetTester tester) async {
      await open(
        tester,
        plates: <PlateSelection>[_chicken],
        snap: snapshot(rewards: <OfferReward>[reward]),
        coupon: accepted,
      );
      final Finder chip = find.byKey(const ValueKey<String>('reward.chip'));
      expect(chip, findsOneWidget);
      expect(find.textContaining('تنتهي بعد 52 يومًا'), findsOneWidget);
      await tester.tap(chip);
      await settle(tester);
      expect(gateway.checked, <String>['RW-7KQ2M9XA']);
      expect(find.text('RW-7KQ2M9XA'), findsWidgets);
      expect(
        find.byKey(const ValueKey<String>('reward.chip')),
        findsNothing,
        reason: 'applied: the chip steps aside',
      );
    });

    testWidgets('no reward, no chip', (WidgetTester tester) async {
      await open(tester, plates: <PlateSelection>[_chicken], snap: snapshot());
      expect(find.byKey(const ValueKey<String>('reward.chip')), findsNothing);
    });
  });
}
