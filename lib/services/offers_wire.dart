import '../core/pricing/money.dart';
import '../core/pricing/offer_discount.dart';
import '../features/cart_checkout/domain/order_draft.dart';
import '../features/offers/domain/offers.dart';

// How offers read on the wire (supabase/migrations/20261101130000_module14_offers.sql).
// Pure functions: no client, no I/O.

/// `my_offers()`'s answer.
OffersSnapshot offersFrom(Map<String, dynamic> row) {
  final Map<String, dynamic>? sub =
      row['subscription'] as Map<String, dynamic>?;
  return OffersSnapshot(
    serverNow: DateTime.parse(row['server_now'] as String),
    phoneVerified: row['phone_verified'] as bool,
    credits: (row['credits'] as num).toInt(),
    memberBasisPoints: (row['member_basis_points'] as num).toInt(),
    earlyAccessHours: (row['early_access_hours'] as num).toInt(),
    saved: Money((row['saved_minor_units'] as num).toInt()),
    membership: sub == null
        ? null
        : OfferMembership(
            planCode: sub['plan_code'] as String,
            periodEnd: DateTime.parse(sub['period_end'] as String),
            pausedUntil: switch (sub['paused_until']) {
              final String at => DateTime.parse(at),
              _ => null,
            },
            pauseUsed: sub['pause_used'] as bool,
          ),
    plans: <OfferPlan>[
      for (final Map<String, dynamic> p
          in (row['plans'] as List<dynamic>).cast<Map<String, dynamic>>())
        OfferPlan(
          code: p['code'] as String,
          nameAr: p['name_ar'] as String,
          nameEn: p['name_en'] as String,
          price: Money((p['price_minor_units'] as num).toInt()),
          plates: (p['plates'] as num).toInt(),
          memberBasisPoints: (p['member_basis_points'] as num).toInt(),
          earlyAccessHours: (p['early_access_hours'] as num).toInt(),
          periodDays: (p['period_days'] as num).toInt(),
          rolloverCap: (p['rollover_cap'] as num).toInt(),
          isPack: p['is_pack'] as bool,
        ),
    ],
    bundles: switch (row['bundles']) {
      final Map<String, dynamic> b => BundlePrices(
          duo: Money((b['duo_minor_units'] as num).toInt()),
          family: Money((b['family_minor_units'] as num).toInt()),
        ),
      _ => null,
    },
    maxPlates: switch (row['bundles']) {
      final Map<String, dynamic> b =>
        (b['max_plates'] as num?)?.toInt() ?? OrderDraft.defaultMaxPlates,
      _ => OrderDraft.defaultMaxPlates,
    },
    rewards: <OfferReward>[
      for (final Map<String, dynamic> r in ((row['rewards'] as List<dynamic>?) ??
              const <dynamic>[])
          .cast<Map<String, dynamic>>())
        OfferReward(
          code: r['code'] as String,
          value: Money((r['value'] as num).toInt()),
          endsAt: switch (r['ends_at']) {
            final String at => DateTime.tryParse(at),
            _ => null,
          },
          kind: rewardKindFrom(r['kind'] as String?),
        ),
    ],
    programs: switch (row['programs']) {
      final Map<String, dynamic> p => programsFrom(p),
      _ => null,
    },
    loyalty: switch (row['loyalty']) {
      final Map<String, dynamic> c => loyaltyFrom(c),
      _ => null,
    },
    drops: <DishDrop>[
      for (final Map<String, dynamic> d
          in (row['drops'] as List<dynamic>).cast<Map<String, dynamic>>())
        DishDrop(
          itemId: d['item_id'] as String,
          publicFrom: DateTime.parse(d['public_from'] as String),
          openToMe: d['open_to_me'] as bool,
        ),
    ],
  );
}

/// `coupons.reward_kind`. A missing kind is a Module 14 referral reward.
RewardKind rewardKindFrom(String? key) => switch (key) {
      null || 'referral' => RewardKind.referral,
      'welcome' => RewardKind.welcome,
      'stamp' => RewardKind.stamp,
      _ => RewardKind.other,
    };

