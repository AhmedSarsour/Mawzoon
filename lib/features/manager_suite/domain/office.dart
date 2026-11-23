import '../../../core/pricing/money.dart';
import 'offers_admin.dart' show AdminResult;

// The owner's office: numbers computed on the server (`office_*` functions).
// Pure models and arithmetic here; no client. Money is minor units (agorot).

/// The span the Today tab shows.
enum OfficeRange {
  /// This day.
  today,

  /// The last 7 days, today included.
  week,

  /// The last 30 days, today included.
  month;

  /// Days the span covers.
  int get days => switch (this) {
        OfficeRange.today => 1,
        OfficeRange.week => 7,
        OfficeRange.month => 30,
      };

  /// First and last day for a span ending on [today] (inclusive).
  (DateTime, DateTime) span(DateTime today) {
    final DateTime end = DateTime(today.year, today.month, today.day);
    return (DateTime(end.year, end.month, end.day - (days - 1)), end);
  }
}

/// `2026-11-10`, the way a SQL `date` argument is written.
String sqlDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// One span's headline numbers (`office_summary().current` / `.previous`).
final class OfficePeriod {
  /// Creates the numbers.
  const OfficePeriod({
    required this.collected,
    required this.collectedOrders,
    required this.unpaid,
    required this.unpaidOrders,
    required this.completedOrders,
    required this.customers,
    required this.returningCustomers,
    required this.newCustomers,
  });

  /// Money actually taken (paid orders, after discount).
  final Money collected;

  /// How many paid orders that is.
  final int collectedOrders;

  /// Accepted but not yet paid.
  final Money unpaid;

  /// How many orders that is.
  final int unpaidOrders;

  /// Orders handed over.
  final int completedOrders;

  /// Distinct customers in the span.
  final int customers;

  /// Those with 2 or more orders ever.
  final int returningCustomers;

  /// The rest.
  final int newCustomers;

  /// Average paid order, or null with none.
  Money? get averageOrder => collectedOrders == 0
      ? null
      : Money((collected.minorUnits / collectedOrders).round());

  /// Returning customers as a whole percent of customers, or null with none.
  int? get returningPercent =>
      customers == 0 ? null : (returningCustomers * 100 / customers).round();
}

/// A plate and how many were sold.
final class TopPlate {
  /// Creates a row.
  const TopPlate({required this.title, required this.plates});

  /// The plate's title as the kitchen read it.
  final String title;

  /// Plates sold.
  final int plates;
}

/// `office_summary()`'s answer.
final class OfficeSummary {
  /// Creates the summary.
  const OfficeSummary({
    required this.current,
    required this.previous,
    required this.byHour,
    required this.topPlates,
    required this.discounts,
    required this.cancelledOrders,
    required this.cancelled,
    required this.expiredOrders,
    required this.welcomeRedeemed,
    required this.welcomeGiven,
    required this.welcomeOrderedAgain,
  });

  /// The chosen span.
  final OfficePeriod current;

  /// The same span shifted back whole weeks.
  final OfficePeriod previous;

  /// Orders per hour of the day, 24 entries.
  final List<int> byHour;

  /// Best sellers, most first.
  final List<TopPlate> topPlates;

  /// Money given away, by source label (`welcome`, `stamp`, `bundle`, ...).
  final Map<String, Money> discounts;

  /// Orders people cancelled.
  final int cancelledOrders;

  /// What those orders were worth.
  final Money cancelled;

  /// Orders that ran out of time unpaid (not counted above).
  final int expiredOrders;

  /// Welcome gifts used.
  final int welcomeRedeemed;

  /// Their total value.
  final Money welcomeGiven;

  /// How many of those guests ordered again.
  final int welcomeOrderedAgain;

  /// All discounts together.
  Money get discountTotal =>
      discounts.values.fold(Money.zero, (Money a, Money b) => a + b);

  /// Share of welcome guests who came back, whole percent, or null with none.
  int? get welcomeAgainPercent => welcomeRedeemed == 0
      ? null
      : (welcomeOrderedAgain * 100 / welcomeRedeemed).round();
}

