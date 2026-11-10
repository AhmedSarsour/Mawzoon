import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';

import 'offers_fakes.dart';

OfferMembership _member({DateTime? pausedUntil}) => OfferMembership(
      planCode: 'plates_12',
      periodEnd: serverNow.add(const Duration(days: 30)),
      pausedUntil: pausedUntil,
      pauseUsed: pausedUntil != null,
    );

void main() {
  test('offers never block ordering: no answer means no snapshot', () async {
    final OffersController c = controllerFor(FakeOffers());
    await c.load();
    expect(c.snapshot, isNull);
    expect(c.lockedItems, isEmpty);
    expect(c.earlyAccess, isEmpty);
    expect(c.paused, isFalse);
    c.dispose();
  });

  test('a failed reload keeps the last good answer', () async {
    final FakeOffers gateway = FakeOffers(snap: snapshot(credits: 4));
    final OffersController c = controllerFor(gateway);
    await c.load();
    gateway.snap = null;
    await c.load();
    expect(c.snapshot!.credits, 4);
    c.dispose();
  });

  test('pause reloads on success and leaves things alone on failure', () async {
    final FakeOffers gateway = FakeOffers(snap: snapshot(credits: 4));
    final OffersController c = controllerFor(gateway);
    await c.load();
    final int before = gateway.loads;

    gateway.pauseOk = false;
    expect(await c.pause(), isFalse);
    expect(gateway.loads, before);

    gateway.pauseOk = true;
    expect(await c.pause(), isTrue);
    expect(gateway.loads, before + 1);
    c.dispose();
  });

  test('paused is judged on the server clock, not the phone clock', () async {
    Duration elapsed = Duration.zero;
    final FakeOffers gateway = FakeOffers(
      snap: snapshot(
        membership: _member(
          pausedUntil: serverNow.add(const Duration(days: 10)),
        ),
      ),
    );
    final OffersController c = controllerFor(gateway, elapsed: () => elapsed);
    await c.load();
    expect(c.paused, isTrue);
    elapsed = const Duration(days: 11);
    expect(c.paused, isFalse, reason: 'the server clock passed the end');
    c.dispose();
  });

  test('locked dishes follow the server clock and unlock without a reload',
      () async {
    Duration elapsed = Duration.zero;
    final FakeOffers gateway = FakeOffers(
      snap: snapshot(
        earlyAccessHours: 0,
        drops: <DishDrop>[
          DishDrop(
            itemId: 'kofta',
            publicFrom: serverNow.add(const Duration(hours: 2)),
            openToMe: false,
          ),
        ],
      ),
    );
    final OffersController c = controllerFor(gateway, elapsed: () => elapsed);
    await c.load();
    expect(c.lockedItems, <String>{'kofta'});
    elapsed = const Duration(hours: 3);
    expect(c.lockedItems, isEmpty);
    c.dispose();
  });

  testWidgets('a timer wakes listeners at the next unlock',
      (WidgetTester tester) async {
    Duration elapsed = Duration.zero;
    final FakeOffers gateway = FakeOffers(
      snap: snapshot(
        drops: <DishDrop>[
          DishDrop(
            itemId: 'kofta',
            publicFrom: serverNow.add(const Duration(hours: 1)),
            openToMe: false,
          ),
        ],
      ),
    );
    final OffersController c = controllerFor(gateway, elapsed: () => elapsed);
    int wakes = 0;
    c.addListener(() => wakes++);
    await c.load();
    final int afterLoad = wakes;

    elapsed = const Duration(minutes: 59);
    await tester.pump(const Duration(minutes: 59));
    expect(wakes, afterLoad, reason: 'nothing changes before the boundary');

    elapsed = const Duration(minutes: 62);
    await tester.pump(const Duration(minutes: 3));
    expect(wakes, greaterThan(afterLoad));
    expect(c.lockedItems, isEmpty);
    c.dispose();
  });
}
