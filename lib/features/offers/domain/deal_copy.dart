import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import 'offer_copy.dart';
import 'offers.dart';

// Sentences for the welcome deal and the stamp card. Every figure comes from
// the server's `programs` / `loyalty`, never a number typed here.

/// The line under the order button, for a guest with no proven phone.
/// Phrased as a question: it must not promise a deal to someone who has
/// ordered before (the server decides after they confirm).
String welcomeMicroLine(OfferPrograms p, AppLanguage language) {
  final String amount = shekels(p.welcome, language);
  return language == AppLanguage.arabic
      ? 'زبون جديد؟ أكّد رقمك واحصل على ${ltr(amount)} خصم على أول طلب'
      : 'New here? Confirm your number to get $amount off your first order';
}

/// "Valid 30 days from confirming."
String welcomeValidity(OfferPrograms p, AppLanguage language) =>
    language == AppLanguage.arabic
        ? 'صالح ${daysCounted(p.welcomeDays, language)} من التأكيد'
        : 'Valid for ${daysCounted(p.welcomeDays, language)} after you confirm';

/// What the guest is told when the phone has ordered before.
const LocalizedText welcomeNotNew = LocalizedText(
  ar: 'هذه الهدية للزبائن الجدد. بطاقة الأختام بدأت لك',
  en: 'This gift is for new customers. Your stamp card has started',
);

/// The welcome card's result line after confirming, by state.
LocalizedText? welcomeResult(WelcomeState state) => switch (state) {
      WelcomeState.notNew => welcomeNotNew,
      WelcomeState.used => const LocalizedText(
          ar: 'استخدمت هدية الترحيب. شكرًا لأنك معنا',
          en: "You've used your welcome gift. Thanks for being with us",
        ),
      WelcomeState.expired => const LocalizedText(
          ar: 'انتهت صلاحية هدية الترحيب',
          en: 'Your welcome gift has expired',
        ),
      WelcomeState.ready || WelcomeState.off => null,
    };

/// How far a stamp card has got, in one line.
String stampProgress(LoyaltyCard card, AppLanguage language) {
  final int left = card.target - card.stamps;
  if (language == AppLanguage.arabic) {
    return left <= 0
        ? 'طبقك التالي مجاني'
        : 'بقي ${platesCounted(left, language)} ويصبح طبقك التالي مجانيًا';
  }
  return left <= 0
      ? 'Your next plate is free'
      : '${platesCounted(left, language)} to go and your next plate is free';
}

/// The signed-out stamp card's promise.
String stampPromise(OfferPrograms p, AppLanguage language) {
  final String base = language == AppLanguage.arabic
      ? 'كل طبق ختم. ${p.stampTarget} أختام = طبق مجاني.'
      : 'Every plate is a stamp. ${p.stampTarget} stamps = a free plate.';
  if (p.stampSignupBonus <= 0) return base;
  return language == AppLanguage.arabic
      ? '$base نبدأ معك بـ ${arabicStampsOblique(p.stampSignupBonus)} هدية.'
      : '$base We start you with ${p.stampSignupBonus} '
          '${p.stampSignupBonus == 1 ? 'stamp' : 'stamps'} on us.';
}

/// Under the checkout button: what this order adds, before they commit.
/// Null when it adds nothing.
String? stampLine({
  required LoyaltyCard? card,
  required int earned,
  required AppLanguage language,
}) {
  if (card == null || card.target <= 0 || earned <= 0) return null;
  final int after = card.stamps + earned;
  final bool frees = after >= card.target;
  if (language == AppLanguage.arabic) {
    final String adds =
        'هذا الطلب يضيف لك ${earned == 1 ? 'ختمًا' : arabicStampsOblique(earned)}';
    return frees
        ? '$adds · وطبق مجاني ينتظرك'
        : '$adds · ${ltr('$after')} من ${ltr('${card.target}')}';
  }
  final String adds =
      'This order adds ${earned == 1 ? '1 stamp' : '$earned stamps'}';
  return frees
      ? '$adds · and a free plate waits for you'
      : '$adds · $after of ${card.target}';
}

/// The receipt's card caption: when the stamp lands.
String receiptStampLine({
  required LoyaltyCard card,
  required int earned,
  required AppLanguage language,
}) {
  final int after = card.stamps + earned;
  final bool frees = after >= card.target;
  if (language == AppLanguage.arabic) {
    return frees
        ? 'يصلك الختم عند استلام الطلب، وبعده طبق مجاني'
        : 'يصلك الختم عند استلام الطلب';
  }
  return frees
      ? 'The stamp lands when you collect, and a free plate follows'
      : 'The stamp lands when you collect your order';
}
