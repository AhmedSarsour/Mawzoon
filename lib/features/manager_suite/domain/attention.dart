import '../../../core/menu/stock_status.dart';
import 'offers_admin.dart';

// The Today page's "needs attention" list: problems as items, worst first.
// Pure. A dish a manager took off, or one not released yet, is a decision,
// not a problem, so neither is flagged.

/// One thing a manager should act on.
sealed class AttentionItem {
  const AttentionItem();

  /// Lower sorts first.
  int get severity;
}

/// Dishes the count stopped selling, lowest stock first.
final class SoldOutAttention extends AttentionItem {
  /// Creates the item.
  const SoldOutAttention(this.componentIds);

  /// Menu component ids.
  final List<String> componentIds;

  @override
  int get severity => 0;
}

/// Orders accepted but not yet paid (`OfficePeriod.unpaidOrders`).
final class UnpaidAttention extends AttentionItem {
  /// Creates the item.
  const UnpaidAttention(this.orders);

  /// How many.
  final int orders;

  @override
  int get severity => 1;
}

/// Dishes still selling but running low, fewest portions first.
final class RunningLowAttention extends AttentionItem {
  /// Creates the item.
  const RunningLowAttention(this.components);

  /// (component id, portions left).
  final List<(String, int)> components;

  @override
  int get severity => 2;
}

/// An active coupon that ends soon.
final class CouponEndingAttention extends AttentionItem {
  /// Creates the item.
  const CouponEndingAttention({required this.code, required this.endsAt});

  /// The coupon's code.
  final String code;

  /// When it stops working.
  final DateTime endsAt;

  @override
  int get severity => 3;
}

/// Whether a stock problem the count found (not a manager's choice) exists.
/// Drives the inventory dot in the rail.
bool stockNeedsAttention(MenuAvailability availability) =>
    availability.needingAttention.any(
      (String id) => _countProblem(availability.statusOf(id)),
    );

bool _countProblem(StockStatus s) => switch (s) {
      RunningLow() => true,
      SoldOut(reason: SoldOutReason.belowSafetyBuffer) => true,
      SoldOut() => false,
      InStock() => false,
    };

/// The list, worst first, at most [cap] items.
///
/// Stock is grouped (one sold-out item, one low item) so a bad evening reads
/// as two lines, not twelve. O(n log n) in components + coupons, for the sorts.
List<AttentionItem> attentionItems({
  required DateTime now,
  required int cap,
  required int couponWarnDays,
  MenuAvailability? availability,
  int? unpaidOrders,
  List<AdminCoupon>? coupons,
}) {
  final List<AttentionItem> out = <AttentionItem>[];

  if (availability != null) {
    final List<(String, StockStatus)> problems = <(String, StockStatus)>[
      for (final String id in availability.needingAttention)
        if (_countProblem(availability.statusOf(id)))
          (id, availability.statusOf(id)),
    ]..sort(
        (a, b) {
          final int byLeft =
              a.$2.portionsRemaining.compareTo(b.$2.portionsRemaining);
          return byLeft != 0 ? byLeft : a.$1.compareTo(b.$1);
        },
      );
    final List<String> soldOut = <String>[
      for (final (String id, StockStatus s) in problems)
        if (s is SoldOut) id,
    ];
    final List<(String, int)> low = <(String, int)>[
      for (final (String id, StockStatus s) in problems)
        if (s is RunningLow) (id, s.portionsRemaining),
    ];
    if (soldOut.isNotEmpty) out.add(SoldOutAttention(soldOut));
    if (low.isNotEmpty) out.add(RunningLowAttention(low));
  }

  if (unpaidOrders != null && unpaidOrders > 0) {
    out.add(UnpaidAttention(unpaidOrders));
  }

  if (coupons != null) {
    final Duration window = Duration(days: couponWarnDays);
    final List<AdminCoupon> ending = <AdminCoupon>[
      for (final AdminCoupon c in coupons)
        if (c.active &&
            c.endsAt != null &&
            c.endsAt!.isAfter(now) &&
            c.endsAt!.difference(now) <= window)
          c,
    ]..sort((a, b) => a.endsAt!.compareTo(b.endsAt!));
    for (final AdminCoupon c in ending) {
      out.add(CouponEndingAttention(code: c.code, endsAt: c.endsAt!));
    }
  }

  // Stable: equal severities keep insertion order (coupons by end date).
  final List<AttentionItem> sorted = <AttentionItem>[
    for (int s = 0; s <= 3; s++)
      ...out.where((AttentionItem i) => i.severity == s),
  ];
  return sorted.take(cap < 0 ? 0 : cap).toList(growable: false);
}
