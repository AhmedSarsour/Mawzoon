import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/features/account/domain/analytics_consent.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/features/premium_home/domain/event_log.dart';
import 'package:mawzoon/services/shared_preferences_consent_store.dart';
import 'package:mawzoon/services/supabase_event_sink.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../offers/offers_fakes.dart';
import 'account_test_helpers.dart';

/// A sink that records every batch it is handed.
final class _Sink {
  final List<List<Map<String, Object>>> batches = <List<Map<String, Object>>>[];

  int get events => batches.fold(0, (int n, List<Map<String, Object>> b) => n + b.length);

  Future<bool> call(List<Map<String, Object>> rows) async {
    batches.add(rows);
    return true;
  }
}

void main() {
  group('BufferedEventLog + the switch', () {
    test('off: events are dropped before they queue', () async {
      final _Sink sink = _Sink();
      final BufferedEventLog log =
          BufferedEventLog(sink: sink.call, batch: 2, allowed: () => false);
      for (int i = 0; i < 5; i++) {
        log.add(AppEvent.plateViewed);
      }
      await log.flush();
      expect(log.pending, 0);
      expect(sink.events, 0);
    });

    test('turned off AFTER events queued: they are dropped at send time',
        () async {
      final _Sink sink = _Sink();
      bool on = true;
      final BufferedEventLog log = BufferedEventLog(
        sink: sink.call,
        batch: 100,
        allowed: () => on,
      );
      log.add(AppEvent.appOpen);
      log.add(AppEvent.plateViewed);
      expect(log.pending, 2);
      on = false;
      await log.flush();
      expect(sink.events, 0);
      expect(log.pending, 0);
      // Turning it back on later never resurrects the dropped ones.
      on = true;
      await log.flush();
      expect(sink.events, 0);
    });

    test('on: events go out as before', () async {
      final _Sink sink = _Sink();
      final BufferedEventLog log = BufferedEventLog(
        sink: sink.call,
        batch: 100,
        allowed: () => true,
      );
      log.add(AppEvent.orderTapped);
      await log.flush();
      expect(sink.events, 1);
    });

    test('the live sink refuses to touch the network when off', () async {
      // With the gate, it answers "taken" before any Supabase call. Without
      // it, the uninitialised client throws and the answer would be false.
      expect(await supabaseEventSink(allowed: () => false)(<Map<String, Object>>[
        <String, Object>{'event': 'app_open', 'props': <String, String>{}},
      ]), isTrue);
    });
  });

  group('AnalyticsConsent', () {
    test('on by default, remembers off, reloads off', () async {
      final FakeConsentStore store = FakeConsentStore();
      final AnalyticsConsent c = AnalyticsConsent(store: store);
      await c.load();
      expect(c.enabled, isTrue);
      await c.set(false);
      expect(c.enabled, isFalse);
      expect(store.saved, isFalse);
      final AnalyticsConsent next = AnalyticsConsent(store: store);
      await next.load();
      expect(next.enabled, isFalse);
    });

    test('a storage failure still switches it off for this run', () async {
      final AnalyticsConsent c = AnalyticsConsent(store: _BrokenStore());
      await c.load();
      expect(c.enabled, isTrue);
      await c.set(false);
      expect(c.enabled, isFalse);
    });

    test('the device store round-trips', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferencesConsentStore s = SharedPreferencesConsentStore();
      expect(await s.read(), isNull);
      await s.write(false);
      expect(await s.read(), isFalse);
    });
  });

  group('the switch in the account sheet', () {
    testWidgets('off: the fake sink receives 0 events', (tester) async {
      final FakeConsentStore store = FakeConsentStore();
      final AnalyticsConsent consent = AnalyticsConsent(store: store);
      final _Sink sink = _Sink();
      final BufferedEventLog log = BufferedEventLog(
        sink: sink.call,
        batch: 100,
        allowed: () => consent.enabled,
      );
      final OffersController c = controllerFor(FakeOffers(snap: snapshot()));
      await c.load();
      await pumpAccount(tester, controller: c, analytics: consent);

      // On by default: an event queued before the tap.
      log.add(AppEvent.appOpen);
      expect(log.pending, 1);

      await tester.tap(find.byKey(const ValueKey<String>('account.analytics')));
      await settle(tester);
      expect(consent.enabled, isFalse);
      expect(store.saved, isFalse);

      log.add(AppEvent.plateViewed);
      log.add(AppEvent.orderPlaced);
      await log.flush();
      expect(sink.events, 0);

      // And on again: new events flow.
      await tester.tap(find.byKey(const ValueKey<String>('account.analytics')));
      await settle(tester);
      log.add(AppEvent.orderTapped);
      await log.flush();
      expect(sink.events, 1);
    });
  });

  group('kiosk and counter keep no personal account', () {
    test('their entrypoints never build the delete flow or the switch', () {
      for (final String file in <String>[
        'lib/main_kiosk.dart',
        'lib/main_counter.dart',
      ]) {
        final String source = File(file).readAsStringSync();
        for (final String word in <String>[
          'AccountScope',
          'accountDeleter',
          'AnalyticsConsent',
          'SupabaseAccountDeleter',
          'showAccountSheet',
        ]) {
          expect(source, isNot(contains(word)), reason: '$file mentions $word');
        }
      }
    });
  });
}

final class _BrokenStore implements ConsentStore {
  @override
  Future<bool?> read() async => throw Exception('disk');

  @override
  Future<void> write(bool enabled) async => throw Exception('disk');
}
