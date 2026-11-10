import '../../../core/pricing/money.dart';
import '../../../core/pricing/offer_discount.dart';
import '../../cart_checkout/domain/order_draft.dart';

/// A plan or pack on sale.
final class OfferPlan {
  /// Creates a plan.
  const OfferPlan({
    required this.code,
    required this.nameAr,
    required this.nameEn,
    required this.price,
    required this.plates,
    required this.memberBasisPoints,
    required this.earlyAccessHours,
    required this.periodDays,
    required this.rolloverCap,
    required this.isPack,
  });

  /// The server's id for it.
  final String code;

  /// Its Arabic name.
  final String nameAr;

  /// Its English name.
  final String nameEn;

  /// What it costs.
  final Money price;

  /// Prepaid plates it includes; 0 for the card.
  final int plates;

  /// The card's discount; 0 for plate plans.
  final int memberBasisPoints;

  /// How long before everyone a member can order a new dish.
  final int earlyAccessHours;

  /// How long it lasts.
  final int periodDays;

  /// Unused plates a renewal carries over.
  final int rolloverCap;

  /// One-time plates, with no membership.
  final bool isPack;

  /// What one plate works out at, rounded down so the screen never overstates
  /// the price. Null when the plan has no plates.
  Money? get pricePerPlate =>
      plates == 0 ? null : Money(price.minorUnits ~/ plates);

  /// What the plan saves against [fullPlatePrice]. Null when it has no plates.
  Money? savingAgainst(Money fullPlatePrice) =>
      plates == 0 ? null : fullPlatePrice * plates - price;
}

/// A membership the guest holds.
final class OfferMembership {
  /// Creates a membership.
  const OfferMembership({
    required this.planCode,
    required this.periodEnd,
    required this.pausedUntil,
    required this.pauseUsed,
  });

  /// Which plan.
  final String planCode;

  /// When it ends.
  final DateTime periodEnd;

  /// Paused until then, or null.
  final DateTime? pausedUntil;

  /// This period's one pause has been taken.
  final bool pauseUsed;

  /// Whether it is paused at [now]. Pass the server's clock.
  bool isPausedAt(DateTime now) =>
      pausedUntil != null && pausedUntil!.isAfter(now);
}

/// A new dish that isn't public yet.
final class DishDrop {
  /// Creates a drop.
  const DishDrop({
    required this.itemId,
    required this.publicFrom,
    required this.openToMe,
  });

  /// The component or chef plate id.
  final String itemId;

  /// When it opens to everyone.
  final DateTime publicFrom;

  /// This guest can order it now.
  final bool openToMe;
}

/// A referral reward the guest can spend: a one-use coupon the server minted.
final class OfferReward {
  /// Creates a reward.
  const OfferReward({
    required this.code,
    required this.value,
    required this.endsAt,
  });

  /// The coupon code (`RW-XXXXXXXX`), owned by this guest's verified phone.
  final String code;

  /// What it takes off.
  final Money value;

  /// When it stops working (server clock), or null.
  final DateTime? endsAt;
}

/// Everything the offer screens show, as the server sees it.
final class OffersSnapshot {
  /// Creates a snapshot.
  const OffersSnapshot({
    required this.serverNow,
    required this.phoneVerified,
    required this.credits,
    required this.memberBasisPoints,
    required this.earlyAccessHours,
    required this.saved,
    required this.membership,
    required this.plans,
    required this.drops,
    this.bundles,
    this.maxPlates = OrderDraft.defaultMaxPlates,
    this.rewards = const <OfferReward>[],
  });

  /// The server's clock, for anything that compares times. Never the phone's.
  final DateTime serverNow;

  /// Whether this account has a proven phone.
  final bool phoneVerified;

  /// Plates ready to spend. 0 while paused, unless a pack holds some.
  final int credits;

  /// The live card's discount, or 0.
  final int memberBasisPoints;

  /// The live plan's early access, or 0.
  final int earlyAccessHours;

  /// All the discount this guest has ever had on orders not cancelled.
  final Money saved;

  /// The membership, or null.
  final OfferMembership? membership;

  /// Plans on sale.
  final List<OfferPlan> plans;

  /// Dishes not yet public.
  final List<DishDrop> drops;

