import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/offers/domain/offer_copy.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';

import 'offers_fakes.dart';

/// The full plate price the pitches compare against (₪49).
const Money _full = PriceBreakdown.basePlatePrice;

/// Arabic-Indic (٠-٩) and Persian (۰-۹) digits: never allowed in the UI.
final RegExp _easternDigits = RegExp('[٠-٩۰-۹]');

/// Words that would promise a renewal, a charge or a cancel button.
final List<String> _forbidden = <String>[
  'يتجدد كل شهر',
  'التجديد القادم',
  'إلغاء الاشتراك',
  'حتى تلغي',
  'جدّد',
  'Renew ',
  'renews every',
  'until you cancel',
  'Cancel subscription',
];

void main() {
  group('every plan pitch', () {
    for (final AppLanguage language in AppLanguage.values) {
      for (final OfferPlan plan in seededPlans) {
        test('${plan.code} in ${language.name}: honest about renewal', () {
          final PlanPitch p = pitchFor(plan, _full, language);
          final String all = <String?>[
            p.headline,
            p.price,
            p.unit,
            p.was,
            p.saves,
            ...p.perks,
            p.cta,
            p.legal,
          ].whereType<String>().join(' | ');

          // The one line plans must carry until Cardcom auto-renew exists.
          expect(
            p.legal,
            language == AppLanguage.arabic
                ? contains('لا يتجدد تلقائيًا')
                : contains('Does not renew automatically'),
          );
          for (final String word in _forbidden) {
            expect(all, isNot(contains(word)), reason: word);
          }
          expect(all, isNot(matches(_easternDigits)));
        });
      }
    }
  });

  group('pitch figures come from the plan row', () {
    test('12 plates: ₪43 a plate, saves ₪72', () {
      final PlanPitch p = pitchFor(seededPlans[0], _full, AppLanguage.arabic);
      expect(p.price, '43 ₪');
      expect(p.saves, contains('72 ₪'));
      expect(p.was, '49 ₪');
      expect(p.legal, contains('516 ₪'));
    });

    test('20 plates: ₪39 a plate, saves ₪200', () {
      final PlanPitch p = pitchFor(seededPlans[1], _full, AppLanguage.arabic);
      expect(p.price, '39 ₪');
      expect(p.saves, contains('200 ₪'));
    });

    test('the card pays for itself from plate 6 (29 / 4.90 rounded up)', () {
      final PlanPitch p = pitchFor(seededPlans[2], _full, AppLanguage.arabic);
      expect(p.price, '44.10 ₪');
      expect(p.saves, contains('6'));
    });

    test('the pack has no membership perks and no pause', () {
      final PlanPitch p = pitchFor(seededPlans[3], _full, AppLanguage.arabic);
      expect(p.perks.join(' '), isNot(contains('إيقاف مؤقت')));
      expect(p.perks.join(' '), contains('5 أطباق'));
    });

    test('rollover says it needs buying again, not an automatic renewal', () {
      final PlanPitch p = pitchFor(seededPlans[0], _full, AppLanguage.arabic);
      expect(p.perks.join(' '), contains('اشتريتها مرة أخرى قبل أن تنتهي'));
    });
  });

  group('counted nouns', () {
    test('plates: one, two, 3-10, 11+', () {
      const AppLanguage ar = AppLanguage.arabic;
      expect(platesCounted(1, ar), 'طبق واحد');
      expect(platesCounted(2, ar), 'طبقان');
      expect(platesCounted(3, ar), '3 أطباق');
      expect(platesCounted(10, ar), '10 أطباق');
      expect(platesCounted(11, ar), '11 طبقًا');
      expect(platesCounted(12, ar), '12 طبقًا');
      expect(platesCounted(0, ar), 'لا أطباق');
    });

    test('days and hours', () {
      const AppLanguage ar = AppLanguage.arabic;
      expect(daysCounted(30, ar), '30 يومًا');
      expect(daysCounted(2, ar), 'يومان');
      expect(hoursCounted(48, ar), '48 ساعة');
      expect(hoursCounted(5, ar), '5 ساعات');
    });
  });

  test('shekels drop .00 but keep real agorot', () {
    expect(shekels(const Money(4300), AppLanguage.arabic), '43 ₪');
    expect(shekels(const Money(4410), AppLanguage.arabic), '44.10 ₪');
    expect(shekels(const Money(4410), AppLanguage.english), '₪44.10');
  });

  test('every coupon refusal has its own plain line', () {
    final Set<String> lines = <String>{
      for (final CouponRefusal r in CouponRefusal.values)
        couponRefusalText(r).ar,
    };
    expect(lines, hasLength(CouponRefusal.values.length));
    for (final String line in lines) {
      expect(line, isNot(matches(_easternDigits)));
    }
  });

  test('dates use Western digits and Arabic month names', () {
    expect(
      dayMonth(DateTime(2026, 12, 1, 12), AppLanguage.arabic),
      '1 ديسمبر',
    );
    expect(
      weekdayTime(DateTime(2026, 11, 5, 12), AppLanguage.arabic),
      contains('الخميس'),
    );
  });

  test('the end-date line never says renewal', () {
    final String ar = endsOn(DateTime(2026, 12, 1, 12), AppLanguage.arabic);
    expect(ar, contains('ينتهي 1 ديسمبر'));
    expect(ar, contains('لا يتجدد تلقائيًا'));
  });
}
