import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/pricing/money.dart';
import '../../../core/pricing/offer_discount.dart';
import '../../cart_checkout/domain/order_draft.dart';
import 'offers.dart';

// Every sentence the offer screens say, as pure functions so the rules are
// testable: no renewal wording (plans don't auto-renew yet), digits 0-9 only,
// counted nouns through arabicCounted.

/// Wraps a figure so it reads left to right inside an Arabic sentence.
String ltr(String figure) => '\u2066$figure\u2069';

/// `43 ₪`, or `44.10 ₪` when there are agorot. Whole shekels drop the `.00`.
String shekels(Money m, AppLanguage language) {
  final String figure = m.minorUnits % Money.minorPerMajor == 0
      ? '${m.minorUnits ~/ Money.minorPerMajor}'
      : (m.minorUnits / Money.minorPerMajor).toStringAsFixed(2);
  return language == AppLanguage.arabic ? '$figure ₪' : '₪$figure';
}

/// `طبق واحد`, `طبقان`, `5 أطباق`, `12 طبقًا`.
String platesCounted(int n, AppLanguage language) =>
    language == AppLanguage.arabic
        ? (n == 0
            ? 'لا أطباق'
            : arabicCounted(
                n,
                one: 'طبق واحد',
                two: 'طبقان',
                few: 'أطباق',
                many: 'طبقًا',
              ))
        : (n == 1 ? '1 plate' : '$n plates');

/// `يوم واحد`, `يومان`, `5 أيام`, `30 يومًا`.
String daysCounted(int n, AppLanguage language) =>
    language == AppLanguage.arabic
        ? arabicCounted(
            n,
            one: 'يوم واحد',
            two: 'يومان',
            few: 'أيام',
            many: 'يومًا',
          )
        : (n == 1 ? '1 day' : '$n days');

/// `ساعة واحدة`, `ساعتان`, `5 ساعات`, `48 ساعة`.
String hoursCounted(int n, AppLanguage language) =>
    language == AppLanguage.arabic
        ? arabicCounted(
            n,
            one: 'ساعة واحدة',
            two: 'ساعتان',
            few: 'ساعات',
            many: 'ساعة',
          )
        : (n == 1 ? '1 hour' : '$n hours');

const List<String> _monthsAr = <String>[
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];
const List<String> _monthsEn = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
// DateTime.weekday: Monday 1 … Sunday 7.
const List<String> _daysAr = <String>[
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];
const List<String> _daysEn = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// `1 ديسمبر`, in the phone's own time zone.
String dayMonth(DateTime at, AppLanguage language) {
  final DateTime local = at.toLocal();
  return language == AppLanguage.arabic
      ? '${local.day} ${_monthsAr[local.month - 1]}'
      : '${_monthsEn[local.month - 1]} ${local.day}';
}

/// `الخميس 12:00`.
String weekdayTime(DateTime at, AppLanguage language) {
  final DateTime local = at.toLocal();
  final String hh = local.hour.toString().padLeft(2, '0');
  final String mm = local.minute.toString().padLeft(2, '0');
  final String day = language == AppLanguage.arabic
      ? _daysAr[local.weekday - 1]
      : _daysEn[local.weekday - 1];
  return '$day ${ltr('$hh:$mm')}';
}