/// The hour with the most orders, or null when there were none (first wins a
/// tie). The chart labels only this one.
int? peakHour(List<int> byHour) {
  int? best;
  for (int h = 0; h < byHour.length; h++) {
    if (byHour[h] > 0 && (best == null || byHour[h] > byHour[best])) best = h;
  }
  return best;
}

/// How [now] compares with [before], as a whole percent, or null when there is
/// nothing to compare against (shown as "—", never "▲ ∞%").
int? changePercent(num now, num before) =>
    before == 0 ? null : ((now - before) * 100 / before).round();

/// `office_funnel()`: distinct people at each step.
final class OfficeFunnel {
  /// Creates the funnel.
  const OfficeFunnel({
    required this.appOpen,
    required this.plateViewed,
    required this.orderTapped,
    required this.orderPlaced,
    required this.oldestEventAt,
  });

  /// Opened the app.
  final int appOpen;

  /// Looked at a plate.
  final int plateViewed;

  /// Tapped order.
  final int orderTapped;

  /// Sent an order.
  final int orderPlaced;

  /// The oldest event the server still keeps (events live 90 days).
  final DateTime? oldestEventAt;

  /// The steps in order: key, people.
  List<(FunnelStep, int)> get steps => <(FunnelStep, int)>[
        (FunnelStep.appOpen, appOpen),
        (FunnelStep.plateViewed, plateViewed),
        (FunnelStep.orderTapped, orderTapped),
        (FunnelStep.orderPlaced, orderPlaced),
      ];

  /// The step where the most people were lost, as (from, to, lost), or null
  /// with nobody lost.
  (FunnelStep, FunnelStep, int)? get biggestDrop {
    (FunnelStep, FunnelStep, int)? worst;
    final List<(FunnelStep, int)> s = steps;
    for (int i = 1; i < s.length; i++) {
      final int lost = s[i - 1].$2 - s[i].$2;
      if (lost > 0 && (worst == null || lost > worst.$3)) {
        worst = (s[i - 1].$1, s[i].$1, lost);
      }
    }
    return worst;
  }
}

/// A funnel step.
enum FunnelStep {
  /// Opened the app.
  appOpen,

  /// Looked at a plate.
  plateViewed,

  /// Tapped order.
  orderTapped,

  /// Sent an order.
  orderPlaced,
}

/// A filter on the orders list.
enum OrderFilter {
  /// Everything.
  all,

  /// Being worked on.
  active,

  /// Waiting for payment.
  unpaid,

  /// Handed over.
  completed,

  /// Cancelled or expired.
  cancelled,
}

/// One line of the orders list.
final class OfficeOrderRow {
  /// Creates a row.
  const OfficeOrderRow({
    required this.id,
    required this.number,
    required this.createdAt,
    required this.status,
    required this.paid,
    required this.paymentMethod,
    required this.orderType,
    required this.plates,
    required this.total,
    required this.discount,
    required this.discountLabel,
    required this.customerName,
    required this.phoneTail,
    required this.customerOrders,
  });

  /// The server's id.
  final String id;

  /// The number called at the pass.
  final int number;

  /// When it was placed.
  final DateTime createdAt;

  /// `orders.status`.
  final String status;

  /// Money taken.
  final bool paid;

  /// `counter` / `card` / ...
  final String? paymentMethod;

  /// `PICKUP` / `DELIVERY`.
  final String? orderType;

  /// Plate count.
  final int plates;

  /// What was charged.
  final Money total;

  /// What was taken off.
  final Money discount;

  /// Source of the discount (`welcome`, `credit`, ...), or null.
  final String? discountLabel;

  /// The name typed at checkout, or null.
  final String? customerName;

  /// Last 2 digits only; the full number never leaves the server.
  final String? phoneTail;

  /// How many orders this customer has placed (counts cancelled ones out).
  final int customerOrders;

  /// A customer who has come before.
  bool get returning => customerOrders >= 2;
}

/// A page of the orders list.
final class OrdersPage {
  /// Creates a page.
  const OrdersPage({required this.rows, required this.nextBefore});

