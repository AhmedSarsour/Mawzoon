import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/account/domain/past_order.dart';
import 'package:mawzoon/features/order_tracking/domain/tracked_order.dart';
import 'package:mawzoon/services/history_wire.dart';

HistoryPlate _plate({
  String title = 'دجاج',
  String? protein,
  String? carb,
  String? fiber,
  PortionScale scale = PortionScale.standardBalance,
  String? signature,
}) =>
    HistoryPlate(
      title: title,
      proteinId: protein ?? MawzoonCatalog.herbGrilledBreast.id,
      carbId: carb ?? MawzoonCatalog.steamedBasmati.id,
      fiberId: fiber ?? MawzoonCatalog.charredGardenVeggies.id,
      scale: scale,
      signaturePlateId: signature,
    );

HistoryOrder _order(List<HistoryPlate> plates, {OrderStage? stage}) => HistoryOrder(
      id: 'o',
      number: 5,
      createdAt: null,
      total: const Money(100),
      stage: stage ?? OrderStage.done,
      plates: plates,
    );

void main() {
  test('everything available: plates come back exactly as ordered', () {
    final Reorder r = rebuildOrder(
      _order(<HistoryPlate>[_plate(scale: PortionScale.athleticLoad)]),
      availability: MenuAvailability.everything,
    );
    expect(r.missing, isEmpty);
    expect(r.plates.single.protein, MawzoonCatalog.herbGrilledBreast);
    expect(r.plates.single.scale, PortionScale.athleticLoad);
  });

  test('a sold-out component leaves the plate out, named; never swapped', () {
    final Reorder r = rebuildOrder(
      _order(<HistoryPlate>[
        _plate(title: 'أ'),
        _plate(title: 'ب', carb: MawzoonCatalog.wholeBulgur.id),
      ]),
      availability: MenuAvailability(<String, StockStatus>{
        MawzoonCatalog.wholeBulgur.id: const SoldOut(
          reason: SoldOutReason.takenOff,
          portionsRemaining: 0,
        ),
      }),
    );
    expect(r.plates.length, 1);
    expect(r.missing, <String>['ب']);
  });

  test('an id this build does not know, or a held-back dish, is left out', () {
    final Reorder r = rebuildOrder(
      _order(<HistoryPlate>[
        _plate(title: 'مجهول', protein: 'protein.nope'),
        _plate(title: 'مقفل', signature: 'sig.1'),
      ]),
      availability: MenuAvailability.everything,
      locked: <String>{'sig.1'},
    );
    expect(r.plates, isEmpty);
    expect(r.missing, <String>['مجهول', 'مقفل']);
  });

  test('the missing note agrees in Arabic', () {
    expect(missingNote(<String>['س']).ar, 'طبق واحد غير متوفر الآن: س');
    expect(missingNote(<String>['س', 'ص']).ar, startsWith('طبقان غير متوفرين'));
    expect(
      missingNote(<String>['أ', 'ب', 'ج']).ar,
      startsWith('3 أطباق غير متوفرة'),
    );
  });

  test('a cancelled order has no order-again', () {
    expect(
        _order(<HistoryPlate>[_plate()], stage: OrderStage.cancelled).canReorder,
        isFalse);
    expect(_order(<HistoryPlate>[_plate()]).canReorder, isTrue);
  });

  test('rows read: items sorted by id, volume mapped', () {
    final HistoryOrder o = pastOrderFrom(<String, dynamic>{
      'id': 'x',
      'order_number': 12,
      'created_at': '2026-11-01T10:00:00+00:00',
      'status': 'COMPLETED',
      'total_price_minor_units': 4900,
      'order_items': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'b',
          'title': 'ب',
          'protein_id': 'p',
          'carb_id': 'c',
          'fiber_id': 'f',
          'volume_type': 'ATHLETIC',
        },
        <String, dynamic>{'id': 'a', 'title': 'أ', 'volume_type': 'STANDARD'},
      ],
    });
    expect(o.plates.map((HistoryPlate p) => p.title), <String>['أ', 'ب']);
    expect(o.plates.last.scale, PortionScale.athleticLoad);
    expect(o.stage, OrderStage.done);
    expect(o.total, const Money(4900));
  });
}
