import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/stock_status.dart';
import 'kitchen_station.dart';
import 'kitchen_ticket.dart';

/// One ingredient the line still owes: how much, and for how many plates.
final class PullRow {
  /// Creates a row.
  const PullRow({
    required this.option,
    required this.grams,
    required this.plates,
  });

  /// The component to pull.
  final IngredientOption option;

  /// Total grams still to portion, across every open plate.
  final double grams;

  /// Plates that still need it.
  final int plates;
}

/// The rows of one station.
final class PullGroup {
  /// Creates a group.
  const PullGroup({required this.station, required this.rows});

  /// The station that does the work.
  final KitchenStation station;

  /// Biggest first.
  final List<PullRow> rows;
}

/// What to pull from the walk-in for every plate still open on [tickets]:
/// for each plate, each station not yet ticked, grams summed by component and
/// grouped by station. Derived, never stored, so un-ticking a station puts its
/// grams straight back. Packaged tickets are done and don't count.
/// O(plates x stations) time, O(components) space.
List<PullGroup> pullList(List<KitchenTicket> tickets) {
  final Map<KitchenStation,
          Map<String, ({IngredientOption option, double grams, int plates})>>
      by = <KitchenStation,
          Map<String, ({IngredientOption option, double grams, int plates})>>{};
  for (final KitchenTicket ticket in tickets) {
    if (ticket.packaged) continue;
    for (final KitchenPlate plate in ticket.plates) {
      for (final MapEntry<KitchenStation, StationInstruction> e
          in plate.instructions.entries) {
        if (plate.prepped.contains(e.key)) continue;
        final StationInstruction i = e.value;
        final Map<String, ({IngredientOption option, double grams, int plates})>
            rows = by.putIfAbsent(
                e.key,
                () => <String,
                    ({IngredientOption option, double grams, int plates})>{});
        final ({IngredientOption option, double grams, int plates})? prev =
            rows[i.option.id];
        rows[i.option.id] = (
          option: i.option,
          grams: (prev?.grams ?? 0) + i.targetGrams,
          plates: (prev?.plates ?? 0) + 1,
        );
      }
    }
  }
  return <PullGroup>[
    for (final KitchenStation s in KitchenStation.line)
      if (by[s] != null && by[s]!.isNotEmpty)
        PullGroup(
          station: s,
          rows: (<PullRow>[
            for (final ({IngredientOption option, double grams, int plates}) r
                in by[s]!.values)
              PullRow(option: r.option, grams: r.grams, plates: r.plates),
          ]..sort((PullRow a, PullRow b) {
              final int byGrams = b.grams.compareTo(a.grams);
              return byGrams != 0
                  ? byGrams
                  : a.option.id.compareTo(b.option.id);
            })),
        ),
  ];
}

/// How many plates still have something to pull (any station not ticked).
int platesOpen(List<KitchenTicket> tickets) => <KitchenPlate>[
      for (final KitchenTicket t in tickets)
        if (!t.packaged) ...t.plates.where((KitchenPlate p) => !p.isPlated),
    ].length;

/// A component the walk-in is short on.
final class LowStockItem {
  /// Creates an item.
  const LowStockItem({
    required this.option,
    required this.soldOut,
    required this.portions,
  });

  /// The component.
  final IngredientOption option;

  /// Not being sold now.
  final bool soldOut;

  /// Portions left (0 when sold out).
  final int portions;
}

/// Components running low or sold out, sold out first, then fewest portions.
/// Dishes held back on purpose (not yet released) are not a stock problem and
/// are left out. Unknown ids (a newer menu) are skipped, never half-shown.
List<LowStockItem> lowStock(
  MenuAvailability availability,
  IngredientOption? Function(String id) lookup,
) {
  final List<LowStockItem> items = <LowStockItem>[];
  for (final String id in availability.needingAttention) {
    final StockStatus status = availability.statusOf(id);
    if (status is SoldOut && status.reason == SoldOutReason.notReleased) {
      continue;
    }
    final IngredientOption? option = lookup(id);
    if (option == null) continue;
    items.add(
      LowStockItem(
        option: option,
        soldOut: status is SoldOut,
        portions: status.portionsRemaining,
      ),
    );
  }
  items.sort((LowStockItem a, LowStockItem b) {
    if (a.soldOut != b.soldOut) return a.soldOut ? -1 : 1;
    final int byPortions = a.portions.compareTo(b.portions);
    return byPortions != 0 ? byPortions : a.option.id.compareTo(b.option.id);
  });
  return items;
}
