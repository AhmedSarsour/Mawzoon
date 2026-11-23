import '../localization/localized_text.dart';

/// Every legal URL the app opens, in one place. They live on the GitHub Pages
/// site built from `site/` (plan Module 16). Hebrew pages are web-only for now:
/// the app has no Hebrew UI, so Arabic gets `/ar/` and everything else `/en/`.
abstract final class LegalLinks {
  /// Where Pages serves `site/`. Change it here once the final host is chosen.
  static const String host = 'https://ahmedsarsour.github.io/Mawzoon';

  static String _dir(AppLanguage language) =>
      language == AppLanguage.arabic ? 'ar' : 'en';

  static Uri _page(AppLanguage language, String page) =>
      Uri.parse('$host/${_dir(language)}/$page.html');

  /// What we collect, why, and for how long.
  static Uri privacy(AppLanguage language) => _page(language, 'privacy');

  /// Ordering, payment, cancellation and refund rules.
  static Uri terms(AppLanguage language) => _page(language, 'terms');

  /// How to reach us.
  static Uri support(AppLanguage language) => _page(language, 'support');

  /// Deleting an account without the app.
  static Uri deleteAccount(AppLanguage language) =>
      _page(language, 'delete-account');

  /// The owner's support email. Empty until the owner fills it (like
  /// `PlanTerms.contactPhone`); `tool/check_store_ready.sh` warns while it is.
  static const String contactEmail = '';

  /// What to show a guest who needs to write to us: the email, or the support
  /// page when no email is set yet.
  static String contactLine(AppLanguage language) =>
      contactEmail.isNotEmpty ? contactEmail : support(language).toString();

  /// Every link, for tests.
  static List<Uri> all(AppLanguage language) => <Uri>[
        privacy(language),
        terms(language),
        support(language),
        deleteAccount(language),
      ];
}
