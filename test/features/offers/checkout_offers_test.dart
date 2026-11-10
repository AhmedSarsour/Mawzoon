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
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';
import 'package:mawzoon/ui_primitives/motion/motion.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

import 'offers_fakes.dart';

final PlateSelection _plate = PlateSelection.empty
    .select(MawzoonCatalog.herbGrilledBreast)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);

final class _Orders implements OrderGateway {
  _Orders(this._script);

  final List<PlaceOrderOutcome> _script;
  final List<OrderDraft> drafts = <OrderDraft>[];
  final List<String> keys = <String>[];

  @override
  Future<PlaceOrderOutcome> place(
    OrderDraft draft, {
    required String idempotencyKey,
  }) async {
    drafts.add(draft);
    keys.add(idempotencyKey);
    return _script.removeAt(0);
  }
}

const OrderPlaced _placed = OrderPlaced(
  orderId: 'id-1',
  orderNumber: 7,
  total: Money(3920),
  discount: Money(980),
  discountSource: DiscountSource.coupon,
);

Finder get _place => find.byWidgetPredicate(
      (Widget w) =>
          w is TactileFeedbackWell && w.semanticLabel == 'تأكيد الطلب',
    );

Finder get _couponField => find.byKey(const ValueKey<String>('coupon-field'));

