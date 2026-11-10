import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../cart_checkout/domain/delivery_address.dart';
import '../../cart_checkout/domain/guest_phone.dart';
import '../../cart_checkout/domain/order_draft.dart';
import '../../cart_checkout/domain/order_placement.dart';
import '../../cart_checkout/domain/plate_title.dart';
import '../../cart_checkout/presentation/checkout_sheet.dart';
import '../../cart_checkout/presentation/order_gateway_scope.dart';
import '../../mindful_satiety/presentation/reflection_surfaces.dart';
import '../../order_tracking/domain/tracked_order.dart';
import '../../order_tracking/presentation/order_status_screen.dart';
import '../../plate_builder/domain/plate_selection.dart';

/// Checkout → receipt → tracking, shared by every screen that sells a plate.
///
/// The sheet only closes on the kitchen's yes, so the number the receipt shows
/// is the one called out at the pass.
mixin OrderFlow<T extends StatefulWidget> on State<T> {
  /// Reopening the app with an order still open lands on that order (A5).
  Future<void> resumeOpenOrder() async {
    final OrderTracker? tracker = OrderGatewayScope.maybeOf(context)?.tracker;
    if (tracker == null) return;
    final TrackedOrder? open = await tracker.openOrder();
    if (open == null || !mounted) return;
    await showOrder(open.id, initial: open, tracker: tracker);
  }

  /// Pushes the receipt / tracking screen; completes when the guest leaves it.
  Future<void> showOrder(
    String id, {
    TrackedOrder? initial,
    OrderTracker? tracker,
  }) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) {
            final OrderGatewayScope? scope = OrderGatewayScope.maybeOf(context);
            return OrderStatusScreen(
              orderId: id,
              initial: initial,
              tracker: tracker ?? scope?.tracker,
              notifier: scope?.readyNotifier,
              onDone: scope?.onOrderFinished,
            );
          },
        ),
      );

  /// Plates the guest chose "add a plate" on and has not ordered yet. The
  /// next [checkout] adds the plate on show to these.
  List<PlateSelection> _held = const <PlateSelection>[];

  /// How many plates wait in the cart while the guest picks another.
  int get heldPlates => _held.length;

  /// Whether this screen offers "add a plate". A shared kiosk says no.
  bool get allowAddPlate => true;

  /// Runs checkout for [selection] and any plates already in the cart. Returns
  /// the draft once it was placed (or confirmed locally with no gateway), null
  /// if the guest backed out, went to add another plate, or was sent to an
  /// order already open.
  Future<OrderDraft?> checkout(PlateSelection selection) async {
    final OrderGatewayScope? scope = OrderGatewayScope.maybeOf(context);
    final PhoneMemory? phones = scope?.phoneMemory;
    final String? phone = await phones?.read();
    if (!mounted) return null;
    final CheckoutResult? result = await showCheckoutSheet(
      context,
      plates: <PlateSelection>[..._held, selection],
      phone: phone,
      allowAddPlate: allowAddPlate,
    );
    if (result == null || !mounted) return null;
    if (result.emptied) {
      setState(() => _held = const <PlateSelection>[]);
      return null;
    }
    if (result.addPlate) {
      // Back to the builder with the plates so far kept in the cart.
      setState(() => _held = result.draft.plates);
      return null;
    }
    final String? openId = result.openOrderId;
    if (openId != null) {
      // Refused: one unpaid order at a time. Show that one; keep the plates.
      unawaited(showOrder(openId, tracker: scope?.tracker));
      return null;
    }
    setState(() => _held = const <PlateSelection>[]);
    final OrderDraft placed = result.draft;
    final String? usedPhone = placed.phone;
    if (result.placed != null && usedPhone != null && usedPhone != phone) {
      unawaited(phones?.write(usedPhone));
    }
    final OrderPlaced? order = result.placed;

    MawzoonHaptics.medium();
    final AppLanguage language = context.appLanguage;
    unawaited(
      ReflectionScope.maybeOf(context)?.orderPlaced(placed, language: language),
    );
    if (order != null) {
      // Not a "received" snackbar: an unpaid order is not with the kitchen
      // yet, and the receipt says so and shows when it expires.
      unawaited(
        showOrder(
          order.orderId,
          tracker: scope?.tracker,
          initial: TrackedOrder(
            id: order.orderId,
            number: order.orderNumber,
            stage: order.awaitingPayment
                ? OrderStage.awaitingPayment
                : OrderStage.paid,
            total: order.total,
            dueAt: order.paymentDueAt,
            isDelivery: placed.mode == FulfilmentMode.delivery,
            // The server's figures, not the sheet's preview.
            discount: order.discount,
            discountSource: order.discountSource,
            discountPlates: order.discountPlates,
            plates: <TrackedPlate>[
              for (final PlateSelection p in placed.plates)
                TrackedPlate(
                  title: plateTitleAr(p),
                  price: PriceBreakdown.plateOnly(p),
                ),
            ],
          ),
        ),
      );
    } else {
      // No gateway (demo/preview): confirmed locally.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: MawzoonText(
            language == AppLanguage.arabic
                ? 'تم استلام طلبك · ${placed.mode.estimate.resolve(language)}'
                : 'Order in · ${placed.mode.estimate.resolve(language)}',
            style: context.type.capsuleLabel,
            color: context.colors.ink,
          ),
        ),
      );
    }
    return placed;
  }
}
