import '../../../core/pricing/money.dart';
import '../../../core/pricing/offer_discount.dart';

/// A coupon row as a manager edits it.
final class AdminCoupon {
  /// Creates a coupon.
  const AdminCoupon({
    required this.code,
    required this.kind,
    required this.value,
    this.firstOrderOnly = false,
    this.minPlate = Money.zero,
    this.maxRedemptions,
    this.perPhoneLimit = 1,
    this.startsAt,
    this.endsAt,
    this.active = true,
  });

  /// `FIRST20`: A-Z, 0-9, `_`, `-`, 3 to 24 characters.
  final String code;

  /// Percent or fixed.
  final CouponKind kind;

  /// Basis points (2000 = 20%) or agorot, by [kind].
  final int value;

  /// Only a guest's first order.
  final bool firstOrderOnly;

  /// The plate must cost at least this.
  final Money minPlate;

  /// Total uses allowed, or null for no cap.
  final int? maxRedemptions;

  /// Uses per verified phone.
  final int perPhoneLimit;

  /// Valid from, or null for now.
  final DateTime? startsAt;

  /// Valid until, or null for no end.
  final DateTime? endsAt;

  /// Switched on.
  final bool active;

  /// A copy with [active] changed.
  AdminCoupon withActive(bool on) => AdminCoupon(
        code: code,
        kind: kind,
        value: value,
        firstOrderOnly: firstOrderOnly,
        minPlate: minPlate,
        maxRedemptions: maxRedemptions,
        perPhoneLimit: perPhoneLimit,
        startsAt: startsAt,
        endsAt: endsAt,
        active: on,
      );
}

/// A plan row as a manager edits it. Changing one never touches what
/// existing members paid.
final class AdminPlan {
  /// Creates a plan.
  const AdminPlan({
    required this.code,
    required this.nameAr,
    required this.nameEn,
    required this.price,
    this.plates = 0,
    this.memberBasisPoints = 0,
    this.earlyAccessHours = 0,
    this.periodDays = 30,
    this.rolloverCap = 0,
    this.isPack = false,
    this.active = true,
    this.sortOrder = 0,
  });

  /// `plates_12`: a-z, 0-9, `_`, up to 40.
  final String code;

  /// Arabic name.
  final String nameAr;

  /// English name.
  final String nameEn;

  /// What it costs, VAT included.
  final Money price;

  /// Prepaid plates (0 for the card).
  final int plates;

  /// The card's discount in basis points.
  final int memberBasisPoints;

  /// Hours of early access.
  final int earlyAccessHours;

  /// How long it lasts.
  final int periodDays;

  /// Plates a renewal carries over.
  final int rolloverCap;

  /// One-time plates with no membership.
  final bool isPack;

  /// On sale. Off hides it without ending anyone's plan.
  final bool active;

  /// Where it sits in the list.
  final int sortOrder;
}

/// A dish held back until [publicFrom].
final class AdminDrop {
  /// Creates a drop.
  const AdminDrop({required this.itemId, required this.publicFrom});

  /// A component or chef plate id.
  final String itemId;

  /// When it opens to everyone.
  final DateTime publicFrom;
}

/// A plan sale, for refunds.
final class AdminSale {
  /// Creates a sale.
  const AdminSale({
    required this.id,
    required this.planCode,
    required this.amount,
    required this.createdAt,
    this.refund,
    this.refundedAt,
  });

  /// The sale's id.
  final String id;

  /// Which plan.
  final String planCode;

  /// What the guest paid.
  final Money amount;

  /// When.
  final DateTime createdAt;

  /// What was owed back, once refunded.
  final Money? refund;

  /// When it was refunded.
  final DateTime? refundedAt;

  /// Already refunded.
  bool get refunded => refundedAt != null;
}

/// How a manager action ended.
enum AdminResult {
  /// Saved.
  ok,

  /// The server says this account isn't a manager.
  notManager,

  /// The server rejected the values (a limit, a bad code).
  invalid,

  /// No answer, or something else.
  failed,
}

/// What a refund said.
final class RefundOutcome {
  /// Creates an outcome.
  const RefundOutcome(this.result, {this.amount, this.alreadyRefunded = false});

  /// How it ended.
  final AdminResult result;

  /// What to hand back to the guest.
  final Money? amount;

  /// It had been refunded before; [amount] is the earlier figure.
  final bool alreadyRefunded;
}

/// The manager's tools for offers. Every write is checked again by the server
/// (`is_manager`); the app only hides what the account can't use.
abstract interface class OffersAdmin {
  /// Whether this account is a manager.
  Future<bool> isManager();

  /// All plans, or null when unreachable.
  Future<List<AdminPlan>?> plans();

  /// Creates or changes a plan.
  Future<AdminResult> savePlan(AdminPlan plan);

  /// All coupons, or null when unreachable.
  Future<List<AdminCoupon>?> coupons();

  /// Creates or changes a coupon.
  Future<AdminResult> saveCoupon(AdminCoupon coupon);

  /// Dishes held back, or null when unreachable.
  Future<List<AdminDrop>?> drops();

  /// Holds [itemId] back until [publicFrom]; null releases it now.
  Future<AdminResult> setDrop(String itemId, DateTime? publicFrom);

  /// The latest plan sales, or null when unreachable.
  Future<List<AdminSale>?> sales();

  /// Refunds a sale. Do it after the guest's open orders finish.
  Future<RefundOutcome> refund(String saleId);
}
