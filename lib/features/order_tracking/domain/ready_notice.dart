import '../../../core/localization/localized_text.dart';
import 'tracked_order.dart';

/// Hero tag shared by the home plate and the receipt's check mark: the plate
/// flies into the receipt when the order goes through (peak-end rule).
const String orderHeroTag = 'mawzoon.order-plate';

/// Whether the guest wants to hear when their plate is ready.
enum ReadyChoice {
  /// Not asked yet: the receipt offers.
  unasked,

  /// Said yes.
  on,

  /// Said no. Never asked again.
  off,
}

/// Tells the guest about their order from outside the screen.
///
/// Local notifications only until server push exists (X4), so it works only
/// while the app is still alive in the background. The offer says so.
abstract interface class ReadyNotifier {
  /// What the guest chose.
  Future<ReadyChoice> choice();

  /// Saves yes and asks the system for permission (the moment it's useful).
  Future<void> accept();

  /// Saves no.
  Future<void> decline();

  /// Reflects [order] in the notification shade, if the guest said yes.
  Future<void> update(TrackedOrder order, AppLanguage language);
}

/// What the shade should show for one order. Null clears it.
final class OrderNotice {
  /// Creates a notice.
  const OrderNotice({required this.body, required this.ongoing});

  /// The line under the app name.
  final String body;

  /// A progress line that stays (Android only), not an alert.
  final bool ongoing;
}

/// The notice for [order]. Pure. Progress lines exist only on Android; on iOS
/// only "ready" is worth interrupting for. Nothing before payment: an unpaid
/// order isn't with the kitchen and must never sound as if it were.
OrderNotice? noticeFor(
  TrackedOrder order,
  AppLanguage language, {
  required bool android,
}) {
  final bool ar = language == AppLanguage.arabic;
  final String code = order.code;
  return switch (order.stage) {
    OrderStage.ready => OrderNotice(
        body: ar ? 'صحنك جاهز — $code' : 'Your plate is ready — $code',
        ongoing: false,
      ),
    OrderStage.paid when android => OrderNotice(
        body:
            ar ? 'تم الدفع — $code في الطابور' : 'Paid — $code is in the queue',
        ongoing: true,
      ),
    OrderStage.making when android => OrderNotice(
        body: ar ? 'نحضّر صحنك الآن — $code' : 'Making your plate — $code',
        ongoing: true,
      ),
    _ => null,
  };
}
