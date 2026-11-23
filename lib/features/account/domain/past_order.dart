import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/mawzoon_catalog.dart';
import '../../../core/menu/stock_status.dart';
import '../../../core/nutrition/portion_scale.dart';
import '../../../core/pricing/money.dart';
import '../../order_tracking/domain/tracked_order.dart';
import '../../plate_builder/domain/plate_selection.dart';

/// One plate of an order already placed: the ids the server stored.
final class HistoryPlate {
  /// Creates a plate.
  const HistoryPlate({
    required this.title,
    required this.proteinId,
    required this.carbId,
    required this.fiberId,
    required this.scale,
    this.signaturePlateId,
  });

  /// The title the kitchen read (Arabic).
  final String title;

  /// `order_items.protein_id`.
  final String? proteinId;

  /// `order_items.carb_id`.
  final String? carbId;

  /// `order_items.fiber_id`.
  final String? fiberId;

  /// The portion it was ordered at.
  final PortionScale scale;

  /// The chef plate it came from, if any.
  final String? signaturePlateId;
}

/// An order the guest placed before.
final class HistoryOrder {
  /// Creates an order.
  const HistoryOrder({
    required this.id,
    required this.number,
    required this.createdAt,
    required this.total,
    required this.stage,
    required this.plates,
  });

  /// The server's id.
  final String id;

  /// The number called at the pass.
  final int number;

  /// When it was placed (server clock), or null.
  final DateTime? createdAt;

  /// What was charged.
  final Money total;

  /// Where it ended up.
  final OrderStage stage;

  /// Its plates, in a stable order.
  final List<HistoryPlate> plates;

  /// Whether "order again" makes sense: a cancelled order was never eaten.
  bool get canReorder => stage != OrderStage.cancelled && plates.isNotEmpty;
}

/// Reads the guest's own past orders. Null when the server can't be reached.
abstract interface class OrderHistory {
  /// The newest [limit] orders, newest first.
  Future<List<HistoryOrder>?> recent({int limit = 10});
}

/// What "order again" can rebuild, and what it had to leave out.
final class Reorder {
  /// Creates the result.
  const Reorder({required this.plates, required this.missing});

  /// Plates to put in the cart, exactly as they were ordered.
  final List<PlateSelection> plates;

  /// Titles of plates left out because a component is sold out, unknown to
  /// this build, or a held-back dish.
  final List<String> missing;
}

/// Rebuilds [order]'s plates against what can be ordered now.
///
/// Never substitutes: a plate with any component that is sold out, unknown to
/// this app version, or still held back is left out whole and named, so the
/// guest is never sent something they did not choose. Prices are not read from
/// the old order; the cart quotes today's. O(plates).
Reorder rebuildOrder(
  HistoryOrder order, {
  required MenuAvailability availability,
  Set<String> locked = const <String>{},
}) {
  final List<PlateSelection> plates = <PlateSelection>[];
  final List<String> missing = <String>[];
  for (final HistoryPlate p in order.plates) {
    final IngredientOption? protein = _option(p.proteinId);
    final IngredientOption? carb = _option(p.carbId);
    final IngredientOption? fiber = _option(p.fiberId);
    final bool buildable = protein is ProteinOption &&
        carb is CarbOption &&
        fiber is FiberOption &&
        availability.canOrder(protein.id) &&
        availability.canOrder(carb.id) &&
        availability.canOrder(fiber.id) &&
        !locked.contains(p.signaturePlateId);
    if (!buildable) {
      missing.add(p.title);
      continue;
    }
    plates.add(
      PlateSelection(
        protein: protein,
        carb: carb,
        fiber: fiber,
        scale: p.scale,
      ),
    );
  }
  return Reorder(plates: plates, missing: missing);
}

IngredientOption? _option(String? id) =>
    id == null ? null : MawzoonCatalog.optionById(id);

/// "One plate isn't available now: Smoke and bulgur", agreed in Arabic.
LocalizedText missingNote(List<String> titles) {
  final int n = titles.length;
  final String names = titles.join('، ');
  final String ar = switch (n) {
    1 => 'طبق واحد غير متوفر الآن: $names',
    2 => 'طبقان غير متوفرين الآن: $names',
    _ when n % 100 >= 3 && n % 100 <= 10 =>
      '${arabicPlates(n)} غير متوفرة الآن: $names',
    _ => '${arabicPlates(n)} غير متوفر الآن: $names',
  };
  final String en = n == 1
      ? "1 plate isn't available now: $names"
      : "$n plates aren't available now: $names";
  return LocalizedText(ar: ar, en: en);
}

/// The note when nothing could be rebuilt.
const LocalizedText nothingToReorder = LocalizedText(
  ar: 'لا يتوفر أي من هذه الأطباق الآن',
  en: 'None of these plates are available right now',
);
