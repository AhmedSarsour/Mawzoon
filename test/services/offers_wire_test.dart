import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/offers/domain/offer_copy.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/services/offers_wire.dart';
import 'package:mawzoon/services/supabase_offers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OtpType;

void main() {
  final Map<String, dynamic> row = <String, dynamic>{
    'server_now': '2026-11-01T10:00:00+00:00',
    'phone_verified': true,
    'credits': 9,
    'member_basis_points': 0,
    'early_access_hours': 48,
    'saved_minor_units': 21600,
    'subscription': <String, dynamic>{
      'plan_code': 'plates_12',
      'period_end': '2026-12-01T10:00:00+00:00',
      'paused_until': '2026-11-05T10:00:00+00:00',
      'pause_used': true,
    },
    'plans': <Map<String, dynamic>>[
      <String, dynamic>{
        'code': 'plates_12',
        'name_ar': '12 طبقًا',
        'name_en': '12 plates',
        'price_minor_units': 51600,
        'plates': 12,
        'member_basis_points': 0,
        'early_access_hours': 48,
        'period_days': 30,
        'rollover_cap': 4,
        'is_pack': false,
      },
      <String, dynamic>{
        'code': 'card',
        'name_ar': 'بطاقة',
        'name_en': 'Card',
        'price_minor_units': 2900,
        'plates': 0,
        'member_basis_points': 1000,
        'early_access_hours': 24,
        'period_days': 30,
        'rollover_cap': 0,
        'is_pack': false,
      },
    ],
    'drops': <Map<String, dynamic>>[
      <String, dynamic>{
        'item_id': 'protein.new',
        'public_from': '2026-11-03T10:00:00+00:00',
        'open_to_me': true,
      },
    ],
  };

  test('my_offers reads whole', () {
    final OffersSnapshot s = offersFrom(row);
    expect(s.credits, 9);
    expect(s.saved, const Money(21600));
    expect(s.membership!.planCode, 'plates_12');
    expect(s.membership!.isPausedAt(s.serverNow), isTrue);
    expect(s.drops.single.openToMe, isTrue);
  });

  test('a guest with no plan reads as no membership', () {
    final OffersSnapshot s =
        offersFrom(<String, dynamic>{...row, 'subscription': null});
    expect(s.membership, isNull);
  });

  test('plan arithmetic matches the offer table', () {
    final OfferPlan twelve = offersFrom(row).plans.first;
    expect(twelve.pricePerPlate, const Money(4300));
    expect(twelve.savingAgainst(const Money(4900)), const Money(7200));
    final OfferPlan card = offersFrom(row).plans.last;
    expect(card.pricePerPlate, isNull);
    expect(card.savingAgainst(const Money(4900)), isNull);
  });

  test('coupon answers', () {
    final CouponCheck ok = couponCheckFrom(<String, dynamic>{
      'ok': true,
      'kind': 'percent',
      'value': 2000,
      'min_plate_minor_units': 0,
    });
    expect((ok as CouponAccepted).terms.kind, CouponKind.percent);
    final CouponCheck no = couponCheckFrom(
      <String, dynamic>{'ok': false, 'reason': 'used_up'},
    );
    expect((no as CouponRefused).reason, CouponRefusal.usedUp);
    expect(couponRefusalFrom('from_the_future'), CouponRefusal.other);
  });

  test('discount sources', () {
    expect(discountSourceFrom('credit'), DiscountSource.credit);
    expect(discountSourceFrom('bundle'), DiscountSource.bundle);
    expect(discountSourceFrom(null), DiscountSource.none);
  });

  group('phone codes', () {
    test('each challenge is checked with its own OTP type', () {
      expect(otpTypeFor(PhoneChallenge.upgrading), OtpType.phoneChange);
      expect(otpTypeFor(PhoneChallenge.signingIn), OtpType.sms);
    });

    test('errors say what the guest can do', () {
      expect(codeRequestFromError('over_sms_send_rate_limit'),
          PhoneCodeRequest.rateLimited);
      expect(codeRequestFromError('sms_send_failed'),
          PhoneCodeRequest.invalidNumber);
      expect(codeRequestFromError(null), PhoneCodeRequest.failed);
      expect(codeResultFromError('otp_expired'), PhoneCodeResult.wrongCode);
      expect(codeResultFromError(null), PhoneCodeResult.failed);
    });
  });
  group('bundles, rewards and the invitation', () {
    final Map<String, dynamic> withBundles = <String, dynamic>{
      ...row,
      'bundles': <String, dynamic>{
        'duo_minor_units': 8900,
        'family_minor_units': 17500,
        'max_plates': 4,
      },
      'rewards': <Map<String, dynamic>>[
        <String, dynamic>{
          'code': 'RW-7KQ2M9XA',
          'value': 1500,
          'ends_at': '2026-12-31T10:00:00+00:00',
        },
        <String, dynamic>{'code': 'RW-LATER', 'value': 1500, 'ends_at': null},
      ],
    };

    test('Duo and Family prices and the plate limit are read', () {
      final OffersSnapshot s = offersFrom(withBundles);
      expect(s.bundles!.duo, const Money(8900));
      expect(s.bundles!.family, const Money(17500));
      expect(s.maxPlates, 4);
      expect(s.bundles!.savingFor(2, const Money(4900)), const Money(900));
    });

    test('an older answer has no bundles: none is previewed, 4 plates max', () {
      final OffersSnapshot s = offersFrom(row);
      expect(s.bundles, isNull);
      expect(s.maxPlates, 4);
      expect(s.rewards, isEmpty);
    });

    test('rewards keep the server\'s order and their expiry', () {
      final List<OfferReward> rewards = offersFrom(withBundles).rewards;
      expect(rewards.map((OfferReward r) => r.code),
          <String>['RW-7KQ2M9XA', 'RW-LATER']);
      expect(rewards.first.value, const Money(1500));
      expect(rewards.first.endsAt, DateTime.utc(2026, 12, 31, 10));
      expect(rewards.last.endsAt, isNull);
    });

    test('my_referral: open with a code', () {
      final Referral r = referralFrom(<String, dynamic>{
        'eligible': true,
        'code': 'MZ-4K7Q2X',
        'friend_minor_units': 1500,
        'reward_minor_units': 1500,
        'rewards_earned': 2,
      });
      expect(r, isA<ReferralOpen>());
      final ReferralOpen open = r as ReferralOpen;
      expect(open.code, 'MZ-4K7Q2X');
      expect(open.friend, const Money(1500));
      expect(open.rewardsEarned, 2);
    });

    test('my_referral: closed, with the server\'s reason', () {
      ReferralWhy why(String? reason) => (referralFrom(<String, dynamic>{
            'eligible': false,
            'reason': reason,
          }) as ReferralClosed)
              .reason;
      expect(why('phone_unverified'), ReferralWhy.phoneUnverified);
      expect(why('no_completed_order'), ReferralWhy.noCompletedOrder);
      expect(why('from_the_future'), ReferralWhy.other);
    });

    test('your own code is a refusal with its own line', () {
      expect(couponRefusalFrom('own_code'), CouponRefusal.ownCode);
      expect(couponRefusalText(CouponRefusal.ownCode).ar, contains('رمزك'));
    });
  });

}
