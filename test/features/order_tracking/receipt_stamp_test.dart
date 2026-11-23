import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/stamp_card.dart';
import 'package:mawzoon/features/order_tracking/domain/tracked_order.dart';
import 'package:mawzoon/features/order_tracking/presentation/order_status_screen.dart';

import '../offers/offers_fakes.dart';

TrackedOrder _order({int plates = 1, bool freePlate = false}) => TrackedOrder(
      id: 'o',
      number: 9,
      stage: OrderStage.awaitingPayment,
      total: const Money(4900),
      dueAt: DateTime(2026, 11, 10, 20),
      plates: <TrackedPlate>[
        for (int i = 0; i < plates; i++)
          const TrackedPlate(title: 'طبق', price: Money(4900)),
      ],
      redeemsStampReward: freePlate,
    );

void main() {
  Future<void> show(
    WidgetTester tester,
    TrackedOrder order, {
    bool reduced = false,
  }) async {
    final c = controllerFor(
      FakeOffers(
        snap: snapshot(
          loyalty: const LoyaltyCard(stamps: 5, target: 8, lifetime: 5),
        ),
      ),
    );
    await c.load();
    await phoneSurface(tester);
    await tester.pumpWidget(
      offersApp(
        controller: c,
        reducedMotion: reduced,
        home: OrderStatusScreen(orderId: 'o', initial: order),
      ),
    );
    await tester.pump();
  }

  testWidgets('the receipt shows the pending stamp and when it lands',
      (WidgetTester tester) async {
    await show(tester, _order());
    final StampGrid grid = tester.widget(find.byType(StampGrid));
    expect((grid.stamps, grid.pending, grid.target), (5, 1, 8));
    expect(find.text('يصلك الختم عند استلام الطلب'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('stamp.landing')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('reduce motion: the stamp does not pop', (tester) async {
    await show(tester, _order(), reduced: true);
    expect(find.byKey(const ValueKey<String>('stamp.landing')), findsNothing);
    expect(find.byType(StampGrid), findsOneWidget);
  });

  testWidgets('a single free stamp-card plate earns no stamp: no card',
      (tester) async {
    await show(tester, _order(freePlate: true));
    expect(find.byKey(const ValueKey<String>('receipt.stamp')), findsNothing);
  });
}