/// What a guest reads for a coupon that can't be used.
LocalizedText couponRefusalText(CouponRefusal reason) => switch (reason) {
      CouponRefusal.phoneUnverified => const LocalizedText(
          ar: 'أكّد رقم هاتفك أولًا لاستخدام الكوبون',
          en: 'Confirm your phone first to use a coupon',
        ),
      CouponRefusal.unknown => const LocalizedText(
          ar: 'لا نعرف هذا الكوبون. تأكد من كتابته',
          en: "We don't know that coupon. Check how it's typed",
        ),
      CouponRefusal.expired => const LocalizedText(
          ar: 'انتهت صلاحية هذا الكوبون',
          en: 'This coupon has expired',
        ),
      CouponRefusal.usedUp => const LocalizedText(
          ar: 'نفدت مرات استخدام هذا الكوبون',
          en: 'This coupon has been used up',
        ),
      CouponRefusal.alreadyUsed => const LocalizedText(
          ar: 'استخدمت هذا الكوبون من قبل',
          en: "You've already used this coupon",
        ),
      CouponRefusal.notFirstOrder => const LocalizedText(
          ar: 'هذا الكوبون للطلب الأول فقط',
          en: 'This coupon is for a first order only',
        ),
      CouponRefusal.tooSmall => const LocalizedText(
          ar: 'سعر الطبق أقل من الحد الأدنى لهذا الكوبون',
          en: "The plate costs less than this coupon's minimum",
        ),
      CouponRefusal.tooManyTries => const LocalizedText(
          ar: 'محاولات كثيرة. جرّب بعد ساعة',
          en: 'Too many tries. Try again in an hour',
        ),
      CouponRefusal.ownCode => const LocalizedText(
          ar: 'هذا رمزك أنت. شاركه مع صديق',
          en: "That's your own code. Share it with a friend",
        ),
      CouponRefusal.other => const LocalizedText(
          ar: 'تعذّر استخدام هذا الكوبون',
          en: "That coupon can't be used",
        ),
    };

/// The quiet line under "add a plate": what the next plate would make the
/// order cost together. Only where it really saves (a second plate; a fourth,
/// when Family beats Duo plus one), and never without the server's prices.
String? bundleHint(int plates, BundlePrices? bundles, AppLanguage language) {
  if (bundles == null) return null;
  const Money base = PriceBreakdown.basePlatePrice;
  final int next = plates + 1;
  final bool saves = switch (plates) {
    1 || 3 => bundles.savingFor(next, base) > bundles.savingFor(plates, base),
    _ => false,
  };
  if (!saves) return null;
  final Money together = base * next - bundles.savingFor(next, base);
  // The isolate keeps the ₪ on its usual side inside Arabic text only.
  String fig(Money m) => language == AppLanguage.arabic
      ? ltr(shekels(m, language))
      : shekels(m, language);
  final String now = fig(together);
  final String was = fig(base * next);
  return language == AppLanguage.arabic
      ? (next == 2
          ? 'طبق ثانٍ؟ الطبقان بـ $now بدل $was'
          : 'طبق رابع؟ الأربعة بـ $now بدل $was')
      : (next == 2
          ? 'A second plate? Both for $now instead of $was'
          : 'A fourth plate? All four for $now instead of $was');
}

/// What the coupon is worth, for the line under the field.
String couponWorth(CouponTerms terms, AppLanguage language) {
  final String value = switch (terms.kind) {
    CouponKind.percent => '${terms.value ~/ 100}%',
    CouponKind.fixed => shekels(Money(terms.value), language),
  };
  return language == AppLanguage.arabic ? 'خصم ${ltr(value)}' : '$value off';
}

/// The checkout line for a discount, naming where it came from. [plates] is
/// how many plates the order has (it names Duo or Family); [creditPlates] is
/// how many came off a plan.
///
/// [rewardKind] is what the applied coupon is when [source] is the coupon: a
/// welcome or stamp reward names itself, so the line reads like what the guest
/// was promised. It is only passed when that coupon actually won the discount.
LocalizedText discountLabel(
  DiscountSource source, {
  int plates = 2,
  int creditPlates = 1,
  RewardKind? rewardKind,
}) =>
    switch (source) {
      DiscountSource.credit => LocalizedText(
          ar: 'من خطتك: ${arabicPlates(creditPlates)}',
          en: 'From your plan: ${creditPlates == 1 ? 'one plate' : '$creditPlates plates'}',
        ),
      DiscountSource.member => const LocalizedText(
          ar: 'خصم البطاقة',
          en: 'Card discount',
        ),
      DiscountSource.coupon => switch (rewardKind) {
          RewardKind.welcome => const LocalizedText(
              ar: 'هدية الترحيب',
              en: 'Welcome gift',
            ),
          RewardKind.stamp => const LocalizedText(
              ar: 'طبقك المجاني من الأختام',
              en: 'Your free stamp-card plate',
            ),
          _ => const LocalizedText(ar: 'خصم الكوبون', en: 'Coupon'),
        },
      // Duo for 2-3 plates, Family from 4 (the server prices a Family per 4).
      DiscountSource.bundle => plates >= 4
          ? const LocalizedText(ar: 'سعر العائلة', en: 'Family price')
          : const LocalizedText(ar: 'سعر الطبقين', en: 'Duo price'),
      DiscountSource.none => const LocalizedText(ar: 'خصم', en: 'Discount'),
    };

