import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/features/cart_checkout/domain/delivery_address.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/kitchen_display/domain/kitchen_station.dart';
import 'package:mawzoon/features/kitchen_display/domain/kitchen_ticket.dart';
import 'package:mawzoon/features/kitchen_display/domain/pull_list.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';

final PlateSelection _plate = PlateSelection.empty
    .select(MawzoonCatalog.herbGrilledBreast)
    .select(MawzoonCatalog.wholeBulgur)
    .select(MawzoonCatalog.charredGardenVeggies);

KitchenTicket _ticket(String code, int plates, {PlateSelection? plate}) =>
    KitchenTicket.fromOrder(
      OrderDraft(
        plates: <PlateSelection>[
          for (int i = 0; i < plates; i++) plate ?? _plate
        ],
        mode: FulfilmentMode.pickup,
        payment: PaymentMethod.counter,
      ),
      code: code,
      placedAt: DateTime(2026, 11, 10, 12),
    );

PullRow _row(List<PullGroup> g, KitchenStation s, String id) =>
    g.firstWhere((PullGroup x) => x.station == s).rows.firstWhere(
          (PullRow r) => r.option.id == id,
        );

double _gramsOf(PlateSelection p, String id) =>
    p.portionedComponents.firstWhere((c) => c.option.id == id).portionGrams;

void main() {
  test('4 identical plates pull 4x one plate, counted as 4 plates', () {
    final List<PullGroup> g = pullList(<KitchenTicket>[_ticket('A', 4)]);
    final String protein = MawzoonCatalog.herbGrilledBreast.id;
    final PullRow row = _row(g, KitchenStation.grill, protein);
    expect(row.plates, 4);
    expect(row.grams, closeTo(4 * _gramsOf(_plate, protein), 1e-9));
    expect(g.map((PullGroup x) => x.station), KitchenStation.line);
  });

  test('two tickets of the same component add up', () {
    final List<PullGroup> g = pullList(<KitchenTicket>[
      _ticket('A', 1),
      _ticket('B', 2),
    ]);
    final String carb = MawzoonCatalog.wholeBulgur.id;
    expect(_row(g, KitchenStation.starch, carb).plates, 3);
  });

  test('a ticked station drops only that plate\'s row, and only that station',
      () {
    final KitchenTicket t =
        _ticket('A', 2).toggle(KitchenStation.grill, plate: 0);
    final List<PullGroup> g = pullList(<KitchenTicket>[t]);
    final String protein = MawzoonCatalog.herbGrilledBreast.id;
    expect(_row(g, KitchenStation.grill, protein).plates, 1);
    expect(_row(g, KitchenStation.starch, MawzoonCatalog.wholeBulgur.id).plates,
        2);
  });

  test('a station ticked then unticked puts its grams back', () {
    final KitchenTicket t = _ticket('A', 1);
    final KitchenTicket ticked = t.toggle(KitchenStation.grill);
    expect(
      pullList(<KitchenTicket>[ticked])
          .any((PullGroup g) => g.station == KitchenStation.grill),
      isFalse,
    );
    final List<PullGroup> back =
        pullList(<KitchenTicket>[ticked.toggle(KitchenStation.grill)]);
    expect(
        back.any((PullGroup g) => g.station == KitchenStation.grill), isTrue);
  });

  test('packaged tickets are not counted; an empty line is empty', () {
    expect(pullList(<KitchenTicket>[_ticket('A', 3).archive()]), isEmpty);
    expect(pullList(const <KitchenTicket>[]), isEmpty);
  });

  test('the athletic portion weighs more', () {
    final PlateSelection big =
        _plate.copyWith(scale: PortionScale.athleticLoad);
    final String protein = MawzoonCatalog.herbGrilledBreast.id;
    expect(
      _row(pullList(<KitchenTicket>[_ticket('A', 1, plate: big)]),
              KitchenStation.grill, protein)
          .grams,
      greaterThan(_row(pullList(<KitchenTicket>[_ticket('B', 1)]),
              KitchenStation.grill, protein)
          .grams),
    );
  });

  test('low stock: sold out first, held-back dishes left out', () {
    final MenuAvailability a = MenuAvailability(<String, StockStatus>{
      MawzoonCatalog.grilledSalmon.id: const RunningLow(portionsRemaining: 6),
      MawzoonCatalog.sweetPotatoWedges.id: const SoldOut(
        reason: SoldOutReason.belowSafetyBuffer,
        portionsRemaining: 0,
      ),
      MawzoonCatalog.toastedQuinoa.id: const SoldOut(
        reason: SoldOutReason.notReleased,
        portionsRemaining: 0,
      ),
      'protein.unknown_new': const RunningLow(portionsRemaining: 1),
    });
    final List<LowStockItem> items = lowStock(a, MawzoonCatalog.optionById);
    expect(items.map((LowStockItem i) => i.option.id), <String>[
      MawzoonCatalog.sweetPotatoWedges.id,
      MawzoonCatalog.grilledSalmon.id,
    ]);
    expect(items.first.soldOut, isTrue);
    expect(items.last.portions, 6);
  });
}
