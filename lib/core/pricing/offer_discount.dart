import 'money.dart';

/// Where an order's discount came from. The names are the server's
/// `orders.discount_source` values.
enum DiscountSource {
  /// No discount.
  none,

  /// The monthly card's percentage.
  member,

  /// A typed coupon.
  coupon,

  /// Prepaid plates from a plan or pack, one per plate covered.
  credit,

  /// The Duo/Family price for ordering several plates at once.
  bundle,
}

/// Duo and Family prices, from the server's `offer_settings` row.
final class BundlePrices {
  /// Creates the prices.
  const BundlePrices({required this.duo, required this.family});

  /// What 2 base plates cost together.
  final Money duo;

  /// What 4 base plates cost together.
  final Money family;

  /// What [plates] plates save over the base price: a Family per 4, then a Duo per
  /// remaining 2. A price above the plates it replaces saves nothing.
  Money savingFor(int plates, Money basePlate) {
    Money saved(Money together, int count) {
      final Money gap = basePlate * count - together;
      return gap > Money.zero ? gap : Money.zero;
    }

    return saved(family, 4) * (plates ~/ 4) + saved(duo, 2) * ((plates % 4) ~/ 2);
  }
}

/// How a coupon takes money off.
enum CouponKind {
  /// [CouponTerms.value] is basis points (2000 = 20%).
  percent,

  /// [CouponTerms.value] is agorot.
  fixed,
}

/// The parts of a coupon that decide its value.
final class CouponTerms {
  /// Creates the terms.
  const CouponTerms({
    required this.kind,
    required this.value,
    this.minimumPlate = Money.zero,
  });

  /// How [value] is read.
  final CouponKind kind;

  /// Basis points or agorot, by [kind].
  final int value;

  /// The order's plates must cost at least this for the coupon to count.
  final Money minimumPlate;
}

/// The discount an order gets.
final class OfferDiscount {
  /// Creates a discount.
  const OfferDiscount(this.amount, this.source, {this.creditPlates = 0});

  /// No discount.
  static const OfferDiscount none =
      OfferDiscount(Money.zero, DiscountSource.none);

  /// How much comes off the plate.
  final Money amount;

  /// What gave it.
  final DiscountSource source;

  /// Prepaid plates it spends; 0 unless [source] is [DiscountSource.credit].
  final int creditPlates;

  @override
  bool operator ==(Object other) =>
      other is OfferDiscount &&
      other.amount == amount &&
      other.source == source &&
      other.creditPlates == creditPlates;

  @override
  int get hashCode => Object.hash(amount, source, creditPlates);

  @override
  String toString() =>
      'OfferDiscount($amount, ${source.name}, plates: $creditPlates)';
}

/// A percentage of [amount], rounded half up, in whole agorot.
Money percentOf(Money amount, int basisPoints) =>
    Money((2 * amount.minorUnits * basisPoints + 10000) ~/ 20000);

/// The one discount an order gets: the largest available, never more than the
/// plates' subtotal, and never touching delivery. On a tie the cheapest thing to
/// give up wins (bundle, card, coupon, then prepaid plates), so nothing is spent
/// for free. Prepaid plates cover the base price of the [credits] dearest plates.
///
/// Mirrored by `private.best_order_discount`; module14b_offer_parity.sql checks
/// both agree. Sorting at most 10 plates: O(n log n) time, O(n) space.
OfferDiscount bestOrderDiscount({
  required List<Money> plates,
  required Money basePlate,
  int credits = 0,
  int memberBasisPoints = 0,
  CouponTerms? coupon,
  BundlePrices? bundles,
}) {
  final Money subtotal = plates.fold(Money.zero, (Money a, Money b) => a + b);
  OfferDiscount best = OfferDiscount.none;
  void consider(Money amount, DiscountSource source, [int creditPlates = 0]) {
    final Money capped = amount > subtotal ? subtotal : amount;
    if (capped > best.amount) {
      best = OfferDiscount(capped, source, creditPlates: creditPlates);
    }
  }

  if (bundles != null) {
    consider(
      bundles.savingFor(plates.length, basePlate),
      DiscountSource.bundle,
    );
  }
  if (memberBasisPoints > 0) {
    consider(percentOf(subtotal, memberBasisPoints), DiscountSource.member);
  }
  if (coupon != null && !(subtotal < coupon.minimumPlate)) {
    consider(
      switch (coupon.kind) {
        CouponKind.percent => percentOf(subtotal, coupon.value),
        CouponKind.fixed => Money(coupon.value),
      },
      DiscountSource.coupon,
    );
  }
  final int k = credits.clamp(0, plates.length);
  if (k > 0) {
    final List<Money> dearest = <Money>[...plates]
      ..sort((Money a, Money b) => b.minorUnits.compareTo(a.minorUnits));
    consider(
      dearest
          .take(k)
          .map((Money p) => p > basePlate ? basePlate : p)
          .fold(Money.zero, (Money a, Money b) => a + b),
      DiscountSource.credit,
      k,
    );
  }
  return best;
}

/// [bestOrderDiscount] for one plate. Mirrored by `private.best_discount`.
OfferDiscount bestDiscount({
  required Money plate,
  required Money basePlate,
  bool hasCredit = false,
  int memberBasisPoints = 0,
  CouponTerms? coupon,
}) =>
    bestOrderDiscount(
      plates: <Money>[plate],
      basePlate: basePlate,
      credits: hasCredit ? 1 : 0,
      memberBasisPoints: memberBasisPoints,
      coupon: coupon,
    );
