import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/offers/domain/offer_copy.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/core/pricing/money.dart';

import 'offers_fakes.dart';

const BundlePrices _bundles =
    BundlePrices(duo: Money(8900), family: Money(17500));

void main() {
  group('discount line names its source', () {
    test('Duo for 2 and 3 plates, Family from 4', () {
      for (final int n in <int>[2, 3]) {
        expect(
          discountLabel(DiscountSource.bundle, plates: n),
          const LocalizedText(ar: 'سعر الطبقين', en: 'Duo price'),
        );
      }
      for (final int n in <int>[4, 5]) {
        expect(
          discountLabel(DiscountSource.bundle, plates: n),
          const LocalizedText(ar: 'سعر العائلة', en: 'Family price'),
        );
      }
    });

    test('plan plates are counted in Arabic: one, two, three, eleven', () {
      String ar(int n) =>
          discountLabel(DiscountSource.credit, creditPlates: n).ar;
      expect(ar(1), 'من خطتك: طبق واحد');
      expect(ar(2), 'من خطتك: طبقان');
      expect(ar(3), 'من خطتك: 3 أطباق');
      expect(ar(11), 'من خطتك: 11 طبقًا');
      expect(
        discountLabel(DiscountSource.credit, creditPlates: 2).en,
        'From your plan: 2 plates',
      );
    });
  });

  group('the quiet hint under "add a plate"', () {
    test('one plate: what two would cost together', () {
      expect(
        bundleHint(1, _bundles, AppLanguage.arabic),
        contains('الطبقان بـ'),
      );
      expect(bundleHint(1, _bundles, AppLanguage.arabic), contains('89 ₪'));
      expect(bundleHint(1, _bundles, AppLanguage.arabic), contains('98 ₪'));
      expect(
        bundleHint(1, _bundles, AppLanguage.english),
        'A second plate? Both for ₪89 instead of ₪98',
      );
    });

    test('three plates: the fourth makes it a Family', () {
      final String hint = bundleHint(3, _bundles, AppLanguage.arabic)!;
      expect(hint, contains('الأربعة بـ'));
      expect(hint, contains('175 ₪'));
      expect(hint, contains('196 ₪'));
    });

    test('two plates already have their saving; a third adds none: silent', () {
      expect(bundleHint(2, _bundles, AppLanguage.arabic), isNull);
    });

    test('never without the server\'s prices', () {
      expect(bundleHint(1, null, AppLanguage.arabic), isNull);
    });

    test('never when the bundle would cost more than the plates apart', () {
      const BundlePrices dearer =
          BundlePrices(duo: Money(9800), family: Money(19600));
      expect(bundleHint(1, dearer, AppLanguage.arabic), isNull);
      expect(bundleHint(3, dearer, AppLanguage.arabic), isNull);
    });
  });

  group('the invitation is asked for once', () {
    test('a guest with a proven phone asks, and the answer is kept', () async {
      final FakeOffers gateway = FakeOffers(snap: snapshot())
        ..referralAnswer = const ReferralOpen(
          code: 'MZ-1',
          friend: Money(1500),
          reward: Money(1500),
          rewardsEarned: 0,
        );
      final controller = controllerFor(gateway);
      await controller.load();
      await controller.ensureReferral();
      await controller.ensureReferral();
      expect(gateway.calls.where((String c) => c == 'referral'), hasLength(1));
      expect(controller.referral, isA<ReferralOpen>());
      controller.dispose();
    });

    test('no proven phone: never asked (asking makes the code)', () async {
      final FakeOffers gateway =
          FakeOffers(snap: snapshot(phoneVerified: false));
      final controller = controllerFor(gateway);
      await controller.load();
      await controller.ensureReferral();
      expect(gateway.calls, isNot(contains('referral')));
      controller.dispose();
    });

    test('a closed answer is asked again after the next load', () async {
      final FakeOffers gateway = FakeOffers(snap: snapshot())
        ..referralAnswer = const ReferralClosed(ReferralWhy.noCompletedOrder);
      final controller = controllerFor(gateway);
      await controller.load();
      await controller.ensureReferral();
      expect(controller.referral, isA<ReferralClosed>());
      gateway.referralAnswer = const ReferralOpen(
        code: 'MZ-2',
        friend: Money(1500),
        reward: Money(1500),
        rewardsEarned: 0,
      );
      await controller.load();
      await controller.ensureReferral();
      expect(controller.referral, isA<ReferralOpen>());
      controller.dispose();
    });
  });
}
