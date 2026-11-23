import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/kitchen_display/domain/prep_forecast.dart';
import 'office_wire.dart';
import 'supabase_service.dart';

/// `prep_forecast()` for the kitchen tablet (staff only).
final class SupabasePrep implements PrepSource {
  /// Creates the source. The client is resolved on each call.
  SupabasePrep({
    SupabaseClient Function()? client,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? (() => SupabaseService.client);

  final SupabaseClient Function() _client;

  /// How long to wait before treating the server as unreachable.
  final Duration timeout;

  @override
  Future<PrepForecast?> forecast() async {
    try {
      final Object? answer =
          await _client().rpc<Object?>('prep_forecast').timeout(timeout);
      return answer is Map<String, dynamic> ? prepForecastFrom(answer) : null;
    } catch (error) {
      debugPrint('prep_forecast failed: $error');
      return null;
    }
  }
}