  /// Newest first.
  final List<OfficeOrderRow> rows;

  /// Pass back as `p_before_number` for the next page; null at the end.
  final int? nextBefore;
}

/// One thing that happened to an order.
final class OrderEvent {
  /// Creates an event.
  const OrderEvent({
    required this.kind,
    required this.toStatus,
    required this.at,
    required this.actorName,
    required this.byStaff,
  });

  /// `placed` / `status` / `paid`.
  final String kind;

  /// The status it moved to (for `status`).
  final String? toStatus;

  /// When.
  final DateTime at;

  /// Who did it, if known.
  final String? actorName;

  /// A staff member did it (not the guest or the system).
  final bool byStaff;
}

/// A payment taken for an order.
final class OrderPayment {
  /// Creates a payment.
  const OrderPayment({
    required this.method,
    required this.amount,
    required this.status,
    required this.staffName,
    required this.at,
  });

  /// How it was paid.
  final String method;

  /// How much.
  final Money amount;

  /// The payment's status.
  final String status;

  /// The cashier, if any.
  final String? staffName;

  /// When.
  final DateTime? at;
}

/// `office_order()`.
final class OfficeOrderDetail {
  /// Creates the detail.
  const OfficeOrderDetail({
    required this.row,
    required this.plateTitles,
    required this.events,
    required this.payments,
    required this.note,
  });

  /// The list-line fields.
  final OfficeOrderRow row;

  /// Each plate's title.
  final List<String> plateTitles;

  /// What happened, oldest first. Empty for orders before Module 15: show
  /// `row.createdAt` alone.
  final List<OrderEvent> events;

  /// Payments taken.
  final List<OrderPayment> payments;

  /// The guest's note.
  final String? note;
}

/// How the customers list is ordered.
enum CustomerSort {
  /// Most spent first.
  spend,

  /// Most recent first.
  recent,

  /// Nobody ordered for 30 days.
  away,
}

/// One customer (`office_customers`).
final class OfficeCustomer {
  /// Creates a customer.
  const OfficeCustomer({
    required this.hasPhone,
    required this.name,
    required this.phoneTail,
    required this.orders,
    required this.spent,
    required this.firstAt,
    required this.lastAt,
    required this.stamps,
    required this.stampTarget,
  });

  /// A verified phone (else an account that never confirmed one).
  final bool hasPhone;

  /// Name from the latest order, or null.
  final String? name;

  /// Last 2 digits.
  final String? phoneTail;

  /// Orders placed.
  final int orders;

  /// Total spent.
  final Money spent;

  /// First order.
  final DateTime? firstAt;

  /// Latest order.
  final DateTime? lastAt;

  /// Stamps on the card, or null with none.
  final int? stamps;

  /// The card's target.
  final int? stampTarget;
}

/// One row of the activity log.
final class ActivityRow {
  /// Creates a row.
  const ActivityRow({
    required this.id,
    required this.at,
    required this.actorName,
    required this.area,
    required this.action,
    required this.target,
    required this.changes,
  });

  /// Row id, for paging.
  final int id;

  /// When.
  final DateTime at;

  /// Who; null is the system (an expiry job).
  final String? actorName;

  /// `stock`, `prices`, `offers`, ...
  final String area;

  /// `insert`, `update`, `delete`, `count`, `delivery`, `write_off`, `cancel`.
  final String action;

  /// What it was done to.
  final String? target;

  /// Changed columns as column: (old, new).
  final Map<String, (Object?, Object?)> changes;
}

/// A page of the activity log.
final class ActivityPage {
  /// Creates a page.
  const ActivityPage({required this.rows, required this.nextBefore});

  /// Newest first.
  final List<ActivityRow> rows;

  /// Pass back as `p_before_id` for the next page; null at the end.
  final int? nextBefore;
}

/// The office's server calls. Each returns null when the server can't be
/// reached or refuses (a non-manager gets nothing).
abstract interface class OfficeGateway {
  /// Headline numbers for [from]..[to] and the same span a week earlier.
  Future<OfficeSummary?> summary(DateTime from, DateTime to);

