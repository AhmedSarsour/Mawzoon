import '../../../core/pricing/money.dart';
import '../../../core/pricing/offer_discount.dart';

/// Where a guest's order stands, in the words the guest cares about.
///
/// [awaitingPayment] is the only stage in which the kitchen does NOT have the
/// order — guest copy for it must never say otherwise.
enum OrderStage {
  /// Placed, not paid: invisible to the cooks until the counter or card pays.
  awaitingPayment,

  /// Paid, waiting for a cook to start (`PENDING`, `ACCEPTED`).
  paid,

  /// On the line (`ASSEMBLING`).
  making,

  /// On the pass (`READY`).
  ready,

  /// Collected or delivered (`COMPLETED`).
  done,

  /// Cancelled by the guest, staff, or the expiry sweep.
  cancelled;

  /// Whether the guest still has something to do or wait for.
  bool get isOpen => this != done && this != cancelled;
}

/// Why a cancelled order was cancelled (`orders.cancel_reason`).
enum CancelReason {
  /// The guest cancelled it.
  guest,

  /// Staff cancelled it.
  staff,

  /// Nobody paid before the deadline.
  expired,
}

/// One plate on an order, as the receipt lists it.
final class TrackedPlate {
  /// Creates a plate line.
  const TrackedPlate({required this.title, required this.price});

  /// The plate, as the kitchen reads it.
  final String title;

  /// What the plate costs before any discount (`order_items.price_minor_units`).
  final Money price;
}

/// One order as its owner sees it. Read from the `orders` row.
final class TrackedOrder {
  /// Creates the view.
  const TrackedOrder({
    required this.id,
    required this.number,
    required this.stage,
    required this.total,
    this.dueAt,
    this.cancelReason,
    this.title = '',
    this.isDelivery = false,
    this.discount = Money.zero,
    this.discountSource = DiscountSource.none,
    this.plates = const <TrackedPlate>[],
    this.discountPlates = 0,
    this.redeemsStampReward = false,
  });

  /// The server's id.
  final String id;

  /// The number called at the pass.
  final int number;

  /// Where it stands.
  final OrderStage stage;

  /// What the server charged.
  final Money total;

  /// When an unpaid order expires (server clock), else null.
  final DateTime? dueAt;

  /// Set when [stage] is [OrderStage.cancelled].
  final CancelReason? cancelReason;

  /// The plate, as the kitchen reads it.
  final String title;

  /// Whether it goes out for delivery.
  final bool isDelivery;

  /// What the server took off; already inside [total].
  final Money discount;

  /// What gave [discount].
  final DiscountSource discountSource;

  /// Every plate on the order. Empty until the items are read; [title] is then
  /// all there is to show.
  final List<TrackedPlate> plates;

  /// Prepaid plates the order spent; 0 unless [discountSource] is credit.
  final int discountPlates;

  /// This order spent a stamp-card free plate, which earns no stamp. Known
  /// only to the phone that placed it; false when the order is reopened later.
  final bool redeemsStampReward;

  /// `M-<number>`.
  String get code => 'M-$number';

  /// This order with a different [stage] — the optimistic step after a cancel.
  TrackedOrder withStage(OrderStage next, {CancelReason? reason}) =>
      TrackedOrder(
        id: id,
        number: number,
        stage: next,
        total: total,
        dueAt: dueAt,
        cancelReason: reason ?? cancelReason,
        title: title,
        isDelivery: isDelivery,
        discount: discount,
        discountSource: discountSource,
        plates: plates,
        discountPlates: discountPlates,
        redeemsStampReward: redeemsStampReward,
      );
}

/// What happened when the guest tapped "cancel".
enum CancelResult {
  /// Cancelled; the portions are back on sale.
  cancelled,

  /// It was already cancelled (expired a moment ago, or a double tap).
  alreadyCancelled,

  /// Paid already: only staff can cancel now (`too_late_to_cancel`).
  tooLate,

  /// No answer: unknown whether it went through. Tapping again is safe.
  unreachable,
}

/// A guest's window onto their own orders.
abstract interface class OrderTracker {
  /// The order now, then again on every change. Emits null if it can't be
  /// read (not yours, or missing).
  Stream<TrackedOrder?> watch(String orderId);

  /// The guest's open order, if any — for reopening the app.
  Future<TrackedOrder?> openOrder();

  /// Cancels an unpaid order.
  Future<CancelResult> cancel(String orderId);
}

/// `19:45` — a wall-clock time in Western digits, in the phone's time zone.
String clockTime(DateTime at) {
  final DateTime local = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

/// How long ago, as a short label: `الآن` / `قبل 5 د` (en: `now` / `5 min ago`).
/// Abbreviated so Arabic needs no counted-noun agreement.
String ageLabel(Duration age, {required bool arabic}) {
  final int minutes = age.inMinutes < 0 ? 0 : age.inMinutes;
  if (minutes < 1) return arabic ? 'الآن' : 'now';
  return arabic ? 'قبل $minutes د' : '$minutes min ago';
}

/// `ينتهي بعد 7 د` (en: `expires in 7 min`); null when already past.
String? expiresInLabel(Duration left, {required bool arabic}) {
  if (left <= Duration.zero) return null;
  final int minutes = (left.inSeconds / 60).ceil();
  return arabic ? 'ينتهي بعد $minutes د' : 'expires in $minutes min';
}