/// A plan's pitch, built from its server row so a price edit needs no release.
final class PlanPitch {
  /// Creates a pitch.
  const PlanPitch({
    required this.headline,
    required this.price,
    required this.unit,
    required this.was,
    required this.saves,
    required this.perks,
    required this.cta,
    required this.legal,
  });

  /// The one-line promise.
  final String headline;

  /// The big figure.
  final String price;

  /// What the figure is per.
  final String unit;

  /// The full price it replaces, or null.
  final String? was;

  /// The saving line, or null.
  final String? saves;

  /// What comes with it.
  final List<String> perks;

  /// The button.
  final String cta;

  /// The honest small print: what is paid, for how long, and that it ends.
  final String legal;
}

/// Pitches [plan] against [fullPlate] (the full plate price).
///
/// Plans don't auto-renew yet: the small print says so and no line promises a
/// renewal, a charge or a cancel button.
PlanPitch pitchFor(OfferPlan plan, Money fullPlate, AppLanguage language) {
  final bool ar = language == AppLanguage.arabic;
  String t(String a, String e) => ar ? a : e;
  final String total = ltr(shekels(plan.price, language));
  final String days = daysCounted(plan.periodDays, language);
  final String legal = t(
    'تدفع $total مرة واحدة عند الصندوق. صالحة $days. لا يتجدد تلقائيًا.',
    'You pay $total once at the counter. Lasts $days. Does not renew '
        'automatically.',
  );
  final List<String> perks = <String>[
    if (plan.isPack) ...<String>[
      t(
        '${platesCounted(plan.plates, language)} تستخدمها خلال $days',
        '${platesCounted(plan.plates, language)} to use within $days',
      ),
      t('بلا اشتراك ولا التزام', 'No membership, no commitment'),
    ] else ...<String>[
      if (plan.memberBasisPoints > 0)
        t(
          'خصم ${ltr('${plan.memberBasisPoints ~/ 100}%')} على كل طبق',
          '${plan.memberBasisPoints ~/ 100}% off every plate',
        ),
      if (plan.earlyAccessHours > 0)
        t(
          'الأطباق الجديدة قبل الجميع بـ '
              '${hoursCounted(plan.earlyAccessHours, language)}',
          'New dishes ${hoursCounted(plan.earlyAccessHours, language)} '
              'before everyone',
        ),
      if (plan.plates > 0 && plan.rolloverCap > 0)
        t(
          'اشتريتها مرة أخرى قبل أن تنتهي؟ تنتقل حتى '
              '${platesCounted(plan.rolloverCap, language)} غير مستخدمة',
          'Buy again before it ends and up to '
              '${platesCounted(plan.rolloverCap, language)} carry over',
        ),
      t(
        'إيقاف مؤقت مرة واحدة حتى 30 يومًا',
        'Pause once for up to 30 days',
      ),
    ],
  ];

  if (plan.isPack) {
    final Money? per = plan.pricePerPlate;
    return PlanPitch(
      headline: t('أطباق أكثر، سعر أقل', 'More plates, lower price'),
      price: shekels(plan.price, language),
      unit: per == null
          ? ''
          : t(
              '${ltr(shekels(per, language))} للطبق',
              '${shekels(per, language)} each',
            ),
      was: null,
      saves: _saving(plan, fullPlate, language),
      perks: perks,
      cta: t('اشترِ بـ $total', 'Buy for $total'),
      legal: legal,
    );
  }
  if (plan.plates > 0) {
    final Money per = plan.pricePerPlate!;
    return PlanPitch(
      headline: t(
        'صحتك جاهزة كل يوم، بسعر أقل',
        'Your health, ready every day, for less',
      ),
      price: shekels(per, language),
      unit: t('للطبق', 'a plate'),
      was: shekels(fullPlate, language),
      saves: _saving(plan, fullPlate, language),
      perks: perks,
      cta: t(
        'انضم بـ ${ltr(shekels(per, language))} للطبق',
        'Join at ${shekels(per, language)} a plate',
      ),
      legal: legal,
    );
  }
  // The card: a percentage off every plate, no plate count.
  final Money off = percentOf(fullPlate, plan.memberBasisPoints);
  final Money perPlate = fullPlate - off;
  final int breakEven = off.minorUnits <= 0
      ? 0
      : (plan.price.minorUnits + off.minorUnits - 1) ~/ off.minorUnits;
  return PlanPitch(
    headline: t(
      'خصم على كل طبق، بلا عدد محدد',
      'A discount on every plate, no limit',
    ),
    price: shekels(perPlate, language),
    unit: t('للطبق', 'a plate'),
    was: shekels(fullPlate, language),
    saves: breakEven <= 0
        ? null
        : t(
            'تستحق ثمنها من الطبق $breakEven',
            'Pays for itself from plate $breakEven',
          ),
    perks: perks,
    cta: t(
      'انضم بـ ${ltr(shekels(plan.price, language))}',
      'Join for ${shekels(plan.price, language)}',
    ),
    legal: legal,
  );
}

