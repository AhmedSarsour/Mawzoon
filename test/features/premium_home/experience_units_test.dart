import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/order_tracking/domain/ready_notice.dart';
import 'package:mawzoon/features/order_tracking/domain/tracked_order.dart';
import 'package:mawzoon/features/premium_home/domain/event_log.dart';
import 'package:mawzoon/features/premium_home/domain/plate_tilt.dart';
import 'package:mawzoon/services/server_menu_availability.dart';

TrackedOrder _order(OrderStage stage) => TrackedOrder(
      id: 'o',
      number: 12,
      stage: stage,
      total: const Money(4900),
    );

void main() {
  group('BufferedEventLog', () {
    List<List<Map<String, Object>>> sent = <List<Map<String, Object>>>[];
    bool up = true;
    Future<bool> sink(List<Map<String, Object>> rows) async {
      if (up) sent.add(rows);
      return up;
    }

    setUp(() {
      sent = <List<Map<String, Object>>>[];
      up = true;
    });

    test('sends a full batch at once', () async {
      final BufferedEventLog log = BufferedEventLog(sink: sink, batch: 3);
      log
        ..add(AppEvent.appOpen)
        ..add(AppEvent.plateViewed, <String, String>{'plate': 'x'})
        ..add(AppEvent.orderTapped);
      await Future<void>.delayed(Duration.zero);
      expect(sent.single.map((Map<String, Object> r) => r['event']),
          <String>['app_open', 'plate_viewed', 'order_tapped'],);
      expect(log.pending, 0);
      log.dispose();
    });

    test('a lone event waits, then goes', () async {
      final BufferedEventLog log = BufferedEventLog(
        sink: sink,
        wait: const Duration(milliseconds: 20),
      );
      log.add(AppEvent.appOpen);
      expect(sent, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(sent, hasLength(1));
      log.dispose();
    });

    test('a failed send keeps events, capped so offline can not grow forever',
        () async {
      up = false;
      final BufferedEventLog log = BufferedEventLog(sink: sink, batch: 1000);
      for (int i = 0; i < 150; i++) {
        log.add(AppEvent.plateSwitched);
      }
      await log.flush();
      expect(log.pending, 100);
      up = true;
      await log.flush();
      expect(log.pending, 0);
      expect(sent.single, hasLength(100));
      log.dispose();
    });

    test('events added mid-send are not lost', () async {
      final Completer<bool> gate = Completer<bool>();
      final BufferedEventLog log = BufferedEventLog(sink: (_) => gate.future);
      log.add(AppEvent.appOpen);
      final Future<void> sending = log.flush();
      log.add(AppEvent.orderPlaced);
      gate.complete(true);
      await sending;
      expect(log.pending, 1);
      log.dispose();
    });

    test('a throwing sink never reaches the caller', () async {
      final BufferedEventLog log =
          BufferedEventLog(sink: (_) async => throw StateError('down'));
      log.add(AppEvent.appOpen);
      await log.flush();
      expect(log.pending, 1);
      log.dispose();
    });

    test('every event name is one the server accepts', () {
      final String sql = File(
        'supabase/migrations/20261101120000_module13_app_events.sql',
      ).readAsStringSync();
      for (final AppEvent e in AppEvent.values) {
        expect(sql, contains("'${e.wire}'"));
      }
    });
  });

  group('TiltFilter', () {
    test('any steady grip reads level', () {
      final TiltFilter f = TiltFilter();
      Offset last = f.add(1, 7);
      for (int i = 0; i < 2000; i++) {
        last = f.add(1, 7);
      }
      expect(last.dx.abs(), lessThan(0.001));
      expect(last.dy.abs(), lessThan(0.001));
    });

    test('a move leans the plate, never past the limit', () {
      final TiltFilter f = TiltFilter();
      f.add(0, 0);
      Offset last = Offset.zero;
      for (int i = 0; i < 40; i++) {
        last = f.add(50, -50);
      }
      expect(last.dx, closeTo(TiltFilter.maxLean, 0.0001));
      expect(last.dy, closeTo(-TiltFilter.maxLean, 0.0001));
    });
  });

  group('noticeFor', () {
    OrderNotice? on(OrderStage s, {bool android = true}) =>
        noticeFor(_order(s), AppLanguage.arabic, android: android);

    test('unpaid is silent: it is not with the kitchen', () {
      expect(on(OrderStage.awaitingPayment), isNull);
    });

    test('Android gets a quiet ongoing line, iOS only the alert', () {
      expect(on(OrderStage.making)!.ongoing, isTrue);
      expect(on(OrderStage.paid, android: false), isNull);
      expect(on(OrderStage.making, android: false), isNull);
      expect(on(OrderStage.ready, android: false)!.body, contains('M-12'));
      expect(on(OrderStage.ready)!.ongoing, isFalse);
    });

    test('finished orders clear the shade', () {
      expect(on(OrderStage.done), isNull);
      expect(on(OrderStage.cancelled), isNull);
    });
  });

  test('menu reachability follows the last answer', () async {
    final ServerMenuAvailability menu = ServerMenuAvailability(
      ensureSession: () async => false,
    );
    expect(menu.reachable.value, isTrue);
    await menu.refresh();
    expect(menu.reachable.value, isFalse);
    menu.dispose();
  });
}
