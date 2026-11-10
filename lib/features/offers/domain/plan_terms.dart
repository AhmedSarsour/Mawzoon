import '../../../core/config/launch_switches.dart';
import '../../../core/localization/localized_text.dart';

// The plan terms (O11). Each sentence states only what the server enforces, so
// read the Module 14/14b functions before changing one. A lawyer reviews this
// text before plans are sold; LaunchSwitches.planSales stays off until then.

/// One heading and its paragraph.
final class TermsSection {
  /// Creates a section.
  const TermsSection(this.heading, this.body);

  /// The section's title.
  final LocalizedText heading;

  /// What it says.
  final LocalizedText body;
}

/// The plan terms and their review state.
abstract final class PlanTerms {
  /// When a lawyer approved this text. Null = a draft that must not sell plans.
  static const DateTime? reviewedOn = null;

  /// The restaurant's phone for questions. Empty until Ahmed fills it in.
  static const String contactPhone = '';

  /// Whether the text has been signed off and a phone is there to call: the
  /// two things plan sales wait for.
  static bool get isReviewed => reviewedOn != null && contactPhone.isNotEmpty;

  /// The sections, in reading order.
  static const List<TermsSection> sections = <TermsSection>[
    TermsSection(
      LocalizedText(ar: 'ما تحصل عليه', en: 'What you get'),
      LocalizedText(
        ar: 'عدد الأطباق وسعر الطبق المكتوبان على خطتك، والأطباق الجديدة '
            'قبل الجميع بعدد الساعات المكتوب عليها. يغطي كل طبق من خطتك سعر '
            'الطبق الأساسي، أما الإضافات، مثل البروتين المميز أو الحجم '
            'الرياضي، فتدفعها عند الطلب.',
        en: 'The number of plates and the price per plate shown on your plan, '
            'and new dishes before everyone else by the hours shown on it. '
            'Each plan plate covers the base plate price; extras such as a '
            'premium protein or the athletic size are paid when you order.',
      ),
    ),
    TermsSection(
      LocalizedText(ar: 'البطاقة', en: 'The card'),
      LocalizedText(
        ar: 'تمنحك البطاقة خصمًا بالنسبة المكتوبة عليها على كل طبق، '
            'ولا تتضمن أطباقًا.',
        en: 'The card gives you the discount shown on it on every plate. '
            'It includes no plates.',
      ),
    ),
    TermsSection(
      LocalizedText(ar: 'المدة والدفع', en: 'Length and payment'),
      LocalizedText(
        ar: 'تبدأ الخطة يوم الدفع وتستمر المدة المكتوبة عليها. تدفع مرة واحدة '
            'في المطعم، ولا تتجدد الخطة تلقائيًا، ولا نأخذ منك أي مبلغ بعد ذلك.',
        en: 'A plan starts on the day you pay and lasts the time shown on it. '
            'You pay once, at the restaurant. It does not renew, and we never '
            'charge you again.',
      ),
    ),
    TermsSection(
      LocalizedText(ar: 'الإيقاف المؤقت', en: 'Pausing'),
      LocalizedText(
        ar: 'يمكنك إيقاف خطتك مرة واحدة حتى 30 يومًا، فتتأخر نهايتها ونهاية '
            'أطباقها بالمدة نفسها. وإن استأنفتها مبكرًا، لا يُحسب إلا ما أوقفته '
            'فعلًا. أثناء الإيقاف لا تُستخدم أطباق الخطة ولا مزاياها. '
            'لا ينطبق الإيقاف على باقة الأطباق.',
        en: 'You can pause your plan once, for up to 30 days; its end date and '
            'its plates move later by the same time. Resume early and only the '
            'days actually paused count. While paused, its plates and perks '
            "can't be used. Plate packs can't be paused.",
      ),
    ),
    TermsSection(
      LocalizedText(ar: 'الأطباق غير المستخدمة', en: 'Unused plates'),
      LocalizedText(
        ar: 'تنتهي الأطباق غير المستخدمة بنهاية الخطة. إن اشتريت خطة أطباق '
            'جديدة قبل نهايتها، ينتقل إليها من أطباقك المتبقية حتى العدد '
            'المكتوب على الخطة الجديدة، وتبدأ الخطة الجديدة يوم شرائها.',
        en: 'Unused plates end with the plan. Buy a new plate plan before it '
            'ends and your remaining plates move to it, up to the number shown '
            'on the new plan; the new plan starts on the day you buy it.',
      ),
    ),
    TermsSection(
      LocalizedText(ar: 'الاسترداد', en: 'Refunds'),
      LocalizedText(
        ar: 'تستطيع استرداد ثمن الأطباق غير المستخدمة من خطتك في المطعم، بسعر '
            'الطبق الذي دفعته، وتنتهي الخطة عندها. الأطباق المنقولة من خطة سابقة '
            'لا يُرد ثمنها. وللبطاقة نرد ثمنها ناقصًا ما وفّرته بها. اطلب '
            'الاسترداد بعد انتهاء طلباتك المفتوحة، لأن الطبق الذي يعود من طلب '
            'يُلغى بعد الاسترداد لا يُرد ثمنه.',
        en: 'You can get back the price of your unused plates at the '
            'restaurant, at the price per plate you paid; the plan then ends. '
            'Plates carried over from an earlier plan are not refunded. For the '
            'card, we refund its price minus what it saved you. Ask after your '
            'open orders are finished: a plate that comes back from an order '
            'cancelled after the refund is not refunded.',
      ),
    ),
    TermsSection(
      LocalizedText(ar: 'الخصومات', en: 'Discounts'),
      LocalizedText(
        ar: 'خصم واحد لكل طلب: نختار لك تلقائيًا الأوفر بين أطباق خطتك والبطاقة '
            'والكوبون وسعر الأطباق معًا.',
        en: 'One discount per order: we pick the biggest for you, from your '
            'plan plates, the card, a coupon, or the price for plates together.',
      ),
    ),
    TermsSection(
      LocalizedText(ar: 'رقم هاتفك', en: 'Your phone number'),
      LocalizedText(
        ar: 'ترتبط خطتك برقم الهاتف الذي أكّدته. إن غيّرت جهازك، سجّل الدخول '
            'بالرقم نفسه لتعود إليك خطتك.',
        en: 'Your plan belongs to the phone number you confirmed. On a new '
            'device, sign in with the same number to get your plan back.',
      ),
    ),
    TermsSection(
      LocalizedText(ar: 'الأسعار', en: 'Prices'),
      LocalizedText(
        ar: 'جميع الأسعار بالشيكل، وتشمل ضريبة القيمة المضافة.',
        en: 'All prices are in shekels and include VAT.',
      ),
    ),
  ];
}

/// Whether plans may be sold given these three facts: the switch is on AND the
/// terms are reviewed AND there is a phone to call. Pure, so a test can try
/// every combination without editing a constant.
bool planSalesAllowed({
  required bool switchOn,
  required DateTime? reviewedOn,
  required String contactPhone,
}) =>
    switchOn && reviewedOn != null && contactPhone.isNotEmpty;

/// Whether plans may be sold now. Two locks, so flipping the switch alone
/// sells nothing.
bool planSalesOpen() => planSalesAllowed(
      switchOn: LaunchSwitches.planSales,
      reviewedOn: PlanTerms.reviewedOn,
      contactPhone: PlanTerms.contactPhone,
    );
