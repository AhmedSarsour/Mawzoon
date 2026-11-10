import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/features/cart_checkout/domain/delivery_address.dart';
import 'package:mawzoon/features/kitchen_display/application/kitchen_board_controller.dart';
import 'package:mawzoon/features/kitchen_display/application/kitchen_order_feed.dart';
import 'package:mawzoon/features/kitchen_display/domain/kitchen_station.dart';
import 'package:mawzoon/features/kitchen_display/domain/kitchen_ticket.dart';
import 'package:mawzoon/services/kitchen_wire.dart';

Map<String, dynamic> _row(
  int number, {
  String status = 'PENDING',
  Map<String, bool> stations = const <String, bool>{},
  String proteinId = 'protein.herb_grilled_breast',
  String volume = 'STANDARD',
  String type = 'PICKUP',
  int minutesAgo = 5,
}) =>
    <String, dynamic>{
      'id': 'order-$number',
      'order_number': number,
      'order_type': type,
      'status': status,
      'note': null,
      'created_at': DateTime.now()
          .toUtc()
          .subtract(Duration(minutes: minutesAgo))
          .toIso8601String(),
      'order_items': <dynamic>[
        <String, dynamic>{
          'id': 'item-$number',
          'protein_id': proteinId,
          'carb_id': 'carb.steamed_basmati',
          'fiber_id': 'fiber.charred_garden_veggies',
          'volume_type': volume,
          'station_status': stations,
        },
      ],
    };


/// An order with several plates. Items are given in the order [ids] lists
/// them, which is NOT sorted: the wire must not depend on it.
Map<String, dynamic> _multiRow(
  int number,
  List<Map<String, dynamic>> items, {
  String status = 'PENDING',
}) =>
    <String, dynamic>{
      ..._row(number, status: status),
      'order_items': items,
    };

Map<String, dynamic> _item(
  String id, {
  String protein = 'protein.herb_grilled_breast',
  Map<String, bool> stations = const <String, bool>{},
  String volume = 'STANDARD',
}) =>
    <String, dynamic>{
      'id': id,
      'protein_id': protein,
      'carb_id': 'carb.steamed_basmati',
      'fiber_id': 'fiber.charred_garden_veggies',
      'volume_type': volume,
      'station_status': stations,
    };

final class _FakeFeed implements KitchenOrderFeed {
  final StreamController<List<KitchenTicket>> out =
      StreamController<List<KitchenTicket>>.broadcast(sync: true);
  final List<String> calls = <String>[];
  int refreshes = 0;
  Completer<void>? gate;

  void push(List<Map<String, dynamic>> rows) =>
      out.add(kitchenSnapshotFromRows(rows).tickets);

  @override
  Stream<List<KitchenTicket>> watch() => out.stream;

  @override
  Future<void> refresh() async => refreshes++;

  @override
  Future<void> setStation(
    String code,
    KitchenStation station, {
    required bool done,
    int plate = 0,
  }) async {
    calls.add('$code ${station.name}=$done${plate == 0 ? '' : ' plate=$plate'}');
    await gate?.future;
  }

  @override
  Future<void> markPlated(String code) async => calls.add('$code plated');

  @override
  Future<void> markCollected(String code) async => calls.add('$code collected');

  @override
  void dispose() {}
}

final class _CountingChime implements KitchenChime {
  int rings = 0;
  @override
  void ring() => rings++;
}