/// `my_offers().programs`.
OfferPrograms programsFrom(Map<String, dynamic> p) => OfferPrograms(
      welcome: Money((p['welcome_minor_units'] as num).toInt()),
      welcomeDays: (p['welcome_days'] as num).toInt(),
      stampTarget: (p['stamp_target'] as num).toInt(),
      stampSignupBonus: (p['stamp_signup_bonus'] as num).toInt(),
      stampRewardDays: (p['stamp_reward_days'] as num).toInt(),
    );

/// A stamp card (`my_offers().loyalty`, `claim_member_perks().card`).
LoyaltyCard loyaltyFrom(Map<String, dynamic> c) => LoyaltyCard(
      stamps: (c['stamps'] as num).toInt(),
      target: (c['target'] as num).toInt(),
      lifetime: (c['lifetime'] as num?)?.toInt() ?? 0,
      rewardsEarned: (c['rewards_earned'] as num?)?.toInt() ?? 0,
    );

/// `claim_member_perks()`'s answer.
MemberPerks memberPerksFrom(Map<String, dynamic> row) {
  if (row['eligible'] != true) return const PerksClosed();
  final WelcomeState welcome = switch (row['welcome']) {
    'ready' => WelcomeState.ready,
    'used' => WelcomeState.used,
    'expired' => WelcomeState.expired,
    'not_new' => WelcomeState.notNew,
    _ => WelcomeState.off,
  };
  return PerksOpen(
    welcome: welcome,
    welcomeReward: switch (row['welcome_coupon']) {
      final Map<String, dynamic> k when welcome == WelcomeState.ready =>
        OfferReward(
          code: k['code'] as String,
          value: Money((k['value'] as num).toInt()),
          endsAt: switch (k['ends_at']) {
            final String at => DateTime.tryParse(at),
            _ => null,
          },
          kind: RewardKind.welcome,
        ),
      _ => null,
    },
    card: switch (row['card']) {
      final Map<String, dynamic> c => loyaltyFrom(c),
      _ => null,
    },
  );
}

/// A coupon refusal key, from `check_coupon`'s reason or `place_order`'s detail.
CouponRefusal couponRefusalFrom(String? key) => switch (key) {
      'phone_unverified' => CouponRefusal.phoneUnverified,
      'unknown' => CouponRefusal.unknown,
      'expired' => CouponRefusal.expired,
      'used_up' => CouponRefusal.usedUp,
      'already_used' => CouponRefusal.alreadyUsed,
      'not_first_order' => CouponRefusal.notFirstOrder,
      'too_small' => CouponRefusal.tooSmall,
      'too_many_tries' => CouponRefusal.tooManyTries,
      'own_code' => CouponRefusal.ownCode,
      _ => CouponRefusal.other,
    };

/// `check_coupon()`'s answer.
CouponCheck couponCheckFrom(Map<String, dynamic> row) {
  if (row['ok'] != true) {
    return CouponRefused(couponRefusalFrom(row['reason'] as String?));
  }
  return CouponAccepted(
    CouponTerms(
      kind: row['kind'] == 'percent' ? CouponKind.percent : CouponKind.fixed,
      value: (row['value'] as num).toInt(),
      minimumPlate: Money((row['min_plate_minor_units'] as num).toInt()),
    ),
  );
}

/// `orders.discount_source` as the app's type. An unknown value reads as none:
/// [OrderPlaced] still carries the amount the server charged.
DiscountSource discountSourceFrom(String? key) => switch (key) {
      'member' => DiscountSource.member,
      'coupon' => DiscountSource.coupon,
      'credit' => DiscountSource.credit,
      'bundle' => DiscountSource.bundle,
      _ => DiscountSource.none,
    };

/// `my_referral()`'s answer.
Referral referralFrom(Map<String, dynamic> row) {
  if (row['eligible'] != true) {
    return ReferralClosed(switch (row['reason']) {
      'phone_unverified' => ReferralWhy.phoneUnverified,
      'no_completed_order' => ReferralWhy.noCompletedOrder,
      _ => ReferralWhy.other,
    },);
  }
  return ReferralOpen(
    code: row['code'] as String,
    friend: Money((row['friend_minor_units'] as num).toInt()),
    reward: Money((row['reward_minor_units'] as num).toInt()),
    rewardsEarned: (row['rewards_earned'] as num?)?.toInt() ?? 0,
  );
}
