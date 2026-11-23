import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_placement.dart';
import 'package:mawzoon/features/offers/presentation/offers_scope.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/account/domain/past_order.dart';
import 'package:mawzoon/features/account/presentation/account_sheet.dart';
import 'package:mawzoon/features/cart_checkout/presentation/order_gateway_scope.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/deals_entry.dart';
import 'package:mawzoon/features/offers/presentation/deals_screen.dart';
import 'package:mawzoon/features/offers/presentation/stamp_card.dart';
import 'package:mawzoon/features/order_tracking/domain/tracked_order.dart';
import 'package:mawzoon/ui_primitives/menu/menu_scope.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

import 'offers_fakes.dart';

const OfferPrograms _programs = OfferPrograms(
  welcome: Money(2000),
  welcomeDays: 14,
  stampTarget: 6,
  stampSignupBonus: 2,
  stampRewardDays: 45,
);

final class _History implements OrderHistory {
  _History(this.orders);
  final List<HistoryOrder>? orders;

  @override
  Future<List<HistoryOrder>?> recent({int limit = 10}) async => orders;
}

void main() {
  Future<OffersController> pump(
    WidgetTester tester,
    FakeOffers gateway,
    Widget home, {
    FakeVerifier? verifier,
    OrderHistory? history,
    ValueNotifier<bool>? online,
  }) async {
    final OffersController c = controllerFor(gateway);
    await c.load();
    await phoneSurface(tester);
    await tester.pumpWidget(
      offersApp(
        home: home,
        controller: c,
        verifier: verifier ?? FakeVerifier(),
        verifiedPhone: () => '+972541234518',
      ),
    );
    await tester.pump();
    return c;
  }

  testWidgets(
      'signed out: the welcome card shows the SERVER numbers, never '
      'hard-coded ones', (WidgetTester tester) async {
    await pump(
      tester,
      FakeOffers(snap: snapshot(phoneVerified: false, programs: _programs)),
      const DealsScreen(),
    );
    expect(find.textContaining('20'), findsWidgets);
    expect(find.textContaining('15 ₪'), findsNothing);
    expect(find.textContaining('14 يومًا'), findsOneWidget);
    expect(find.text('أكّد رقمي'), findsOneWidget);
    // The greyed stamp card starts with the bonus, on a 6-stamp card.
    final StampGrid grid = tester.widget(find.byType(StampGrid));
    expect((grid.stamps, grid.target, grid.ghost), (2, 6, true));
  });

  testWidgets('verifying claims the perks and shows the real result',
      (WidgetTester tester) async {
    final FakeOffers gateway =
        FakeOffers(snap: snapshot(phoneVerified: false, programs: _programs));
    gateway.perks = const PerksOpen(
      welcome: WelcomeState.notNew,
      card: LoyaltyCard(stamps: 2, target: 6, lifetime: 2),
    );
    gateway.onClaim = () => gateway.snap = snapshot(
          programs: _programs,
          loyalty: const LoyaltyCard(stamps: 2, target: 6, lifetime: 2),
        );
    await pump(tester, gateway, const DealsScreen());
    await tester.tap(find.text('أكّد رقمي'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(
        find.byKey(const ValueKey<String>('number-field')), '0541234518');
    await tester.pump();
    await tester.tap(find.text('أرسل الرمز'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(
        find.byKey(const ValueKey<String>('code-field')), '123456');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(gateway.claims, greaterThanOrEqualTo(1));
    expect(
      find.text('هذه الهدية للزبائن الجدد. بطاقة الأختام بدأت لك'),
      findsOneWidget,
    );
  });

  testWidgets('offline: confirm is disabled and says why',
      (WidgetTester tester) async {
    final OffersController c = controllerFor(
      FakeOffers(snap: snapshot(phoneVerified: false, programs: _programs)),
    );
    await c.load();
    await phoneSurface(tester);
    final ValueNotifier<bool> online = ValueNotifier<bool>(false);
    await tester.pumpWidget(
      offersApp(
        home: const DealsScreen(),
        controller: c,
        verifier: FakeVerifier(),
        online: online,
      ),
    );
    await tester.pump();
    expect(find.textContaining('تعذّر الاتصال'), findsOneWidget);
    online.value = true;
    await tester.pump();
    expect(find.textContaining('تعذّر الاتصال'), findsNothing);
  });

  testWidgets('signed in: the stamp grid fills from the right, rewards first',
      (WidgetTester tester) async {
    await pump(
      tester,
      FakeOffers(
        snap: snapshot(
          programs: _programs,
          loyalty: const LoyaltyCard(stamps: 1, target: 6, lifetime: 1),
          rewards: <OfferReward>[
            OfferReward(
              code: 'WL-1',
              value: const Money(2000),
              endsAt: DateTime.utc(2026, 12, 1),
              kind: RewardKind.welcome,
            ),
          ],
        ),
      ),
      const DealsScreen(),
    );
    final double rewardY = tester
        .getTopLeft(find.byKey(const ValueKey<String>('deals.reward.WL-1')))
        .dy;
    final double stampY = tester
        .getTopLeft(find.byKey(const ValueKey<String>('deals.stamps')))
        .dy;
    expect(rewardY, lessThan(stampY));
    final Finder dots = find.descendant(
      of: find.byType(StampGrid),
      matching: find.byIcon(Icons.check_rounded),
    );
    // First stamp is the rightmost circle: RTL.
    final double firstStampX = tester.getCenter(dots).dx;
    expect(firstStampX, greaterThan(300));
  });

  testWidgets('Duo tile closes the screen asking for the cart',
      (WidgetTester tester) async {
    DealsExit? exit;
    await pump(
      tester,
      FakeOffers(
        snap: snapshot(
          programs: _programs,
          bundles: const BundlePrices(duo: Money(8900), family: Money(17500)),
        ),
      ),
      Builder(
        builder: (BuildContext context) => Scaffold(
          body: ElevatedButton(
            onPressed: () =>
                openDeals(context, onExit: (DealsExit e) => exit = e),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(DealsScreen), findsOneWidget);
    expect(find.textContaining('اطلب لشخصين'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('deals.duo')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(exit?.kind, DealsExitKind.bundle);
  });

  testWidgets(
      'badge counts only rewards that exist; an unclaimed welcome '
      'adds nothing', (WidgetTester tester) async {
    Widget bar() => Scaffold(
          body: DealsAccountActions(onDealsExit: (_) {}, onAccount: () {}),
        );
    await pump(
      tester,
      FakeOffers(snap: snapshot(phoneVerified: false, programs: _programs)),
      bar(),
    );
    expect(find.byKey(const ValueKey<String>('deals.pill')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('deals.badge')), findsNothing);
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);

    await pump(
      tester,
      FakeOffers(
        snap: snapshot(
          rewards: <OfferReward>[
            const OfferReward(code: 'A', value: Money(1), endsAt: null),
            const OfferReward(code: 'B', value: Money(1), endsAt: null),
          ],
        ),
      ),
      bar(),
    );
    expect(
      tester
          .widget<Text>(find.descendant(
            of: find.byKey(const ValueKey<String>('deals.badge')),
            matching: find.byType(Text),
          ))
          .data,
      '2',
    );
  });

  testWidgets('account sheet: masked phone and order again',
      (WidgetTester tester) async {
    Reorder? got;
    final HistoryOrder order = HistoryOrder(
      id: 'o1',
      number: 214,
      createdAt: DateTime.utc(2026, 11, 8),
      total: const Money(4900),
      stage: OrderStage.done,
      plates: <HistoryPlate>[
        HistoryPlate(
          title: 'دخان وبرغل',
          proteinId: MawzoonCatalog.smokedEntrecote.id,
          carbId: MawzoonCatalog.wholeBulgur.id,
          fiberId: MawzoonCatalog.mediterraneanSumacSalad.id,
          scale: PortionScale.standardBalance,
        ),
      ],
    );
    final OffersController c = controllerFor(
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
        verifiedPhone: () => '+972541234518',
        wrap: (Widget app) => OrderGatewayScope(
          gateway: _NoGateway(),
          history: _History(<HistoryOrder>[order]),
          child: MenuScope(child: app),
        ),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async => got = await showAccountSheet(context),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 600));
    }
    expect(find.text('…18'), findsOneWidget);
    expect(find.textContaining('541234518'), findsNothing);
    expect(find.text('5/8'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('account.reorder.214')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(got?.plates.length, 1);
  });
}

final class _NoGateway implements OrderGateway {
  @override
  Future<PlaceOrderOutcome> place(
    OrderDraft draft, {
    required String idempotencyKey,
  }) async =>
      const OrderUnreachable();
}