  /// Duo and Family prices; null when the server didn't send them, and the
  /// preview then shows no bundle (the server still applies it).
  final BundlePrices? bundles;

  /// Most plates one order holds.
  final int maxPlates;

  /// Unused referral rewards, soonest to expire first.
  final List<OfferReward> rewards;
}

/// The guest's invitation code, from `my_referral()`.
sealed class Referral {
  const Referral();
}

/// The guest can invite friends.
final class ReferralOpen extends Referral {
  /// Creates the open answer.
  const ReferralOpen({
    required this.code,
    required this.friend,
    required this.reward,
    required this.rewardsEarned,
  });

  /// `MZ-XXXXXX`.
  final String code;

  /// What a friend's first order takes off.
  final Money friend;

  /// What the guest earns when that order is collected.
  final Money reward;

  /// Rewards earned so far.
  final int rewardsEarned;
}

/// The guest can't invite yet.
final class ReferralClosed extends Referral {
  /// Creates the closed answer.
  const ReferralClosed(this.reason);

  /// Why.
  final ReferralWhy reason;
}

/// Why there is no invitation code yet.
enum ReferralWhy {
  /// No proven phone: nothing to bind a reward to.
  phoneUnverified,

  /// No finished order yet, so a fresh fake account has nothing to share.
  noCompletedOrder,

  /// The app is older than the server's reason.
  other,
}

/// Why a coupon can't be used.
enum CouponRefusal {
  /// Needs a verified phone first.
  phoneUnverified,

  /// No such code.
  unknown,

  /// Expired or switched off.
  expired,

  /// No uses left.
  usedUp,

  /// This phone has used it.
  alreadyUsed,

  /// For first orders only.
  notFirstOrder,

  /// The plate costs less than the coupon's minimum.
  tooSmall,

  /// Too many wrong codes this hour.
  tooManyTries,

  /// The guest's own invitation code: it is for friends.
  ownCode,

  /// The app is older than the server's reason.
  other,
}

/// What `check_coupon` said.
sealed class CouponCheck {
  const CouponCheck();
}

/// The coupon works, on these terms.
final class CouponAccepted extends CouponCheck {
  /// Creates the accepted answer.
  const CouponAccepted(this.terms);

  /// Its value.
  final CouponTerms terms;
}

/// The coupon doesn't work.
final class CouponRefused extends CouponCheck {
  /// Creates the refused answer.
  const CouponRefused(this.reason);

  /// Why.
  final CouponRefusal reason;
}

/// Reads and changes a guest's offers. Implementations return null when the
/// server can't be reached, so the order flow never depends on them.
abstract interface class OffersGateway {
  /// Everything for the offer screens.
  Future<OffersSnapshot?> load();

  /// Whether [code] would work, and for how much.
  Future<CouponCheck?> checkCoupon(String code);

  /// Pauses the guest's plan. Returns false if it was refused or unreachable.
  Future<bool> pause();

  /// Resumes the guest's plan. Returns false if it was refused or unreachable.
  Future<bool> resume();

  /// The guest's invitation code, or null when the server can't be reached.
  Future<Referral?> referral();
}

/// Where proving a phone has got to.
enum PhoneChallenge {
  /// A code went to a new number, which joins this account.
  upgrading,

  /// The number already has an account (this guest reinstalled, or changed
  /// device). The code signs in to it, leaving this install's anonymous account.
  signingIn,
}

/// What asking for a code did.
enum PhoneCodeRequest {
  /// The SMS is on its way.
  sent,

  /// Too many requests; try later.
  rateLimited,

  /// The number was refused by the SMS provider.
  invalidNumber,

  /// Anything else, offline included. The guest can still order at full price.
  failed,
}

/// What entering a code did.
enum PhoneCodeResult {
  /// Proven.
  verified,

  /// Wrong or expired code.
  wrongCode,

  /// Anything else, offline included.
  failed,
}

/// Proves the guest owns a phone with an SMS code (OTP).
abstract interface class PhoneVerifier {
  /// Sends a code to [e164], `+9725XXXXXXXX`.
  Future<PhoneCodeRequest> requestCode(String e164);

  /// Checks [code] against the last [requestCode].
  Future<PhoneCodeResult> submitCode(String code);
}
