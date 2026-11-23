import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../offers/domain/offer_copy.dart' show ltr, platesCounted;

/// How "delete my account" ended.
enum DeleteOutcome {
  /// Gone, and this phone now holds a fresh guest.
  deleted,

  /// An order is still being made; try again when it's done.
  activeOrder,

  /// The restaurant owes this guest a refund; contact first.
  refundPending,

  /// A staff phone was used on the customer app.
  staffAccount,

  /// No answer or something unknown. Nothing was changed; the guest stays signed in.
  failed,
}

/// What a `delete_my_account` error code means. The server raises each as the
/// exception message. `not_signed_in` counts as done: there is nothing left to delete.
DeleteOutcome deleteOutcomeFromCode(String? code) => switch (code?.trim()) {
      'not_signed_in' => DeleteOutcome.deleted,
      'active_order' => DeleteOutcome.activeOrder,
      'refund_pending' => DeleteOutcome.refundPending,
      'staff_account' => DeleteOutcome.staffAccount,
      _ => DeleteOutcome.failed,
    };

/// Deletes the signed-in account. Only the customer app provides one.
abstract interface class AccountDeleter {
  /// Asks the server. On [DeleteOutcome.deleted] the device is already a fresh
  /// guest; on anything else the guest is still signed in.
  Future<DeleteOutcome> deleteMyAccount();
}

/// The line under the confirm sheet when a delete was refused or failed.
/// Null for [DeleteOutcome.deleted].
LocalizedText? deleteRefusal(DeleteOutcome outcome, {required String email}) =>
    switch (outcome) {
      DeleteOutcome.deleted => null,
      DeleteOutcome.activeOrder => const LocalizedText(
          ar: 'يمكنك حذف الحساب بعد وصول طلبك. هكذا نعرف لمن نسلّمه.',
          en: 'You can delete your account once your order is done. '
              'That way we know who to hand it to.',
        ),
      DeleteOutcome.refundPending => LocalizedText(
          ar: 'لك عندنا استرجاع مالي. راسلنا أولًا: ${ltr(email)}',
          en: 'We owe you a refund. Contact us first: $email',
        ),
      DeleteOutcome.staffAccount => const LocalizedText(
          ar: 'هذا حساب موظف. اطلب من المالك إزالة حسابات الموظفين.',
          en: 'This is a staff account. Ask the owner to remove staff accounts.',
        ),
      DeleteOutcome.failed => const LocalizedText(
          ar: 'تعذّر الحذف. لم يتغيّر شيء. جرّب مرة أخرى.',
          en: "Couldn't delete. Nothing was changed. Try again.",
        ),
    };

/// What a guest loses, for the confirm sheet. [stamps] is the card as "6/10"
/// or null; counts are what the server last said.
final class DeleteLosses {
  /// Creates the summary.
  const DeleteLosses({this.stamps, this.rewards = 0, this.plateCredits = 0});

  /// The stamp card, like `6/10`, or null with none (or no stamps yet).
  final String? stamps;

  /// Unused rewards.
  final int rewards;

  /// Prepaid plates left in a meal plan.
  final int plateCredits;

  /// Nothing to list.
  bool get isEmpty => stamps == null && rewards == 0 && plateCredits == 0;
}

/// `مكافأة واحدة`, `مكافأتان`, `5 مكافآت`, `12 مكافأة`; or `1 reward`, `3 rewards`.
String rewardsCounted(int n, AppLanguage language) =>
    language == AppLanguage.arabic
        ? arabicCounted(
            n,
            one: 'مكافأة واحدة',
            two: 'مكافأتان',
            few: 'مكافآت',
            many: 'مكافأة',
          )
        : (n == 1 ? '1 reward' : '$n rewards');

/// The "you'll lose" list. Label first, counted noun last, so the Arabic
/// agrees at every count without an adjective to match.
List<String> deleteLossLines(DeleteLosses losses, AppLanguage language) {
  final bool ar = language == AppLanguage.arabic;
  return <String>[
    if (losses.stamps != null)
      ar ? 'أختامك: ${ltr(losses.stamps!)}' : 'Your stamps: ${losses.stamps}',
    if (losses.rewards > 0)
      ar
          ? 'مكافآتك غير المستخدمة: ${rewardsCounted(losses.rewards, language)}'
          : 'Unused rewards: ${rewardsCounted(losses.rewards, language)}',
    if (losses.plateCredits > 0)
      ar
          ? 'أطباق خطتك المتبقية: ${platesCounted(losses.plateCredits, language)}'
          : 'Plates left in your plan: '
              '${platesCounted(losses.plateCredits, language)}',
  ];
}

/// D3: prepaid plates are lost on deletion, and a refund must come first.
String? prepaidPlatesNotice(
  int plates,
  AppLanguage language, {
  required String contact,
}) {
  if (plates <= 0) return null;
  final String counted = platesCounted(plates, language);
  return language == AppLanguage.arabic
      ? 'عندك $counted من خطتك. لاسترجاع ثمنها راسلنا قبل الحذف: ${ltr(contact)}'
      : 'You have $counted left in your plan. To get your money back, '
          'contact us before deleting: $contact';
}
