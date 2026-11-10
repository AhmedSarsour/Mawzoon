import '../../../core/pricing/money.dart';
import '../../../core/pricing/offer_discount.dart';
import '../../cart_checkout/domain/order_draft.dart';
import 'offers.dart';

/// The server's clock, kept ticking on the phone without trusting the phone's.
///
/// Anchors on [serverNow] and adds a stopwatch, which counts elapsed ticks and
/// ignores the wall clock. Changing the phone's date therefore moves nothing:
/// drops and pauses are compared on this, never on `DateTime.now()`.
final class ServerClock {
  /// Anchors at [serverNow]; [elapsed] is injectable for tests.
  ServerClock(this.serverNow, {Duration Function()? elapsed})
      : _elapsed = elapsed ?? _stopwatchSince();

  /// The server's time when this was anchored.
  final DateTime serverNow;

  final Duration Function() _elapsed;

  static Duration Function() _stopwatchSince() {
    final Stopwatch watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  /// The server's time now.
  DateTime now() => serverNow.add(_elapsed());
}

/// When a drop opens to a guest whose plan gives [earlyAccessHours].
DateTime opensFor(DishDrop drop, int earlyAccessHours) =>
    drop.publicFrom.subtract(Duration(hours: earlyAccessHours));

/// Dishes this guest can't order yet at [now] (server time): not public, and
/// not early enough for their plan. O(drops).
Set<String> lockedItemIds(
  List<DishDrop> drops, {
  required int earlyAccessHours,
  required DateTime now,
}) =>
    <String>{
      for (final DishDrop d in drops)
        if (d.publicFrom.isAfter(now) &&
            opensFor(d, earlyAccessHours).isAfter(now))
          d.itemId,
    };

/// Dishes a member can order now that everyone else can't. Empty without
/// early access: for a guest with none, "open to me" means "public".
List<DishDrop> earlyAccessNow(
  List<DishDrop> drops, {
  required int earlyAccessHours,
  required DateTime now,
}) =>
    earlyAccessHours <= 0
        ? const <DishDrop>[]
        : <DishDrop>[
            for (final DishDrop d in drops)
              if (d.publicFrom.isAfter(now) &&
                  !opensFor(d, earlyAccessHours).isAfter(now))
                d,
          ];

/// The next moment a drop changes state for this guest, or null. The
/// controller sleeps until then, so a dish unlocks without a refresh.
DateTime? nextDropBoundary(
  List<DishDrop> drops, {
  required int earlyAccessHours,
  required DateTime now,
}) {
  DateTime? next;
  void consider(DateTime at) {
    if (at.isAfter(now) && (next == null || at.isBefore(next!))) next = at;
  }

  for (final DishDrop d in drops) {
    consider(opensFor(d, earlyAccessHours));
    consider(d.publicFrom);
  }
  return next;
}

/// Whether the sale the guest was waiting on has landed. A pack adds plates; a
/// plan adds a membership, or extends the same plan's end date.
bool joinCompleted({
  required OffersSnapshot before,
  required OffersSnapshot after,
  required OfferPlan plan,
}) {
  if (plan.isPack) return after.credits > before.credits;
  final OfferMembership? now = after.membership;
  if (now == null || now.planCode != plan.code) return false;
  final OfferMembership? was = before.membership;
  return was == null ||
      was.planCode != plan.code ||
      now.periodEnd.isAfter(was.periodEnd);
}

/// What the sheet shows before the server answers. A preview only: the server
/// re-prices every order and its answer is what the receipt shows.
final class OrderPreview {
  /// Creates a preview.
  const OrderPreview({
    required this.discount,
    required this.total,
    required this.tax,
  });

  /// What comes off the plate.
  final OfferDiscount discount;

  /// What the guest would pay.
  final Money total;

  /// The VAT inside [total], on the discounted amount.
  final Money tax;
}

/// Prices [draft] with the best discount among Duo/Family, the card, [coupon]
/// and prepaid plates. Delivery is never discounted. Same maths as
/// `place_order`; without [offers] there is no bundle and no plate in the
/// preview (the server still applies them, and its total is the receipt's).
OrderPreview previewOrder(
  OrderDraft draft, {
  OffersSnapshot? offers,
  CouponTerms? coupon,
}) {
  final PriceBreakdown price = draft.price;
  final OfferDiscount discount = bestOrderDiscount(
    plates: draft.platePrices,
    basePlate: PriceBreakdown.basePlatePrice,
    credits: draft.useCredit ? offers?.credits ?? 0 : 0,
    memberBasisPoints: offers?.memberBasisPoints ?? 0,
    coupon: draft.couponCode == null ? null : coupon,
    bundles: offers?.bundles,
  );
  final Money total = price.total - discount.amount;
  return OrderPreview(
    discount: discount,
    total: total,
    tax: total.includedTax(PriceBreakdown.vatBasisPoints),
  );
}