String? _saving(OfferPlan plan, Money fullPlate, AppLanguage language) {
  final Money? saved = plan.savingAgainst(fullPlate);
  if (saved == null || saved.minorUnits <= 0) return null;
  return language == AppLanguage.arabic
      ? 'توفّر ${ltr(shekels(saved, language))}'
      : 'Save ${shekels(saved, language)}';
}

/// The small label under a plan chip: its best-known strength.
///
/// "الأنسب" marks the first plate plan (the house default); "الأوفر" the
/// cheapest plate among plate plans; the card and packs show their price.
String chipNote(
  OfferPlan plan,
  List<OfferPlan> all,
  AppLanguage language,
) {
  final bool ar = language == AppLanguage.arabic;
  final List<OfferPlan> plateOnes = <OfferPlan>[
    for (final OfferPlan p in all)
      if (!p.isPack && p.plates > 0) p,
  ];
  if (!plan.isPack && plan.plates > 0 && plateOnes.isNotEmpty) {
    if (identical(plateOnes.first, plan)) return ar ? 'الأنسب' : 'Best fit';
    final OfferPlan cheapest = plateOnes.reduce(
      (OfferPlan a, OfferPlan b) =>
          a.pricePerPlate!.minorUnits <= b.pricePerPlate!.minorUnits ? a : b,
    );
    if (identical(cheapest, plan)) return ar ? 'الأوفر' : 'Best value';
  }
  return ar
      ? ltr(shekels(plan.price, language))
      : shekels(plan.price, language);
}

/// A chip's name: `12 طبقًا`, `20 طبقًا`, the card's own name, a pack's.
String chipName(OfferPlan plan, AppLanguage language) {
  if (!plan.isPack && plan.plates > 0) {
    return language == AppLanguage.arabic
        ? platesCounted(plan.plates, language)
        : '${plan.plates} plates';
  }
  return language == AppLanguage.arabic ? plan.nameAr : plan.nameEn;
}

/// The membership line on My plan: when it ends. Plans don't renew.
String endsOn(DateTime periodEnd, AppLanguage language) => language ==
        AppLanguage.arabic
    ? 'ينتهي ${dayMonth(periodEnd, language)} · لا يتجدد تلقائيًا'
    : 'Ends ${dayMonth(periodEnd, language)} · does not renew automatically';
