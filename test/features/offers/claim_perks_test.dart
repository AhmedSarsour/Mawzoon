import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';

import 'offers_fakes.dart';

void main() {
  test('a verified phone claims once per run, then refreshes', () async {
    final FakeOffers g = FakeOffers(snap: snapshot());
    g.perks = const PerksOpen(welcome: WelcomeState.off);
    final c = controllerFor(g);
    await c.load();
    await Future<void>.delayed(Duration.zero);
    await c.load();
    await Future<void>.delayed(Duration.zero);
    expect(g.claims, 1);
    expect(c.perks, isA<PerksOpen>());
    expect(g.loads, greaterThanOrEqualTo(2));
  });

  test('signed out never claims', () async {
    final FakeOffers g = FakeOffers(snap: snapshot(phoneVerified: false));
    await controllerFor(g).load();
    await Future<void>.delayed(Duration.zero);
    expect(g.claims, 0);
  });

  test('a dropped claim is retried on the next load', () async {
    final FakeOffers g = FakeOffers(snap: snapshot()); // perks null = dropped
    final c = controllerFor(g);
    await c.load();
    await Future<void>.delayed(Duration.zero);
    await c.load();
    await Future<void>.delayed(Duration.zero);
    expect(g.claims, 2);
  });

  test('claiming while a load is in flight still ends with a fresh load',
      () async {
    final FakeOffers g = FakeOffers(snap: snapshot(phoneVerified: false));
    g.perks = const PerksOpen(welcome: WelcomeState.ready);
    final c = controllerFor(g);
    await c.load();
    g.snap = snapshot();
    final Future<void> slow = c.load();
    await c.claimPerks();
    await slow;
    expect(c.snapshot!.phoneVerified, isTrue);
  });
}
