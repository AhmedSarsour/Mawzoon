import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/features/account/domain/account_deletion.dart';
import 'package:mawzoon/features/account/domain/analytics_consent.dart';
import 'package:mawzoon/features/account/domain/past_order.dart';
import 'package:mawzoon/features/account/presentation/account_scope.dart';
import 'package:mawzoon/features/account/presentation/account_sheet.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_placement.dart';
import 'package:mawzoon/features/cart_checkout/presentation/order_gateway_scope.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/ui_primitives/menu/menu_scope.dart';

import '../offers/offers_fakes.dart';

/// A deleter that answers from a script and counts calls.
final class FakeDeleter implements AccountDeleter {
  FakeDeleter([this.outcome = DeleteOutcome.deleted]);

  DeleteOutcome outcome;
  int calls = 0;

  /// Runs when the answer is "deleted" (the server now has a new guest).
  void Function()? onDeleted;

  @override
  Future<DeleteOutcome> deleteMyAccount() async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (outcome == DeleteOutcome.deleted) onDeleted?.call();
    return outcome;
  }
}

final class FakeConsentStore implements ConsentStore {
  bool? saved;
  int writes = 0;

  @override
  Future<bool?> read() async => saved;

  @override
  Future<void> write(bool enabled) async {
    writes++;
    saved = enabled;
  }
}

final class NoGateway implements OrderGateway {
  @override
  Future<PlaceOrderOutcome> place(
    OrderDraft draft, {
    required String idempotencyKey,
  }) async =>
      const OrderUnreachable();
}

final class FakeHistory implements OrderHistory {
  FakeHistory(this.orders);

  List<HistoryOrder> orders;
  int reads = 0;

  @override
  Future<List<HistoryOrder>?> recent({int limit = 10}) async {
    reads++;
    return orders;
  }
}

/// Opens the account sheet from a button labelled "go".
Future<void> pumpAccount(
  WidgetTester tester, {
  OffersController? controller,
  AccountDeleter? deleter,
  AnalyticsConsent? analytics,
  Future<bool> Function(Uri url)? openUrl,
  OrderHistory? history,
  bool scope = true,
}) async {
  await phoneSurface(tester);
  await tester.pumpWidget(
    offersApp(
      controller: controller,
      verifiedPhone: () => '+972541234518',
      wrap: (Widget app) => OrderGatewayScope(
        gateway: NoGateway(),
        history: history,
        child: MenuScope(
          child: scope
              ? AccountScope(
                  deleter: deleter,
                  analytics: analytics,
                  openUrl: openUrl,
                  child: app,
                )
              : app,
        ),
      ),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: ElevatedButton(
            onPressed: () => showAccountSheet(context),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await settle(tester);
}

/// Lets a sheet finish its slide and any short async work.
Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}
