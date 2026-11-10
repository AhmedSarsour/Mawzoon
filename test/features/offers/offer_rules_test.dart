import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/cart_checkout/domain/delivery_address.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/offers/domain/offer_rules.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';

import 'offers_fakes.dart';

final PlateSelection _plain = PlateSelection.empty
    .select(MawzoonCatalog.herbGrilledBreast)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);

OrderDraft _multi(
  List<PlateSelection> plates, {
  String? coupon,
  bool useCredit = true,
  FulfilmentMode mode = FulfilmentMode.pickup,
}) =>
    OrderDraft(
      plates: plates,
      mode: mode,
      payment: PaymentMethod.counter,
      couponCode: coupon,
      useCredit: useCredit,
    );

const BundlePrices _bundles =
    BundlePrices(duo: Money(8900), family: Money(17500));

OrderDraft _draft({
  PlateSelection? selection,
  FulfilmentMode mode = FulfilmentMode.pickup,
  String? coupon,
  bool useCredit = true,
}) =>
    OrderDraft(
      plates: <PlateSelection>[selection ?? _plain],
      mode: mode,
      payment: PaymentMethod.counter,
      couponCode: coupon,
      useCredit: useCredit,
    );

void main() {
  group('ServerClock', () {
    test('moves by elapsed time only, never by the phone clock', () {
      Duration elapsed = Duration.zero;
      final ServerClock clock =
          ServerClock(DateTime.utc(2026, 11, 1, 12), elapsed: () => elapsed);
      expect(clock.now(), DateTime.utc(2026, 11, 1, 12));
      elapsed = const Duration(hours: 3);
      expect(clock.now(), DateTime.utc(2026, 11, 1, 15));
    });
  });

  group('drops', () {
    final DateTime now = DateTime.utc(2026, 11, 1, 12);
    final DishDrop soon = DishDrop(
      itemId: 'kofta',
      publicFrom: now.add(const Duration(hours: 30)),
      openToMe: false,
    );
    final DishDrop later = DishDrop(
      itemId: 'steak',
      publicFrom: now.add(const Duration(hours: 100)),
      openToMe: false,
    );
    final DishDrop past = DishDrop(
      itemId: 'old',
      publicFrom: now.subtract(const Duration(hours: 1)),
      openToMe: true,
    );

    test('a guest with no early access is locked until the public time', () {
      expect(
        lockedItemIds(
          <DishDrop>[soon, later, past],
          earlyAccessHours: 0,
          now: now,
        ),
        <String>{'kofta', 'steak'},
      );
    });

    test('early access opens a drop that many hours sooner', () {
      expect(
        lockedItemIds(<DishDrop>[soon, later], earlyAccessHours: 48, now: now),
        <String>{'steak'},
        reason: '30h away is inside a 48h window; 100h is not',
      );
    });

    test('earlyAccessNow lists only what members have and others do not', () {
      expect(
        earlyAccessNow(
          <DishDrop>[soon, later, past],
          earlyAccessHours: 48,
          now: now,
        ),
        <DishDrop>[soon],
      );
      expect(
        earlyAccessNow(<DishDrop>[soon], earlyAccessHours: 0, now: now),
        isEmpty,
        reason: 'no early access means no early-access card',
      );
    });

    test('the next boundary is the soonest unlock or public time', () {
      expect(
        nextDropBoundary(<DishDrop>[later], earlyAccessHours: 48, now: now),
        now.add(const Duration(hours: 52)),
        reason: 'steak opens to this member at 100h - 48h = 52h',
      );
      expect(
        nextDropBoundary(
          <DishDrop>[soon, later],
          earlyAccessHours: 48,
          now: now,
        ),
        now.add(const Duration(hours: 30)),
        reason: 'kofta is already open to this member; it goes public at 30h',
      );
      expect(
        nextDropBoundary(<DishDrop>[past], earlyAccessHours: 0, now: now),
        isNull,
      );
    });

    test('time passing on the server clock unlocks the dish', () {
      Duration elapsed = Duration.zero;
      final ServerClock clock = ServerClock(now, elapsed: () => elapsed);
      bool locked() =>
          lockedItemIds(<DishDrop>[soon], earlyAccessHours: 0, now: clock.now())
              .contains('kofta');
      expect(locked(), isTrue);
      elapsed = const Duration(hours: 31);
      expect(locked(), isFalse);
    });
  });

  group('joinCompleted', () {
    final OfferPlan plan = seededPlans[0];
    final OfferPlan pack = seededPlans[3];
    final DateTime end = serverNow.add(const Duration(days: 30));

    test('a new membership on the chosen plan completes the join', () {
      expect(
        joinCompleted(
          before: snapshot(),
          after: snapshot(
            membership: OfferMembership(
              planCode: 'plates_12',
              periodEnd: end,
              pausedUntil: null,
              pauseUsed: false,
            ),
          ),
          plan: plan,
        ),
        isTrue,
      );
    });

    test('a different plan, or no change, does not', () {
      final OffersSnapshot has = snapshot(
        membership: OfferMembership(
          planCode: 'plates_12',
          periodEnd: end,
          pausedUntil: null,
          pauseUsed: false,
        ),
      );
      expect(
        joinCompleted(before: snapshot(), after: has, plan: seededPlans[1]),
        isFalse,
      );
      expect(joinCompleted(before: has, after: has, plan: plan), isFalse);
    });

    test('buying the same plan again counts once the end date moves', () {
      OffersSnapshot withEnd(DateTime e) => snapshot(
            membership: OfferMembership(
              planCode: 'plates_12',
              periodEnd: e,
              pausedUntil: null,
              pauseUsed: false,
            ),
          );
      expect(
        joinCompleted(
          before: withEnd(end),
          after: withEnd(end.add(const Duration(days: 30))),
          plan: plan,
        ),
        isTrue,
      );
    });

    test('a pack counts when plates arrive', () {
      expect(
        joinCompleted(
          before: snapshot(credits: 2),
          after: snapshot(credits: 7),
          plan: pack,
        ),
        isTrue,
      );
      expect(
        joinCompleted(
          before: snapshot(credits: 2),
          after: snapshot(credits: 2),
          plan: pack,
        ),
        isFalse,
      );
    });
  });

  group('previewOrder', () {
    test('no offers, no discount: the plain price and its VAT', () {
      final OrderPreview p = previewOrder(_draft());
      expect(p.discount, OfferDiscount.none);
      expect(p.total, const Money(4900));
      expect(p.tax, const Money(747));
    });

    test('a plan plate covers the 49 base; surcharges are still paid', () {
      final PlateSelection salmon = PlateSelection.empty
          .select(MawzoonCatalog.grilledSalmon)
          .select(MawzoonCatalog.steamedBasmati)
          .select(MawzoonCatalog.charredGardenVeggies);
      final OrderPreview p =
          previewOrder(_draft(selection: salmon), offers: snapshot(credits: 3));
      expect(p.discount.source, DiscountSource.credit);
      expect(p.discount.amount, const Money(4900));
      expect(p.total, const Money(600), reason: 'salmon is +6 over the base');
    });

    test('delivery is never discounted', () {
      // A coupon bigger than the plate: it must stop at the plate (49) and
      // leave the 12 delivery fee, not eat into it.
      final OrderPreview p = previewOrder(
        _draft(mode: FulfilmentMode.delivery, coupon: 'BIG'),
        coupon: const CouponTerms(kind: CouponKind.fixed, value: 5000),
      );
      expect(p.discount.amount, const Money(4900));
      expect(p.total, PriceBreakdown.standardDeliveryFee);
    });

    test('VAT follows the discounted total', () {
      final OrderPreview p = previewOrder(
        _draft(coupon: 'TENOFF'),
        coupon: const CouponTerms(kind: CouponKind.percent, value: 1000),
      );
      expect(p.discount.amount, const Money(490));
      expect(p.total, const Money(4410));
      expect(p.tax, const Money(4410).includedTax(1800));
    });

    test('the best of card, coupon and plate wins; one discount only', () {
      final OrderPreview p = previewOrder(
        _draft(coupon: 'FIVE'),
        offers: snapshot(memberBasisPoints: 1000),
        coupon: const CouponTerms(kind: CouponKind.fixed, value: 500),
      );
      expect(p.discount.source, DiscountSource.coupon);
      expect(p.discount.amount, const Money(500));
    });

    test('a coupon is ignored until its terms are known', () {
      final OrderPreview p = previewOrder(_draft(coupon: 'MYSTERY'));
      expect(p.discount, OfferDiscount.none);
    });

    test('the guest can keep their plate by turning the plan off', () {
      final OrderPreview p = previewOrder(
        _draft(useCredit: false),
        offers: snapshot(credits: 5),
      );
      expect(p.discount, OfferDiscount.none);
      expect(p.total, const Money(4900));
    });

    test('a discount never takes the total below zero', () {
      final OrderPreview p = previewOrder(
        _draft(coupon: 'HUGE'),
        coupon: const CouponTerms(kind: CouponKind.fixed, value: 999999),
      );
      expect(p.total, Money.zero);
      expect(p.tax, Money.zero);
    });  });

  group('previewOrder with several plates', () {
    final PlateSelection salmon = PlateSelection.empty
        .select(MawzoonCatalog.grilledSalmon)
        .select(MawzoonCatalog.steamedBasmati)
        .select(MawzoonCatalog.charredGardenVeggies);

    test('two plates get the Duo price: 98 becomes 89 (frame 7)', () {
      final OrderPreview p = previewOrder(
        _multi(<PlateSelection>[_plain, _plain]),
        offers: snapshot(bundles: _bundles),
      );
      expect(p.discount.source, DiscountSource.bundle);
      expect(p.discount.amount, const Money(900));
      expect(p.total, const Money(8900));
      expect(p.tax, const Money(8900).includedTax(1800));
    });

    test('upgrades stay on top of the bundle: salmon + chicken is 95', () {
      final OrderPreview p = previewOrder(
        _multi(<PlateSelection>[salmon, _plain]),
        offers: snapshot(bundles: _bundles),
      );
      expect(p.total, const Money(9500));
    });

    test('four plates are a Family: 196 becomes 175', () {
      final OrderPreview p = previewOrder(
        _multi(<PlateSelection>[_plain, _plain, _plain, _plain]),
        offers: snapshot(bundles: _bundles),
      );
      expect(p.discount.amount, const Money(2100));
      expect(p.total, const Money(17500));
    });

    test('no offers snapshot: no bundle in the preview, full price', () {
      final OrderPreview p =
          previewOrder(_multi(<PlateSelection>[_plain, _plain]));
      expect(p.discount, OfferDiscount.none);
      expect(p.total, const Money(9800));
    });

    test('plan plates are counted: 3 left, 2 plates, both covered', () {
      final OrderPreview p = previewOrder(
        _multi(<PlateSelection>[_plain, _plain]),
        offers: snapshot(credits: 3, bundles: _bundles),
      );
      expect(p.discount.source, DiscountSource.credit);
      expect(p.discount.creditPlates, 2);
      expect(p.total, Money.zero);
    });

    test('1 plan plate left, 2 plates: it covers one (49) and beats Duo (9)',
        () {
      final OrderPreview p = previewOrder(
        _multi(<PlateSelection>[_plain, _plain]),
        offers: snapshot(credits: 1, bundles: _bundles),
      );
      expect(p.discount.source, DiscountSource.credit);
      expect(p.discount.creditPlates, 1);
      expect(p.total, const Money(4900));
    });

    test('turning the plan off leaves the bundle', () {
      final OrderPreview p = previewOrder(
        _multi(<PlateSelection>[_plain, _plain], useCredit: false),
        offers: snapshot(credits: 3, bundles: _bundles),
      );
      expect(p.discount.source, DiscountSource.bundle);
    });

    test('delivery is charged once, not per plate, and never discounted', () {
      final OrderPreview p = previewOrder(
        _multi(
          <PlateSelection>[_plain, _plain],
          mode: FulfilmentMode.delivery,
        ),
        offers: snapshot(bundles: _bundles),
      );
      expect(p.total, const Money(8900) + PriceBreakdown.standardDeliveryFee);
    });

    test('a coupon is checked against the plates together', () {
      final OrderPreview p = previewOrder(
        _multi(<PlateSelection>[_plain, _plain], coupon: 'TEN'),
        offers: snapshot(bundles: _bundles),
        coupon: const CouponTerms(kind: CouponKind.percent, value: 1000),
      );
      expect(p.discount.source, DiscountSource.coupon);
      expect(p.discount.amount, const Money(980));
    });

  });
}
