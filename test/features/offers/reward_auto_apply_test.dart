import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_placement.dart';
import 'package:mawzoon/features/cart_checkout/presentation/checkout_sheet.dart';
import 'package:mawzoon/features/cart_checkout/presentation/order_gateway_scope.dart';
import 'package:mawzoon/features/offers/domain/offer_rules.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/offers_scope.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

import 'offers_fakes.dart';

final PlateSelection _plate = PlateSelection.empty
    .select(MawzoonCatalog.herbGrilledBreast)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);

final class _Orders implements OrderGateway {
  final List<OrderDraft> drafts = <OrderDraft>[];

  @override
  Future<PlaceOrderOutcome> place(
    OrderDraft draft, {
    required String idempotencyKey,
  }) async {
    drafts.add(draft);
    return const OrderPlaced(
      orderId: 'id',
      orderNumber: 1,
      total: Money(3400),
      discount: Money(1500),
      discountSource: DiscountSource.coupon,
    );
  }
}

OfferReward _welcome({DateTime? ends}) => OfferReward(
      code: 'WL-AAAA',
      value: const Money(1500),
      endsAt: ends ?? DateTime.utc(2026, 12, 1),
      kind: RewardKind.welcome,
    );

const CouponCheck _fixed15 = CouponAccepted(
  CouponTerms(kind: CouponKind.fixed, value: 1500),
);

void main() {
  late _Orders orders;
  late FakeOffers offers;

  Future<void> open(
    WidgetTester tester, {
    required OffersSnapshot snap,
    int plates = 1,
  }) async {
    orders = _Orders();
    offers = FakeOffers(snap: snap, coupon: _fixed15);
    final controller = controllerFor(offers);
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
          child: OffersScope(
            controller: controller,
            verifier: FakeVerifier(),
            child: app!,
          ),
        ),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showCheckoutSheet(
                context,
                plates: <PlateSelection>[
                  for (int i = 0; i < plates; i++) _plate,
                ],
                phone: '+972501234567',
                offerDelivery: false,
                offerCard: false,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets(
      'a welcome reward goes in the coupon slot with no tap, and is '
      'named', (WidgetTester tester) async {
    await open(
      tester,
      snap: snapshot(
        rewards: <OfferReward>[_welcome()],
        loyalty: const LoyaltyCard(stamps: 5, target: 8, lifetime: 5),
      ),
    );
    expect(offers.checked, <String>['WL-AAAA']);
    expect(find.byKey(const ValueKey<String>('coupon.reward')), findsOneWidget);
    expect(find.text('هدية الترحيب'), findsWidgets);
    // The tap chip does not also show.
    expect(find.byKey(const ValueKey<String>('reward.chip')), findsNothing);
    // 1 plate, 5 of 8 -> this order makes it 6 of 8.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('checkout.stamp')),
        matching: find.textContaining('6'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('removing it sticks, and the tap chip comes back to undo',
      (WidgetTester tester) async {
    await open(tester, snap: snapshot(rewards: <OfferReward>[_welcome()]));
    await tester.tap(find.text('إزالة'));
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byKey(const ValueKey<String>('coupon.reward')), findsNothing);
    expect(offers.checked.length, 1, reason: 'not applied a second time');
    expect(find.byKey(const ValueKey<String>('reward.chip')), findsOneWidget);
  });

  testWidgets(
      'a referral reward is not auto-applied (the guest may be '
      'saving it)', (WidgetTester tester) async {
    await open(
      tester,
      snap: snapshot(
        rewards: <OfferReward>[
          const OfferReward(
            code: 'RW-1',
            value: Money(1500),
            endsAt: null,
          ),
        ],
      ),
    );
    expect(offers.checked, isEmpty);
    expect(find.byKey(const ValueKey<String>('reward.chip')), findsOneWidget);
  });

  test('auto reward: the one that runs out first, welcome or stamp only', () {
    final DateTime now = DateTime.utc(2026, 11, 1);
    final OffersSnapshot s = snapshot(
      rewards: <OfferReward>[
        OfferReward(
          code: 'ST',
          value: const Money(4900),
          endsAt: DateTime.utc(2027, 1, 1),
          kind: RewardKind.stamp,
        ),
        _welcome(ends: DateTime.utc(2026, 12, 1)),
        OfferReward(
          code: 'RW',
          value: const Money(9900),
          endsAt: DateTime.utc(2026, 11, 2),
        ),
      ],
    );
    expect(autoReward(s, now)!.code, 'WL-AAAA');
    expect(autoReward(s, DateTime.utc(2026, 12, 2))!.code, 'ST');
  });

  test('stamps earned: plan plates and the free plate earn nothing', () {
    expect(
      stampsEarned(plates: 4, creditPlates: 0, redeemsStampReward: false),
      4,
    );
    expect(
      stampsEarned(plates: 4, creditPlates: 1, redeemsStampReward: false),
      3,
    );
    expect(
      stampsEarned(plates: 1, creditPlates: 0, redeemsStampReward: true),
      0,
    );
    expect(
      stampsEarned(plates: 1, creditPlates: 1, redeemsStampReward: true),
      0,
    );
  });
}
