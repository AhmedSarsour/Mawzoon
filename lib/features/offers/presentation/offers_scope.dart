import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../application/offers_controller.dart';
import '../domain/offers.dart';
import '../domain/plan_terms.dart';

/// Hands the offer screens their [OffersController] and phone proof.
///
/// Absent in tests, the kiosk and the staff apps, where no offer surface shows
/// and every order is at full price.
class OffersScope extends InheritedNotifier<OffersController> {
  /// Creates the scope.
  const OffersScope({
    required OffersController controller,
    required super.child,
    this.verifier,
    this.verifiedPhone,
    this.online,
    bool? planSales,
    super.key,
  })  : _planSales = planSales,
        super(notifier: controller);

  final bool? _planSales;

  /// Whether plans may be joined or sold here. Defaults to the launch switch
  /// plus the terms review ([planSalesOpen]); tests pass it.
  bool get planSales => _planSales ?? planSalesOpen();

  /// Proves a phone with an SMS code. Null: phone proof isn't available.
  final PhoneVerifier? verifier;

  /// The account's proven phone (`+972…`), or null. Shown to the guest as
  /// "the number to give the cashier".
  final String? Function()? verifiedPhone;

  /// Whether the server answers right now. Null: assume yes. The deals screen
  /// greys "confirm my number" while this is false.
  final ValueListenable<bool>? online;

  /// The nearest scope without listening, or null.
  static OffersScope? peek(BuildContext context) =>
      context.getInheritedWidgetOfExactType<OffersScope>();

  /// The nearest scope, rebuilding when offers change, or null.
  static OffersScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OffersScope>();

  /// The controller, or null.
  OffersController get controller => notifier!;
}