void main() {
  late _Orders orders;
  late FakeOffers offers;
  late FakeVerifier verifier;
  CheckoutResult? result;

  Future<void> open(
    WidgetTester tester, {
    OffersSnapshot? snap,
    CouponCheck? coupon,
    List<PlaceOrderOutcome>? script,
    bool withOffers = true,
  }) async {
    orders = _Orders(script ?? <PlaceOrderOutcome>[_placed]);
    offers = FakeOffers(snap: snap, coupon: coupon);
    verifier = FakeVerifier();
    result = null;
    final OffersController controller = controllerFor(offers);
    if (withOffers) await controller.load();
    await phoneSurface(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(fonts: fonts),
        locale: const Locale('ar'),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        builder: (BuildContext context, Widget? app) => OrderGatewayScope(
          gateway: orders,
          child: withOffers
              ? OffersScope(
                  controller: controller,
                  verifier: verifier,
                  child: app!,
                )
              : app!,
        ),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showCheckoutSheet(
                    context,
                    plates: <PlateSelection>[_plate],
                    phone: '+972501234567',
                    offerDelivery: false,
                    offerCard: false,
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

  Future<void> pumpMore(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> applyCoupon(WidgetTester tester, String code) async {
    await tester.tap(find.text('عندك كوبون؟'));
    await pumpMore(tester);
    await tester.enterText(_couponField, code);
    await tester.tap(find.text('طبّق'));
    await pumpMore(tester);
  }

  Future<void> tapPlace(WidgetTester tester) async {
    await tester.tap(_place);
    await pumpMore(tester);
  }

  testWidgets(
      'no answer from the offers server: no offer UI, order at full '
      'price', (WidgetTester tester) async {
    await open(tester, snap: null);
    expect(find.text('عندك كوبون؟'), findsNothing);
    expect(find.text('49.00 ₪'), findsWidgets);

    await tapPlace(tester);
    expect(result, isNotNull, reason: 'offers never block ordering');
    expect(orders.drafts.single.couponCode, isNull);
  });

  testWidgets('no offers scope at all behaves exactly as before',
      (WidgetTester tester) async {
    await open(tester, withOffers: false);
    expect(find.text('عندك كوبون؟'), findsNothing);
    await tapPlace(tester);
    expect(result, isNotNull);
  });

  testWidgets('a good coupon shows its worth and the previewed total',
      (WidgetTester tester) async {
    await open(
      tester,
      snap: snapshot(),
      coupon: const CouponAccepted(
        CouponTerms(kind: CouponKind.percent, value: 2000),
      ),
    );
    await applyCoupon(tester, 'first20');

    expect(offers.checked, <String>['FIRST20'], reason: 'sent upper-cased');
    expect(find.textContaining('خصم'), findsWidgets);
    expect(find.text('-9.80 ₪'), findsOneWidget);
    expect(find.text('39.20 ₪'), findsWidgets, reason: 'the preview total');

    await tapPlace(tester);
    expect(orders.drafts.single.couponCode, 'FIRST20');
  });

  testWidgets(
      'every refusal gets its own line and the order stays at full '
      'price', (WidgetTester tester) async {
    await open(
      tester,
      snap: snapshot(),
      coupon: const CouponRefused(CouponRefusal.alreadyUsed),
    );
    await applyCoupon(tester, 'USED');

    expect(find.text('استخدمت هذا الكوبون من قبل'), findsOneWidget);
    expect(find.text('49.00 ₪'), findsWidgets);
    await tapPlace(tester);
    expect(orders.drafts.single.couponCode, isNull);
  });

  testWidgets('coupon check unreachable: says so and still lets them order',
      (WidgetTester tester) async {
    await open(tester, snap: snapshot(), coupon: null);
    await applyCoupon(tester, 'ANY');

    expect(find.textContaining('بالسعر الكامل'), findsOneWidget);
    await tapPlace(tester);
    expect(result, isNotNull);
  });

  testWidgets('an unverified phone is asked once, then the coupon is checked',
      (WidgetTester tester) async {
    await open(
      tester,
      snap: snapshot(phoneVerified: false),
      coupon: const CouponAccepted(
        CouponTerms(kind: CouponKind.fixed, value: 500),
      ),
    );
    await tester.tap(find.text('عندك كوبون؟'));
    await pumpMore(tester);
    await tester.enterText(_couponField, 'FIVE');
    await tester.tap(find.text('طبّق'));
    await pumpMore(tester);

    expect(find.text('أكّد رقم جوالك'), findsOneWidget);
    expect(offers.checked, isEmpty, reason: 'no check before proof');

    await tester.enterText(
      find.byKey(const ValueKey<String>('number-field')),
      '0501234567',
    );
    await tester.pump();
    await tester.tap(find.text('أرسل الرمز'));
    await pumpMore(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('code-field')),
      '123456',
    );
    await tester.pump(const Duration(milliseconds: 600));
    await pumpMore(tester);

    expect(offers.checked, <String>['FIVE']);
    expect(find.text('-5.00 ₪'), findsOneWidget);
  });

  testWidgets('closing the phone sheet leaves the guest at full price',
      (WidgetTester tester) async {
    await open(tester, snap: snapshot(phoneVerified: false));
    await tester.tap(find.text('عندك كوبون؟'));
    await pumpMore(tester);
    await tester.enterText(_couponField, 'FIVE');
    await tester.tap(find.text('طبّق'));
    await pumpMore(tester);
    await tester.tap(find.text('ليس الآن'));
    await pumpMore(tester);

    expect(offers.checked, isEmpty);
    await tapPlace(tester);
    expect(result, isNotNull);
    expect(orders.drafts.single.couponCode, isNull);
  });

  testWidgets(
      'the server refusing the coupon drops it, says why, and the '
      'next tap orders at full price with a fresh key',
      (WidgetTester tester) async {
    await open(
      tester,
      snap: snapshot(),
      coupon: const CouponAccepted(
        CouponTerms(kind: CouponKind.percent, value: 2000),
      ),
      script: <PlaceOrderOutcome>[
        const OrderRefused(
          RefusalReason.couponInvalid,
          couponRefusal: CouponRefusal.usedUp,
        ),
        _placed,
      ],
    );
    await applyCoupon(tester, 'GONE');
    await tapPlace(tester);

    expect(result, isNull, reason: 'the sheet stays open');
    expect(find.text('نفدت مرات استخدام هذا الكوبون'), findsOneWidget);
    expect(find.text('49.00 ₪'), findsWidgets);
    expect(
      tester.widget<TactileFeedbackWell>(_place).enabled,
      isTrue,
      reason: 'a refused coupon must not block the order',
    );

    await tapPlace(tester);
    expect(result, isNotNull);
    expect(orders.drafts.last.couponCode, isNull);
    expect(orders.keys[0], isNot(orders.keys[1]));
  });

  testWidgets('a plan plate shows as a line and covers the base price',
      (WidgetTester tester) async {
    await open(tester, snap: snapshot(credits: 3));
    expect(find.text('من خطتك: طبق واحد'), findsOneWidget);
    expect(find.text('-49.00 ₪'), findsOneWidget);
    expect(find.text('0.00 ₪'), findsWidgets, reason: 'previewed total');
  });

  testWidgets('the guest can keep the plate for later',
      (WidgetTester tester) async {
    await open(tester, snap: snapshot(credits: 3));
    await tester.tap(find.text('ادفع هذا الطبق بدون خطتي'));
    await pumpMore(tester);
    expect(find.text('من خطتك: طبق واحد'), findsNothing);
    expect(find.text('49.00 ₪'), findsWidgets);

    await tapPlace(tester);
    expect(orders.drafts.single.useCredit, isFalse);
  });
}
