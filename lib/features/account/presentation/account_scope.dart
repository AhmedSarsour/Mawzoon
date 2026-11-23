import 'package:flutter/widgets.dart';

import '../../../services/open_url.dart';
import '../domain/account_deletion.dart';
import '../domain/analytics_consent.dart';

/// What only the customer app can do about a personal account: delete it, and
/// switch usage analytics. The kiosk, counter, kitchen and manager entrypoints
/// never build one, so those rows never appear there.
class AccountScope extends InheritedWidget {
  /// Creates the scope.
  const AccountScope({
    required super.child,
    this.deleter,
    this.analytics,
    this.openUrl,
    super.key,
  });

  /// Deletes the account. Null: no delete row.
  final AccountDeleter? deleter;

  /// The "Help improve Mawzoon" switch. Null: no switch row.
  final AnalyticsConsent? analytics;

  /// Opens a legal link. Null: the system browser.
  final UrlOpener? openUrl;

  /// The nearest scope, or null.
  static AccountScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccountScope>();

  /// Opens [url] with this scope's opener or the system browser.
  static Future<bool> open(BuildContext context, Uri url) =>
      (maybeOf(context)?.openUrl ?? openInBrowser)(url);

  @override
  bool updateShouldNotify(AccountScope oldWidget) =>
      deleter != oldWidget.deleter ||
      analytics != oldWidget.analytics ||
      openUrl != oldWidget.openUrl;
}
