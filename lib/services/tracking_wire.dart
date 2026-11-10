import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../core/pricing/money.dart';
import '../features/counter_desk/domain/unpaid_order.dart';
import '../features/order_tracking/domain/tracked_order.dart';
import 'offers_wire.dart' show discountSourceFrom;

// How `orders` rows read for the guest's tracking screen and the counter's
// unpaid list. Pure: no client, so every mapping is unit-tested.

/// Columns the guest tracking screen reads.
const String trackedOrderColumns =
    'id, order_number, order_type, status, total_price_minor_units, '
    'payment_due_at, cancel_reason, discount_minor_units, discount_source, '
    'discount_plates, order_items(id, title, price_minor_units)';

/// Statuses a guest still has something to wait for.
const List<String> openOrderStatuses = <String>[
  'AWAITING_PAYMENT',
  'PENDING',
  'ACCEPTED',
  'ASSEMBLING',
  'READY',
];

/// `orders.status` as the guest's stage. Unknown values read as paid, never as
/// "waiting for payment": a wrong "pay now" is worse than a vague "received".
OrderStage stageFromStatus(String? status) => switch (status) {
      'AWAITING_PAYMENT' => OrderStage.awaitingPayment,
      'ASSEMBLING' => OrderStage.making,
      'READY' => OrderStage.ready,
      'COMPLETED' => OrderStage.done,
      'CANCELLED' => OrderStage.cancelled,
      _ => OrderStage.paid,
    };

/// A tracked order from an `orders` row.
TrackedOrder trackedOrderFromRow(Map<String, dynamic> row) => TrackedOrder(
      id: row['id'] as String,
      number: (row['order_number'] as num).toInt(),
      stage: stageFromStatus(row['status'] as String?),
      total: Money((row['total_price_minor_units'] as num).toInt()),
      dueAt: _time(row['payment_due_at']),
      cancelReason: switch (row['cancel_reason']) {
        'guest' => CancelReason.guest,
        'staff' => CancelReason.staff,
        'expired' => CancelReason.expired,
        _ => null,
      },
      title: _titles(row['order_items']).join(' + '),
      isDelivery: row['order_type'] == 'DELIVERY',
      discount: Money((row['discount_minor_units'] as num?)?.toInt() ?? 0),
      discountSource: discountSourceFrom(row['discount_source'] as String?),
      plates: _plates(row['order_items']),
      discountPlates: (row['discount_plates'] as num?)?.toInt() ?? 0,
    );

/// Columns the counter's unpaid list reads.
const String unpaidOrderColumns =
    'id, order_number, order_type, total_price_minor_units, payment_due_at, '
    'created_at, order_items(id, title)';

/// An unpaid order from an `orders` row.
UnpaidOrder unpaidOrderFromRow(Map<String, dynamic> row) => UnpaidOrder(
      id: row['id'] as String,
      number: (row['order_number'] as num).toInt(),
      total: Money((row['total_price_minor_units'] as num).toInt()),
      dueAt: _time(row['payment_due_at']),
      createdAt: _time(row['created_at']),
      title: _titles(row['order_items']).join(' + '),
      plateCount: _items(row['order_items']).length,
    );

/// The order's items in a stable order. Items have no position column, so they
/// are sorted by id: the same order on every read, never the plate order the
/// guest picked.
List<Map<dynamic, dynamic>> _items(Object? items) => <Map<dynamic, dynamic>>[
      if (items is List)
        for (final Object? item in items)
          if (item is Map) item,
    ]..sort(
        (Map<dynamic, dynamic> a, Map<dynamic, dynamic> b) =>
            '${a['id']}'.compareTo('${b['id']}'),
      );

List<String> _titles(Object? items) => <String>[
      for (final Map<dynamic, dynamic> item in _items(items))
        if (item['title'] is String) item['title'] as String,
    ];

/// Every plate with its own price, for the receipt.
List<TrackedPlate> _plates(Object? items) => <TrackedPlate>[
      for (final Map<dynamic, dynamic> item in _items(items))
        if (item['title'] is String)
          TrackedPlate(
            title: item['title'] as String,
            price: Money((item['price_minor_units'] as num?)?.toInt() ?? 0),
          ),
    ];

DateTime? _time(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

/// What a failed `cancel_order` call means. Same rule as `place_order`: a
/// Postgres answer means nothing changed; no answer means it may have.
CancelResult cancelResultFromError(Object error) {
  if (error is! PostgrestException) return CancelResult.unreachable;
  final String? code = error.code;
  if (code == null || RegExp(r'^\d{3}$').hasMatch(code)) {
    return CancelResult.unreachable;
  }
  return error.message == 'too_late_to_cancel'
      ? CancelResult.tooLate
      : CancelResult.unreachable;
}

/// `cancel_order`'s success answer (`restored` is false on a repeat).
CancelResult cancelResultFrom(Map<String, dynamic> row) =>
    row['restored'] == false
        ? CancelResult.alreadyCancelled
        : CancelResult.cancelled;