  /// The app funnel for [from]..[to].
  Future<OfficeFunnel?> funnel(DateTime from, DateTime to);

  /// A page of orders. [search] is an order number or exactly 2 phone digits.
  Future<OrdersPage?> orders({
    required DateTime from,
    required DateTime to,
    OrderFilter filter = OrderFilter.all,
    String? search,
    int? before,
    int limit = 30,
  });

  /// One order in full.
  Future<OfficeOrderDetail?> order(String id);

  /// Customers, [limit] at a time.
  Future<List<OfficeCustomer>?> customers(
    CustomerSort sort, {
    int offset = 0,
    int limit = 50,
  });

  /// The activity log, optionally one [area].
  Future<ActivityPage?> activity({String? area, int? before, int limit = 50});
}

/// The deal values a manager tunes (`offer_settings`).
final class OfferSettings {
  /// Creates the settings.
  const OfferSettings({
    required this.duo,
    required this.family,
    required this.referralFriend,
    required this.referralReward,
    required this.welcome,
    required this.welcomeDays,
    required this.stampTarget,
    required this.stampSignupBonus,
    required this.stampRewardDays,
  });

  /// Two plates together.
  final Money duo;

  /// Four plates together.
  final Money family;

  /// What a friend's first order takes off.
  final Money referralFriend;

  /// What the inviter earns.
  final Money referralReward;

  /// The welcome gift; zero switches it off.
  final Money welcome;

  /// Welcome gift lifetime.
  final int welcomeDays;

  /// Stamps per free plate; zero switches stamps off for new cards.
  final int stampTarget;

  /// Stamps a new card starts with.
  final int stampSignupBonus;

  /// Free-plate lifetime.
  final int stampRewardDays;

  /// Why these values would be refused, or null. Mirrors the table's checks so
  /// a typo is caught before the round trip.
  String? get problem {
    if (welcomeDays < 1 || welcomeDays > 366) return 'welcome_days';
    if (stampRewardDays < 1 || stampRewardDays > 366)
      return 'stamp_reward_days';
    if (stampTarget < 0 || stampTarget > 50) return 'stamp_target';
    if (stampSignupBonus < 0) return 'stamp_signup_bonus';
    if (stampTarget != 0 && stampSignupBonus >= stampTarget) {
      return 'stamp_signup_bonus';
    }
    if (welcome.minorUnits < 0 ||
        duo.minorUnits < 0 ||
        family.minorUnits < 0 ||
        referralFriend.minorUnits < 0 ||
        referralReward.minorUnits < 0) {
      return 'amount';
    }
    return null;
  }

  /// Only the values that differ from [before], as `set_offer_settings`
  /// takes them (keys left out keep their value).
  Map<String, Object?> changesFrom(OfferSettings before) => <String, Object?>{
        if (duo != before.duo) 'duo_minor_units': duo.minorUnits,
        if (family != before.family) 'family_minor_units': family.minorUnits,
        if (referralFriend != before.referralFriend)
          'referral_friend_minor_units': referralFriend.minorUnits,
        if (referralReward != before.referralReward)
          'referral_reward_minor_units': referralReward.minorUnits,
        if (welcome != before.welcome)
          'welcome_minor_units': welcome.minorUnits,
        if (welcomeDays != before.welcomeDays) 'welcome_days': welcomeDays,
        if (stampTarget != before.stampTarget) 'stamp_target': stampTarget,
        if (stampSignupBonus != before.stampSignupBonus)
          'stamp_signup_bonus': stampSignupBonus,
        if (stampRewardDays != before.stampRewardDays)
          'stamp_reward_days': stampRewardDays,
      };
}

/// Reads and writes [OfferSettings].
abstract interface class OfferSettingsAdmin {
  /// The current values, or null if unreachable.
  Future<OfferSettings?> settings();

  /// Writes only [changes] (see [OfferSettings.changesFrom]).
  Future<AdminResult> saveSettings(Map<String, Object?> changes);
}
