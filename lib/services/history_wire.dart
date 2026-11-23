import '../core/nutrition/portion_scale.dart';
import '../core/pricing/money.dart';
import '../features/account/domain/past_order.dart';
import 'tracking_wire.dart' show stageFromStatus;

// How a guest's past orders read from `orders` + `order_items`. Pure: no client.

/// Columns the account sheet reads (RLS: a guest sees only their own).
const String pastOrderColumns =
    'id, order_number, created_at, status, total_price_minor_units, '
    'order_items(id, title, protein_id, carb_id, fiber_id, volume_type, '
    'source_signature_plate_id)';

/// `order_items.volume_type` as the app's portion. Unknown reads as standard.
PortionScale portionFromVolume(String? volume) => switch (volume) {
      'ATHLETIC' => PortionScale.athleticLoad,
      _ => PortionScale.standardBalance,
    };

/// A past order from a row. Items are sorted by id: they have no position
/// column, so this is the same order on every read.
HistoryOrder pastOrderFrom(Map<String, dynamic> row) {
  final List<Map<dynamic, dynamic>> items = <Map<dynamic, dynamic>>[
    if (row['order_items'] is List)
      for (final Object? i in row['order_items'] as List<dynamic>)
        if (i is Map) i,
  ]..sort(
      (Map<dynamic, dynamic> a, Map<dynamic, dynamic> b) =>
          '${a['id']}'.compareTo('${b['id']}'),
    );
  return HistoryOrder(
    id: row['id'] as String,
    number: (row['order_number'] as num).toInt(),
    createdAt: switch (row['created_at']) {
      final String at => DateTime.tryParse(at),
      _ => null,
    },
    total: Money((row['total_price_minor_units'] as num).toInt()),
    stage: stageFromStatus(row['status'] as String?),
    plates: <HistoryPlate>[
      for (final Map<dynamic, dynamic> i in items)
        HistoryPlate(
          title: (i['title'] as String?) ?? '',
          proteinId: i['protein_id'] as String?,
          carbId: i['carb_id'] as String?,
          fiberId: i['fiber_id'] as String?,
          scale: portionFromVolume(i['volume_type'] as String?),
          signaturePlateId: i['source_signature_plate_id'] as String?,
        ),
    ],
  );
}
