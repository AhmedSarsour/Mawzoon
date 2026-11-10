import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';

void main() {
  const Money base = Money(4900);

  OfferDiscount best(
    int plate, {
    bool credit = false,
    int member = 0,
    CouponTerms? coupon,
  }) =>
      bestDiscount(
        plate: Money(plate),
        basePlate: base,
        hasCredit: credit,
        memberBasisPoints: member,
        coupon: coupon,
      );

  group('bestDiscount', () {
    test('nothing available: nothing off', () {
      expect(best(4900), OfferDiscount.none);
    });

    test('a credit covers the base only, so a surcharge is still paid', () {
      expect(
        best(5500, credit: true),
        const OfferDiscount(
          Money(4900),
          DiscountSource.credit,
          creditPlates: 1,
        ),
      );
    });

    test('the card takes its percent of the whole plate', () {
      expect(
        best(5500, member: 1000),
        const OfferDiscount(Money(550), DiscountSource.member),
      );
    });

    test('percent rounds half up, in whole agorot', () {
      expect(percentOf(const Money(4905), 1000), const Money(491));
      expect(percentOf(const Money(4904), 1000), const Money(490));
    });

    test('the largest wins, and only one applies', () {
      const CouponTerms twenty =
          CouponTerms(kind: CouponKind.percent, value: 2000);
      expect(best(4900, member: 1000, coupon: twenty).source,
          DiscountSource.coupon);
      expect(best(4900, credit: true, coupon: twenty).source,
          DiscountSource.credit);
      expect(best(4900, credit: true, coupon: twenty).amount, base);
    });

    test('a tie spends the cheapest thing to give up', () {
      const CouponTerms same = CouponTerms(kind: CouponKind.fixed, value: 490);
      expect(
          best(4900, member: 1000, coupon: same).source, DiscountSource.member);
      const CouponTerms whole =
          CouponTerms(kind: CouponKind.fixed, value: 4900);
      expect(best(4900, credit: true, coupon: whole).source,
          DiscountSource.coupon);
    });

    test('a discount never exceeds the plate', () {
      const CouponTerms huge =
          CouponTerms(kind: CouponKind.fixed, value: 99900);
      expect(best(4900, coupon: huge).amount, const Money(4900));
    });

    test('a coupon under its minimum counts for nothing', () {
      const CouponTerms big = CouponTerms(
        kind: CouponKind.fixed,
        value: 1000,
        minimumPlate: Money(5000),
      );
      expect(best(4900, coupon: big), OfferDiscount.none);
      expect(best(5000, coupon: big).amount, const Money(1000));
    });
  });

  group('bestOrderDiscount', () {
    const BundlePrices bundles =
        BundlePrices(duo: Money(8900), family: Money(17500));

    OfferDiscount order(
      List<int> plates, {
      int credits = 0,
      int member = 0,
      CouponTerms? coupon,
      BundlePrices? bundle = bundles,
    }) =>
        bestOrderDiscount(
          plates: <Money>[for (final int p in plates) Money(p)],
          basePlate: base,
          credits: credits,
          memberBasisPoints: member,
          coupon: coupon,
          bundles: bundle,
        );

    test('Duo for 2 and 3 plates, Family for 4', () {
      expect(order(<int>[4900]), OfferDiscount.none);
      expect(
        order(<int>[5500, 4900]),
        const OfferDiscount(Money(900), DiscountSource.bundle),
      );
      expect(order(<int>[4900, 4900, 4900]).amount, const Money(900));
      expect(order(<int>[4900, 4900, 4900, 4900]).amount, const Money(2100));
    });

    test('a bundle priced above its plates saves nothing', () {
      const BundlePrices dear =
          BundlePrices(duo: Money(9900), family: Money(19700));
      expect(order(<int>[4900, 4900], bundle: dear), OfferDiscount.none);
      // 6 plates: a Family saving 21, and a dear Duo that must not take 1 back.
      const BundlePrices dearDuo =
          BundlePrices(duo: Money(9900), family: Money(17500));
      expect(
        order(List<int>.filled(6, 4900), bundle: dearDuo).amount,
        const Money(2100),
      );
    });

    test('plates cover the base of the dearest plates, one each', () {
      expect(
        order(<int>[4900, 5500], credits: 1),
        const OfferDiscount(
          Money(4900),
          DiscountSource.credit,
          creditPlates: 1,
        ),
      );
      expect(
        order(<int>[4900, 5500], credits: 5),
        const OfferDiscount(
          Money(9800),
          DiscountSource.credit,
          creditPlates: 2,
        ),
      );
    });

    test('a cheap plate under the base costs only itself', () {
      expect(
        order(<int>[100, 5500], credits: 1, bundle: null).amount,
        const Money(4900),
      );
      expect(
        order(<int>[100, 5500], credits: 2, bundle: null).amount,
        const Money(5000),
      );
    });

    test('card and coupon take their share of the subtotal', () {
      expect(
        order(<int>[5500, 4900], member: 1000, bundle: null).amount,
        const Money(1040),
      );
      const CouponTerms min9000 = CouponTerms(
        kind: CouponKind.fixed,
        value: 1000,
        minimumPlate: Money(9000),
      );
      expect(order(<int>[4900], coupon: min9000), OfferDiscount.none);
      expect(
        order(<int>[4900, 4900], coupon: min9000).source,
        DiscountSource.coupon,
      );
    });

    test('a tie goes to the bundle, which costs nothing to give up', () {
      const CouponTerms nine = CouponTerms(kind: CouponKind.fixed, value: 900);
      expect(
        order(<int>[4900, 4900], coupon: nine).source,
        DiscountSource.bundle,
      );
    });

    test('never more than the plates', () {
      const CouponTerms huge =
          CouponTerms(kind: CouponKind.fixed, value: 99900);
      expect(order(<int>[4900, 4900], coupon: huge).amount, const Money(9800));
    });
  });
}