void main() {
  group('kitchenSnapshotFromRows', () {
    test('an order becomes a ticket the line can read', () {
      final KitchenSnapshot s = kitchenSnapshotFromRows(<dynamic>[
        _row(
          104,
          status: 'ASSEMBLING',
          stations: <String, bool>{'grill': true, 'prep': false},
          volume: 'ATHLETIC',
          type: 'DELIVERY',
        ),
      ]);
      final KitchenTicket t = s.tickets.single;
      expect(t.code, 'M-104');
      expect(t.plates.single.scale, PortionScale.athleticLoad);
      expect(t.mode, FulfilmentMode.delivery);
      expect(
        t.plates.single.instructions.keys.toSet(),
        KitchenStation.values.toSet(),
      );
      expect(
        t.instructionFor(KitchenStation.grill)!.option,
        MawzoonCatalog.herbGrilledBreast,
      );
      expect(t.status.prepped, <KitchenStation>{KitchenStation.grill});
      expect(s.refs['M-104']!.itemIds, <String>['item-104']);
    });

    test('READY is in the packaging queue; oldest first on the line', () {
      final KitchenSnapshot s = kitchenSnapshotFromRows(<dynamic>[
        _row(2, minutesAgo: 1),
        _row(1, minutesAgo: 9),
        _row(
          3,
          status: 'READY',
          stations: <String, bool>{
            'grill': true,
            'starch': true,
            'prep': true,
          },
        ),
      ]);
      expect(
        s.tickets.map((KitchenTicket t) => t.code),
        <String>['M-1', 'M-3', 'M-2'],
      );
      expect(s.tickets[1].status.isArchived, isTrue);
    });

    test('a plate this build cannot read is left off, not half-shown', () {
      final KitchenSnapshot s = kitchenSnapshotFromRows(<dynamic>[
        _row(7, proteinId: 'protein.from_a_newer_menu'),
        _row(8),
      ]);
      expect(s.tickets.map((KitchenTicket t) => t.code), <String>['M-8']);
    });
  });

  group('board on a feed', () {
    late _FakeFeed feed;
    late _CountingChime chime;
    late KitchenBoardController board;

    setUp(() {
      feed = _FakeFeed();
      chime = _CountingChime();
      board = KitchenBoardController(feed: feed, chime: chime);
    });
    tearDown(() => board.dispose());

    test('snapshots fill the line and the packaging queue', () {
      feed.push(<Map<String, dynamic>>[
        _row(1),
        _row(
          2,
          status: 'READY',
          stations: <String, bool>{
            'grill': true,
            'starch': true,
            'prep': true,
          },
        ),
      ]);
      expect(board.line.map((KitchenTicket t) => t.code), <String>['M-1']);
      expect(board.packaging.map((KitchenTicket t) => t.code), <String>['M-2']);
    });

    test(
        'a tap sets the station, and tapping again sets it back — never a flip',
        () async {
      feed.push(<Map<String, dynamic>>[_row(1)]);
      board.toggleStation('M-1', KitchenStation.grill);
      await pumpEventQueue();
      board.toggleStation('M-1', KitchenStation.grill);
      await pumpEventQueue();
      expect(feed.calls, <String>['M-1 grill=true', 'M-1 grill=false']);
    });

    test('the third station plates it: written, chimed, packed', () async {
      feed.push(<Map<String, dynamic>>[
        _row(
          1,
          status: 'ASSEMBLING',
          stations: <String, bool>{'grill': true, 'starch': true},
        ),
      ]);
      board.toggleStation('M-1', KitchenStation.prep);
      await pumpEventQueue();
      expect(feed.calls, <String>['M-1 prep=true', 'M-1 plated']);
      expect(chime.rings, 1);
      expect(board.packaging.single.code, 'M-1');

      board.clearPackaged('M-1');
      await pumpEventQueue();
      expect(feed.calls.last, 'M-1 collected');
    });

    test('a snapshot read mid-write does not undo the tap; one refresh follows',
        () async {
      feed.push(<Map<String, dynamic>>[_row(1)]);
      feed.gate = Completer<void>();
      board.toggleStation('M-1', KitchenStation.grill);
      feed.push(<Map<String, dynamic>>[_row(1)]); // stale: grill not yet saved
      expect(board.line.single.isPrepped(KitchenStation.grill), isTrue);

      feed.gate!.complete();
      await pumpEventQueue();
      expect(feed.refreshes, 1);
    });

    test(
        'a plate saved with every station but never marked plated is finished, once',
        () async {
      final Map<String, bool> all = <String, bool>{
        'grill': true,
        'starch': true,
        'prep': true,
      };
      feed.push(
        <Map<String, dynamic>>[_row(1, status: 'ASSEMBLING', stations: all)],
      );
      await pumpEventQueue();
      feed.push(
        <Map<String, dynamic>>[_row(1, status: 'ASSEMBLING', stations: all)],
      );
      await pumpEventQueue();
      expect(feed.calls, <String>['M-1 plated']);
    });
  });

  group('several plates', () {
    test('every order item is a plate, in a stable order, with its own stations',
        () {
      final KitchenSnapshot s = kitchenSnapshotFromRows(<dynamic>[
        _multiRow(21, <Map<String, dynamic>>[
          _item('c', protein: 'protein.grilled_salmon'),
          _item('a', stations: <String, bool>{'grill': true}),
          _item('b', volume: 'ATHLETIC'),
        ]),
      ]);
      final KitchenTicket t = s.tickets.single;
      expect(t.plates, hasLength(3));
      expect(t.plates[0].prepped, <KitchenStation>{KitchenStation.grill});
      expect(t.plates[1].scale, PortionScale.athleticLoad);
      expect(
        t.instructionFor(KitchenStation.grill, plate: 2)!.option,
        MawzoonCatalog.grilledSalmon,
        reason: 'plate 3 is item c, not the first row the server sent',
      );
      expect(s.refs['M-21']!.itemIds, <String>['a', 'b', 'c']);
    });

    test('a plate this build cannot read drops the whole order', () {
      final KitchenSnapshot s = kitchenSnapshotFromRows(<dynamic>[
        _multiRow(22, <Map<String, dynamic>>[
          _item('a'),
          _item('b', protein: 'protein.from_a_newer_menu'),
        ]),
      ]);
      expect(s.tickets, isEmpty, reason: 'half an order is not shown');
    });

    test('the ticket is plated only when every plate is', () {
      KitchenTicket t = kitchenSnapshotFromRows(<dynamic>[
        _multiRow(23, <Map<String, dynamic>>[_item('a'), _item('b')]),
      ]).tickets.single;
      for (final KitchenStation s in KitchenStation.values) {
        t = t.toggle(s);
      }
      expect(t.platesDone, 1);
      expect(t.status.isPlated, isFalse, reason: 'plate 2 is untouched');
      for (final KitchenStation s in KitchenStation.values) {
        t = t.toggle(s, plate: 1);
      }
      expect(t.platesDone, 2);
      expect(t.status.isPlated, isTrue);
    });

    test('a tap lands on its own plate and on no other', () {
      final KitchenTicket t = kitchenSnapshotFromRows(<dynamic>[
        _multiRow(24, <Map<String, dynamic>>[_item('a'), _item('b')]),
      ]).tickets.single.toggle(KitchenStation.starch, plate: 1);
      expect(t.isPrepped(KitchenStation.starch, plate: 1), isTrue);
      expect(t.isPrepped(KitchenStation.starch), isFalse);
    });

    test('plates the board writes go to the right item', () async {
      final _FakeFeed feed = _FakeFeed();
      final _CountingChime chime = _CountingChime();
      final KitchenBoardController board =
          KitchenBoardController(feed: feed, chime: chime);
      addTearDown(board.dispose);
      feed.push(<Map<String, dynamic>>[
        _multiRow(25, <Map<String, dynamic>>[_item('a'), _item('b')]),
      ]);
      board.toggleStation('M-25', KitchenStation.grill, plate: 1);
      await pumpEventQueue();
      expect(feed.calls, <String>['M-25 grill=true plate=1']);
    });

    test('only the last station of the last plate plates and chimes', () async {
      final _FakeFeed feed = _FakeFeed();
      final _CountingChime chime = _CountingChime();
      final KitchenBoardController board =
          KitchenBoardController(feed: feed, chime: chime);
      addTearDown(board.dispose);
      feed.push(<Map<String, dynamic>>[
        _multiRow(26, <Map<String, dynamic>>[_item('a'), _item('b')]),
      ]);
      for (final KitchenStation s in KitchenStation.values) {
        board.toggleStation('M-26', s);
      }
      await pumpEventQueue();
      expect(chime.rings, 0, reason: 'plate 1 is done, plate 2 is not');
      expect(feed.calls.where((String c) => c.endsWith('plated')), isEmpty);
      expect(board.line.single.platesDone, 1);

      for (final KitchenStation s in KitchenStation.values) {
        board.toggleStation('M-26', s, plate: 1);
      }
      await pumpEventQueue();
      expect(chime.rings, 1);
      expect(feed.calls.where((String c) => c.endsWith('plated')), hasLength(1));
      expect(board.packaging.single.code, 'M-26');
      expect(board.line, isEmpty);
    });

    test('a tap on a plate that is not there is ignored', () async {
      final _FakeFeed feed = _FakeFeed();
      final KitchenBoardController board =
          KitchenBoardController(feed: feed, chime: _CountingChime());
      addTearDown(board.dispose);
      feed.push(<Map<String, dynamic>>[_row(27)]);
      board.toggleStation('M-27', KitchenStation.grill, plate: 3);
      await pumpEventQueue();
      expect(feed.calls, isEmpty);
    });
  });

}
