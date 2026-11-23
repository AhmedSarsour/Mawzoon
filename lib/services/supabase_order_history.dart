import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/account/domain/past_order.dart';
import 'history_wire.dart';
import 'supabase_service.dart';

/// The guest's last orders, read straight from `orders` (RLS: only theirs).
final class SupabaseOrderHistory implements OrderHistory {
  /// Creates the reader. The client is resolved on each call.
  SupabaseOrderHistory({
    SupabaseClient Function()? client,
    Future<bool> Function()? ensureSession,
    this.timeout = const Duration(seconds: 15),
  })  : _client = client ?? (() => SupabaseService.client),
        _ensureSession = ensureSession ?? SupabaseService.ensureSession;

  final SupabaseClient Function() _client;
  final Future<bool> Function() _ensureSession;

  /// How long to wait before treating the server as unreachable.
  final Duration timeout;

  @override
  Future<List<HistoryOrder>?> recent({int limit = 10}) async {
    if (!await _ensureSession()) return null;
    try {
      final List<dynamic> rows = await _client()
          .from('orders')
          .select(pastOrderColumns)
          .order('created_at', ascending: false)
          .limit(limit)
          .timeout(timeout);
      return <HistoryOrder>[
        for (final Object? r in rows) pastOrderFrom(r! as Map<String, dynamic>),
      ];
    } catch (error) {
      debugPrint('past orders failed: $error');
      return null;
    }
  }
}
