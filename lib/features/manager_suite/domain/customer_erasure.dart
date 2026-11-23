import '../../../core/localization/localized_text.dart';

/// How an erase step ended. The server raises each as the exception message.
enum EraseResult {
  /// Worked (a preview was read, or the customer was erased).
  ok,

  /// This account isn't a manager.
  notManager,

  /// No confirmed account has this number.
  notFound,

  /// The number belongs to a staff login.
  staffAccount,

  /// One of the customer's orders is still being made.
  activeOrder,

  /// A payment needs refunding first.
  refundPending,

  /// No answer. Nothing was changed.
  failed,
}

/// What an `erase_customer` error code means.
EraseResult eraseResultFromCode(String? code) => switch (code?.trim()) {
      'manager_only' => EraseResult.notManager,
      'not_found' => EraseResult.notFound,
      'staff_account' => EraseResult.staffAccount,
      'active_order' => EraseResult.activeOrder,
      'refund_pending' => EraseResult.refundPending,
      _ => EraseResult.failed,
    };

/// What would be erased, read without erasing anything.
final class ErasePreview {
  /// Creates a preview.
  const ErasePreview({
    required this.phoneTail,
    required this.orders,
    this.lastOrderNumber,
    this.lastOrderAt,
  });

  /// The last digits of the number, never the whole.
  final String phoneTail;

  /// Orders that will be kept anonymously.
  final int orders;

  /// The newest order's number, or null with no orders.
  final int? lastOrderNumber;

  /// When the newest order was placed.
  final DateTime? lastOrderAt;
}

/// A preview step's answer: [preview] only when [result] is ok.
final class ErasePreviewAnswer {
  /// Creates an answer.
  const ErasePreviewAnswer(this.result, [this.preview]);

  /// How it ended.
  final EraseResult result;

  /// What would go.
  final ErasePreview? preview;
}

/// Erases a customer who asked by email (Google needs a way to ask without the
/// app). The manager checks first that the sender owns the number.
abstract interface class CustomerEraser {
  /// Reads what would go for the phone [e164]. Changes nothing.
  Future<ErasePreviewAnswer> preview(String e164);

  /// Erases for good. Call only after [preview] and the manager's ownership check.
  Future<EraseResult> erase(String e164);
}

/// The line for a refused or failed step. Null for [EraseResult.ok].
LocalizedText? eraseRefusal(EraseResult result) => switch (result) {
      EraseResult.ok => null,
      EraseResult.notManager => const LocalizedText(
          ar: 'هذا الحساب ليس مديرًا.',
          en: "This account isn't a manager.",
        ),
      EraseResult.notFound => const LocalizedText(
          ar: 'لا يوجد حساب مؤكَّد بهذا الرقم.',
          en: 'No confirmed account with this number.',
        ),
      EraseResult.staffAccount => const LocalizedText(
          ar: 'هذا رقم حساب موظف. أزله من الفريق أولًا.',
          en: 'This is a staff account. Remove it from the team first.',
        ),
      EraseResult.activeOrder => const LocalizedText(
          ar: 'لديه طلب قيد التحضير. انتظر حتى ينتهي.',
          en: 'An order is still being made. Wait until it is done.',
        ),
      EraseResult.refundPending => const LocalizedText(
          ar: 'عليه استرجاع مالي معلّق. أنهِه أولًا.',
          en: 'A refund is pending. Settle it first.',
        ),
      EraseResult.failed => const LocalizedText(
          ar: 'تعذّر الاتصال. لم يتغيّر شيء. جرّب مرة أخرى.',
          en: "Couldn't reach the server. Nothing was changed. Try again.",
        ),
    };
